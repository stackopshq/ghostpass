import SwiftUI

/// Créer et modifier, sur un Mac.
///
/// Le formulaire travaille sur des champs à plat puis reconstitue le `VaultItem` au
/// moment d'enregistrer : c'est le cœur Rust qui chiffre, l'écran ne manipule que du
/// clair éphémère. C'est le même marché que sur l'iPhone, et le même `VaultStore.save`
/// derrière — un élément modifié ici est modifié partout.
///
/// Ce qui change du téléphone est la forme : une feuille à deux colonnes, intitulé à
/// gauche et champ à droite, qu'on parcourt à la tabulation et qu'on valide à l'entrée.
struct EditeurDElement: View {
    let cible: CibleDEdition

    @EnvironmentObject private var store: VaultStore
    @Environment(\.dismiss) private var fermer

    @State private var sorte: SorteDElement = .connexion
    @State private var nom = ""
    @State private var notes = ""
    @State private var dossier = ""
    @State private var identifiant = ""
    @State private var motDePasse = ""
    @State private var adresse = ""
    @State private var totp = ""
    @State private var contenu = ""
    @State private var titulaire = ""
    @State private var numero = ""
    @State private var mois = ""
    @State private var annee = ""
    @State private var cryptogramme = ""

    private var estNeuf: Bool {
        if case .existant = cible { return false }
        return true
    }

    private var identite: String? {
        if case .existant(let entree) = cible { return entree.id }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Nom", text: $nom, prompt: Text(verbatim: "GitHub, Amazon…"))
                    // Le type ne se choisit qu'à la création : le changer ensuite
                    // reviendrait à remplacer l'élément, pas à le modifier.
                    if estNeuf {
                        Picker("Type", selection: $sorte) {
                            ForEach(SorteDElement.allCases) { cas in
                                Label(cas.titre, systemImage: cas.icone).tag(cas)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                switch sorte {
                case .connexion: champsDeConnexion
                case .carte: champsDeCarte
                case .note: champsDeNote
                }

                Section("Classement") {
                    TextField(
                        "Dossier", text: $dossier,
                        prompt: Text(verbatim: "Travail/Serveurs"))
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if let erreur = store.errorMessage {
                    Text(verbatim: erreur)
                        .font(.footnote)
                        .foregroundStyle(Color.gpDanger)
                        .lineLimit(2)
                }
                Spacer()
                Button("Annuler", role: .cancel) { fermer() }
                    .keyboardShortcut(.cancelAction)
                Button(estNeuf ? "Créer" : "Enregistrer") {
                    Task {
                        await store.save(construire(), id: identite)
                        fermer()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(nom.trimmingCharacters(in: .whitespaces).isEmpty || store.isBusy)
            }
            .padding(16)
        }
        .frame(width: 520, height: 560)
        .background(Color.gpBase)
        .onAppear(perform: charger)
    }

    // ─── Les champs, par type ─────────────────────────────────────────────────

    @ViewBuilder private var champsDeConnexion: some View {
        Section("Identifiants") {
            TextField("Nom d'utilisateur", text: $identifiant)
            HStack(spacing: 8) {
                SecureField("Mot de passe", text: $motDePasse)
                // Le générateur est ici et pas seulement dans la barre latérale : le
                // moment où l'on veut un mot de passe solide est celui où l'on remplit
                // ce champ. Aller le chercher ailleurs, c'est taper « Soleil2024 ».
                Button {
                    motDePasse = PasswordGenerator.generate(GeneratorOptions())
                } label: {
                    Image(systemName: "dice")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Color.gpAccentText)
                .help("Proposer un mot de passe")
            }
            TextField("Adresse du site", text: $adresse, prompt: Text(verbatim: "https://…"))
        }

        Section {
            TextField("Clé ou URI otpauth://", text: $totp)
        } header: {
            Text("Code à usage unique")
        } footer: {
            Text("La clé reste chiffrée dans l'élément ; les codes sont calculés sur ce Mac.")
                .font(.caption)
                .foregroundStyle(Color.gpMuted)
        }
    }

    @ViewBuilder private var champsDeCarte: some View {
        Section("Carte") {
            TextField("Titulaire", text: $titulaire)
            TextField("Numéro", text: $numero)
                .font(.system(.body, design: .monospaced))
            HStack(spacing: 10) {
                TextField("MM", text: $mois).frame(width: 60)
                TextField("AAAA", text: $annee).frame(width: 80)
                Spacer()
                SecureField("Cryptogramme", text: $cryptogramme).frame(width: 140)
            }
        }
    }

    @ViewBuilder private var champsDeNote: some View {
        Section("Contenu") {
            TextField("Votre note", text: $contenu, axis: .vertical)
                .lineLimit(8...20)
        }
    }

    // ─── Lire et écrire l'élément ─────────────────────────────────────────────

    private func charger() {
        switch cible {
        case .nouveau(let proposee):
            sorte = proposee
        case .existant(let entree):
            nom = entree.item.name
            notes = entree.item.notes ?? ""
            dossier = entree.item.folder ?? ""
            switch entree.item.data {
            case .login(let connexion):
                sorte = .connexion
                identifiant = connexion.username
                motDePasse = connexion.password
                adresse = connexion.uris.first ?? ""
                totp = connexion.totp ?? ""
            case .secureNote(let note):
                sorte = .note
                contenu = note.content
            case .card(let carte):
                sorte = .carte
                titulaire = carte.cardholder
                numero = carte.number
                mois = carte.expMonth
                annee = carte.expYear
                cryptogramme = carte.code
            }
        }
    }

    private func construire() -> VaultItem {
        let data: ItemData
        switch sorte {
        case .connexion:
            data = .login(
                Login(
                    username: identifiant, password: motDePasse,
                    uris: adresse.isEmpty ? [] : [adresse],
                    totp: totp.isEmpty ? nil : totp,
                    passwordHistory: anciensMotsDePasse()))
        case .note:
            data = .secureNote(SecureNote(content: contenu))
        case .carte:
            data = .card(
                Card(
                    cardholder: titulaire, number: numero, expMonth: mois,
                    expYear: annee, code: cryptogramme))
        }
        return VaultItem(
            name: nom.trimmingCharacters(in: .whitespaces),
            notes: notes.isEmpty ? nil : notes,
            folder: dossier.isEmpty ? nil : dossier,
            data: data)
    }

    /// Un mot de passe remplacé rejoint l'historique plutôt que de disparaître : c'est ce
    /// que font la web app et l'iPhone, et c'est ce qui permet de récupérer un compte dont
    /// le changement de mot de passe a échoué à mi-chemin. Le plafond est le même des
    /// trois côtés, sans quoi un élément chiffré enflerait à chaque modification.
    private func anciensMotsDePasse() -> [String] {
        guard case .existant(let entree) = cible, let connexion = entree.login else { return [] }
        guard connexion.password != motDePasse, !connexion.password.isEmpty else {
            return Array(connexion.passwordHistory.prefix(VaultConstants.passwordHistoryLimit))
        }
        return Array(
            ([connexion.password] + connexion.passwordHistory)
                .prefix(VaultConstants.passwordHistoryLimit))
    }
}

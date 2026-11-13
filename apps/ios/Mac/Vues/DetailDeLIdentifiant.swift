import SwiftUI

/// La troisième colonne : ce que contient l'élément choisi.
///
/// Elle reste affichée pendant qu'on parcourt la liste, ce qui change la façon de s'en
/// servir : sur un téléphone, voir une fiche veut dire quitter la liste ; ici, les deux
/// se regardent ensemble.
struct DetailDeLIdentifiant: View {
    @EnvironmentObject private var store: VaultStore
    let entree: VaultEntry
    var modifier: () -> Void
    var supprimer: () -> Void

    @State private var devoile = false

    /// Un élément d'équipe sur lequel on n'a pas le droit d'écrire se regarde seulement.
    /// Une entrée illisible aussi : enregistrer écraserait un contenu qu'on n'a jamais lu.
    private var lectureSeule: Bool {
        !entree.lisible || (entree.origine.appartenance.map { !$0.peutEcrire } ?? false)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                entete
                if case .card(let carte) = entree.item.data {
                    champsDeLaCarte(carte)
                }
                if case .secureNote(let note) = entree.item.data, !note.content.isEmpty {
                    champ(titre: "Contenu") {
                        Text(verbatim: note.content)
                            .foregroundStyle(Color.gpInk)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if let login = entree.login {
                    identifiants(login)
                    if let config = login.totp.flatMap(Totp.parse) {
                        codeAUsageUnique(config)
                    }
                    if !login.uris.isEmpty {
                        adresses(login.uris)
                    }
                }
                if let notes = entree.item.notes, !notes.isEmpty {
                    champ(titre: "Notes") {
                        Text(verbatim: notes).textSelection(.enabled)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // La fiche change quand on passe d'une entrée à l'autre : le mot de passe
        // dévoilé ne doit pas rester dévoilé pour le suivant.
        .onChange(of: entree.id) { _, _ in devoile = false }
        .navigationTitle(entree.item.name)
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await store.toggleFavorite(entree) }
                } label: {
                    Label(
                        "Favori",
                        systemImage: store.isFavorite(entree) ? "star.fill" : "star")
                }
                .disabled(lectureSeule)
                .help("Mettre en favori")
            }
            ToolbarItem {
                Button(action: modifier) {
                    Label("Modifier", systemImage: "pencil")
                }
                .disabled(lectureSeule)
                .help("Modifier cet élément")
            }
            ToolbarItem {
                Button(action: supprimer) {
                    Label("Supprimer", systemImage: "trash")
                }
                .disabled(lectureSeule)
                .help("Mettre cet élément à la corbeille")
            }
        }
    }

    private var entete: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: entree.item.name)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.gpInk)
            if let etiquette = entree.origine.etiquette {
                Text(verbatim: etiquette)
                    .font(.footnote)
                    .foregroundStyle(Color.gpMuted)
            }
            if lectureSeule {
                Label("Lecture seule", systemImage: "eye")
                    .font(.caption)
                    .foregroundStyle(Color.gpMuted)
            }
        }
    }

    private func identifiants(_ login: Login) -> some View {
        champ(titre: "Identifiants") {
            ligne(intitule: "Nom d'utilisateur", valeur: login.username, copiable: login.username)
            Divider().overlay(Color.gpBorder)
            ligne(
                intitule: "Mot de passe",
                valeur: devoile ? login.password : String(repeating: "•", count: 10),
                copiable: login.password,
                monospace: devoile
            ) {
                Button(devoile ? "Masquer" : "Afficher") { devoile.toggle() }
                    .buttonStyle(.link)
            }
        }
    }

    private func codeAUsageUnique(_ config: OtpConfig) -> some View {
        champ(titre: "Code à usage unique") {
            // `TimelineView` réévalue chaque seconde : aucune minuterie à démarrer ni à
            // arrêter, et rien ne continue de tourner une fois la fenêtre fermée.
            TimelineView(.periodic(from: .now, by: 1)) { contexte in
                if let otp = Totp.code(for: config, at: contexte.date) {
                    HStack(spacing: 12) {
                        Text(verbatim: otp.code)
                            .font(.system(.title3, design: .monospaced, weight: .semibold))
                            .foregroundStyle(Color.gpInk)
                        ProgressView(
                            value: Double(otp.remaining), total: Double(config.period)
                        )
                        .progressViewStyle(.linear)
                        .frame(width: 90)
                        Text("Renouvelé dans \(otp.remaining) s")
                            .font(.caption)
                            .foregroundStyle(Color.gpMuted)
                        Spacer()
                        boutonCopier(otp.code)
                    }
                }
            }
        }
    }

    private func adresses(_ uris: [String]) -> some View {
        champ(titre: "Adresses") {
            ForEach(uris, id: \.self) { adresse in
                HStack {
                    if let url = URL(string: adresse) {
                        Link(adresse, destination: url).foregroundStyle(Color.gpAccentText)
                    } else {
                        Text(verbatim: adresse).foregroundStyle(Color.gpInk)
                    }
                    Spacer()
                    boutonCopier(adresse)
                }
            }
        }
    }

    /// Une carte bancaire. Le numéro et le cryptogramme se masquent comme un mot de
    /// passe : une fiche ouverte dans une salle de réunion n'a pas à les montrer, et le
    /// bouton « Copier » sert de toute façon plus souvent que la lecture.
    private func champsDeLaCarte(_ carte: Card) -> some View {
        champ(titre: "Carte") {
            ligne(intitule: "Titulaire", valeur: carte.cardholder, copiable: carte.cardholder)
            Divider().overlay(Color.gpBorder)
            ligne(
                intitule: "Numéro",
                valeur: devoile ? carte.number : masque(carte.number),
                copiable: carte.number,
                monospace: true
            ) {
                Button(devoile ? "Masquer" : "Afficher") { devoile.toggle() }
                    .buttonStyle(.link)
            }
            Divider().overlay(Color.gpBorder)
            ligne(
                intitule: "Expiration",
                valeur: "\(carte.expMonth)/\(carte.expYear)",
                copiable: "\(carte.expMonth)/\(carte.expYear)")
            Divider().overlay(Color.gpBorder)
            ligne(
                intitule: "Cryptogramme",
                valeur: devoile ? carte.code : String(repeating: "•", count: carte.code.count),
                copiable: carte.code,
                monospace: devoile)
        }
    }

    /// Les quatre derniers chiffres, le reste en points : c'est ce qui permet de
    /// reconnaître sa carte sans l'exposer.
    private func masque(_ numero: String) -> String {
        guard numero.count > 4 else { return String(repeating: "•", count: numero.count) }
        return String(repeating: "•", count: numero.count - 4) + numero.suffix(4)
    }

    // ─── Les briques ──────────────────────────────────────────────────────────

    private func champ<Contenu: View>(
        titre: LocalizedStringKey, @ViewBuilder contenu: () -> Contenu
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titre)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.gpMuted)
                .textCase(.uppercase)
            VStack(alignment: .leading, spacing: 8) { contenu() }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.gpSurface2, in: RoundedRectangle(cornerRadius: GP.radius))
        }
    }

    private func ligne<Accessoire: View>(
        intitule: LocalizedStringKey,
        valeur: String,
        copiable: String,
        monospace: Bool = false,
        @ViewBuilder accessoire: () -> Accessoire = { EmptyView() }
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(intitule).font(.caption).foregroundStyle(Color.gpMuted)
                Text(verbatim: valeur)
                    .font(monospace ? .system(.body, design: .monospaced) : .body)
                    .foregroundStyle(Color.gpInk)
                    .textSelection(.enabled)
            }
            Spacer()
            accessoire()
            boutonCopier(copiable)
        }
    }

    private func boutonCopier(_ valeur: String) -> some View {
        Button {
            Clipboard.copy(valeur)
        } label: {
            Image(systemName: "doc.on.doc")
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Color.gpAccentText)
        // Le presse-papiers s'efface tout seul au bout de trente secondes : on le dit,
        // sinon personne ne peut le savoir.
        .help("Copier — effacé du presse-papiers après 30 s")
        .disabled(valeur.isEmpty)
    }
}

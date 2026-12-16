import SwiftUI

/// Ce que l'on voit quand un champ réclame un identifiant : d'abord le déverrouillage,
/// puis la liste, les entrées du site en cours en tête.
///
/// La fenêtre est petite et surgit par-dessus le navigateur ; tout ce qui s'y trouve doit
/// se lire sans défilement dans le cas courant — deux ou trois entrées pour ce site. La
/// recherche est là pour les autres, et c'est elle qui manquait le plus longtemps sur
/// l'iPhone : un coffre de deux cents entrées se parcourt à l'aveugle au moment précis où
/// l'on est pressé.
struct RemplissageMac: View {
    @EnvironmentObject private var store: AutoFillStore

    @State private var motDePasse = ""
    @State private var recherche = ""
    @State private var biometrieDemandee = false

    var body: some View {
        ZStack {
            GhostBackground()
            if store.isUnlocked {
                liste
            } else {
                deverrouillage
            }
        }
        .frame(minWidth: 380, minHeight: 420)
        .task { await demanderLaBiometrie() }
    }

    // ─── Déverrouiller ────────────────────────────────────────────────────────

    private var deverrouillage: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)

            Image("LogoMark")
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 44)
                .neon()

            if store.hasSession {
                Text(verbatim: store.account)
                    .font(.footnote)
                    .foregroundStyle(Color.gpMuted)

                SecureField("Mot de passe maître", text: $motDePasse)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(Color.gpSurface2, in: RoundedRectangle(cornerRadius: GP.radius))
                    .overlay(
                        RoundedRectangle(cornerRadius: GP.radius)
                            .strokeBorder(Color.gpBorder, lineWidth: 1)
                    )
                    .foregroundStyle(Color.gpInk)
                    .frame(maxWidth: 280)
                    .onSubmit { Task { await store.unlock(password: motDePasse) } }

                Button("Déverrouiller") {
                    Task { await store.unlock(password: motDePasse) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(motDePasse.isEmpty || store.isBusy)
            } else {
                // Sans session déposée, l'extension n'a rien à ouvrir. Le dire, plutôt
                // que de montrer un champ qui ne mènera nulle part.
                Text("Ouvrez GhostPass et connectez-vous une fois pour activer le remplissage.")
                    .font(.callout)
                    .foregroundStyle(Color.gpMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }

            if let message = store.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Color.gpDanger)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }

            Spacer(minLength: 0)

            Button("Annuler") { store.cancel() }
                .buttonStyle(.link)
                .foregroundStyle(Color.gpMuted)
        }
        .padding(20)
    }

    // ─── Choisir ──────────────────────────────────────────────────────────────

    private var liste: some View {
        let proposees = filtrees(store.suggested)
        let autres = filtrees(store.others)
        return VStack(spacing: 0) {
            List {
                if !proposees.isEmpty {
                    Section("Pour ce site") {
                        ForEach(proposees) { entree in ligne(entree) }
                    }
                }
                if !autres.isEmpty {
                    Section(proposees.isEmpty ? "Coffre" : "Autres entrées") {
                        ForEach(autres) { entree in ligne(entree) }
                    }
                }
            }
            .searchable(text: $recherche, prompt: Text("Rechercher"))
            .scrollContentBackground(.hidden)
            .overlay {
                if proposees.isEmpty && autres.isEmpty {
                    ContentUnavailableView {
                        Label(titreDuVide, systemImage: iconeDuMode)
                    } description: {
                        if let message = store.errorMessage {
                            Text(verbatim: message)
                        } else {
                            Text("Le coffre déposé sur ce Mac ne contient rien.")
                        }
                    }
                    .foregroundStyle(Color.gpMuted)
                }
            }

            Divider()

            HStack {
                Spacer()
                Button("Annuler") { store.cancel() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(10)
        }
    }

    private func ligne(_ entree: VaultEntry) -> some View {
        Button {
            store.pick(entree)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: entree.item.name).foregroundStyle(Color.gpInk)
                    if let detail = sousTitre(entree) {
                        Text(verbatim: detail)
                            .font(.caption)
                            .foregroundStyle(Color.gpMuted)
                    }
                }
                Spacer()
                Image(systemName: "return")
                    .font(.caption)
                    .foregroundStyle(Color.gpMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// En mode code, la ligne montre le code calculé : c'est ce qu'on vient chercher, et
    /// le voir confirme qu'on prend la bonne entrée avant qu'il ne tourne.
    private func sousTitre(_ entree: VaultEntry) -> String? {
        switch store.demande {
        case .motDePasse:
            let identifiant = entree.login?.username ?? ""
            return identifiant.isEmpty ? nil : identifiant
        case .codeAUsageUnique:
            return store.code(pour: entree)
        }
    }

    private var titreDuVide: LocalizedStringKey {
        store.demande == .codeAUsageUnique ? "Aucun code à usage unique" : "Aucun identifiant"
    }

    private var iconeDuMode: String {
        store.demande == .codeAUsageUnique ? "number" : "person.badge.key"
    }

    /// Sur le nom **et** sur l'identifiant : un coffre contient souvent plusieurs entrées
    /// pour le même site, et c'est l'adresse de courriel qui les distingue.
    private func filtrees(_ entrees: [VaultEntry]) -> [VaultEntry] {
        let q = recherche.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return entrees }
        return entrees.filter { entree in
            if entree.item.name.lowercased().contains(q) { return true }
            if case .login(let connexion) = entree.item.data {
                if connexion.username.lowercased().contains(q) { return true }
                if connexion.uris.contains(where: { $0.lowercased().contains(q) }) { return true }
            }
            return false
        }
    }

    /// Touch ID une fois, au premier affichage. Posée en vain, elle n'est pas consommée :
    /// `unlockWithBiometrics` ne rend `true` que si la question a réellement été posée.
    private func demanderLaBiometrie() async {
        guard !biometrieDemandee, !store.isUnlocked else { return }
        biometrieDemandee = true
        if await store.unlockWithBiometrics() { return }
        biometrieDemandee = false
    }
}

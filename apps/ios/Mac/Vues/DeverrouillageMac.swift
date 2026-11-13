import SwiftUI

/// L'entrée : une carte posée au milieu de la fenêtre, pas un écran plein.
///
/// Une fenêtre de Mac n'a pas à être remplie. Le formulaire garde sa largeur de lecture
/// et se centre ; agrandir la fenêtre n'étire pas les champs sur 1 200 points, ce qui
/// obligerait l'œil à traverser l'écran entre l'intitulé et sa valeur.
struct DeverrouillageMac: View {
    @EnvironmentObject private var store: VaultStore

    @State private var serveur = ""
    @State private var courriel = ""
    @State private var motDePasse = ""
    @State private var secondFacteur = ""
    @State private var sessionEnregistree = true

    /// Au premier lancement il n'y a pas de session : le formulaire complet s'impose.
    private var premiereFois: Bool { !store.hasSavedSession }

    /// Le coffre s'ouvre-t-il d'un simple mot de passe, ou faut-il tout redonner ?
    private var reouverture: Bool { sessionEnregistree && !premiereFois }

    // Trois libellés nommés plutôt que trois ternaires dans la vue. Le vérificateur de
    // types renonçait sur la carte entière — « failed to produce diagnostic for
    // expression » —, et un ternaire entre deux littéraux lus comme des
    // `LocalizedStringKey` est ce qui lui coûte le plus cher.
    private var sousTitre: LocalizedStringKey {
        reouverture ? "Coffre enregistré sur ce Mac" : "Coffre chiffré de bout en bout"
    }

    private var intituleDeLAction: LocalizedStringKey {
        reouverture ? "Déverrouiller" : "Se connecter"
    }

    private var intituleDeLaBascule: LocalizedStringKey {
        sessionEnregistree ? "Utiliser un autre compte" : "Revenir au compte enregistré"
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            carte
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gpBase)
        .onAppear {
            serveur = store.savedServer
            courriel = store.savedEmail
            sessionEnregistree = store.hasSavedSession
        }
    }

    private var carte: some View {
        VStack(alignment: .leading, spacing: 16) {
            entete
            identite
            champSecret("Mot de passe maître", texte: $motDePasse)
            secondFacteurSiDemande
            erreurSiPresente
            actions
            biometrieSiDisponible
        }
        .padding(28)
        // La largeur de lecture : assez pour une adresse de serveur, pas plus.
        .frame(width: 420)
        .background(Color.gpSurface2, in: RoundedRectangle(cornerRadius: GP.radiusCard))
        .overlay(
            RoundedRectangle(cornerRadius: GP.radiusCard).stroke(Color.gpBorder, lineWidth: 1))
    }

    @ViewBuilder private var identite: some View {

        if !reouverture {
            champ("Serveur", texte: $serveur, indice: "https://pass.ghostsuite.cloud")
            champ("Adresse de courriel", texte: $courriel, indice: "vous@exemple.ch")
        } else {
            Text(verbatim: store.savedEmail)
                .foregroundStyle(Color.gpMuted)
        }
    }

    @ViewBuilder private var secondFacteurSiDemande: some View {
        if store.secondFacteurDemande {
            champ("Code à usage unique", texte: $secondFacteur, indice: "123456")
        }
    }

    @ViewBuilder private var erreurSiPresente: some View {
        if let erreur = store.errorMessage {
            Label(erreur, systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(Color.gpDanger)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var actions: some View {
        HStack {
                if !premiereFois {
                    Button(intituleDeLaBascule) {
                        sessionEnregistree.toggle()
                        store.errorMessage = nil
                    }
                    .buttonStyle(.link)
                }
                Spacer()
            Button(intituleDeLAction) {
                Task { await entrer() }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(motDePasse.isEmpty || store.isBusy)
        }
    }

    @ViewBuilder private var biometrieSiDisponible: some View {
        if store.canUnlockWithBiometrics {
            Button {
                Task { _ = await store.unlockWithBiometrics() }
            } label: {
                Label(
                    "Déverrouiller avec \(store.biometryLabel)",
                    systemImage: store.biometryIcon)
            }
            .buttonStyle(.link)
        }
    }

    private var entete: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "GhostPass")
                .font(.title.weight(.semibold))
                .foregroundStyle(Color.gpInk)
            Text(sousTitre)
                .font(.callout)
                .foregroundStyle(Color.gpMuted)
        }
    }

    private func champ(
        _ intitule: LocalizedStringKey, texte: Binding<String>, indice: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(intitule).font(.caption).foregroundStyle(Color.gpMuted)
            TextField(indice, text: texte)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func champSecret(_ intitule: LocalizedStringKey, texte: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(intitule).font(.caption).foregroundStyle(Color.gpMuted)
            SecureField("", text: texte)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func entrer() async {
        if reouverture {
            // Le chemin ordinaire : la session est là, seule la phrase manque. Il marche
            // sans réseau, ce qui est le but — un coffre qui ne s'ouvre pas dans le train
            // ne sert à rien.
            await store.unlockOffline(password: motDePasse)
        } else {
            await store.signIn(
                server: serveur, email: courriel, password: motDePasse,
                totpCode: secondFacteur.isEmpty ? nil : secondFacteur)
        }
        if store.isUnlocked { motDePasse = "" }
    }
}

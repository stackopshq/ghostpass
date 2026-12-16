import SwiftUI

/// Entrer dans GhostPass — **le même écran que la connexion de GhostCal**, à la marque de
/// GhostPass.
///
/// Il se copie structure par structure : le fond de la suite avec son halo, l'enseigne sur
/// plaque, le titre, le sous-titre, puis une carte de verre portant les champs et les
/// actions. Les deux applications sont sœurs ; un écran d'entrée qui diverge fait douter
/// qu'elles viennent du même endroit, ce qu'un coffre chiffré ne peut pas se permettre.
///
/// Ce qui change du téléphone n'est pas la forme mais la place : la colonne garde sa
/// largeur de lecture et se centre dans la fenêtre. L'agrandir n'étire pas les champs sur
/// 1 200 points, ce qui obligerait l'œil à traverser l'écran entre un intitulé et sa
/// valeur.
struct DeverrouillageMac: View {
    @EnvironmentObject private var store: VaultStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var serveur = ""
    @State private var courriel = ""
    @State private var motDePasse = ""
    @State private var secondFacteur = ""
    @State private var sessionEnregistree = true

    /// Au premier lancement il n'y a pas de session : le formulaire complet s'impose.
    private var premiereFois: Bool { !store.hasSavedSession }

    /// Le coffre s'ouvre-t-il d'un simple mot de passe, ou faut-il tout redonner ?
    private var reouverture: Bool { sessionEnregistree && !premiereFois }

    var body: some View {
        ZStack {
            GhostBackground()

            ScrollView {
                VStack(spacing: 24) {
                    enseigne
                    carte
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 20)
                .padding(.vertical, 40)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear {
            serveur = store.savedServer
            courriel = store.savedEmail
            sessionEnregistree = store.hasSavedSession
        }
    }

    // ─── L'enseigne ───────────────────────────────────────────────────────────

    private var enseigne: some View {
        VStack(spacing: 10) {
            // La marque est sur fond transparent : posée à même l'écran, elle flotterait.
            // Une plaque franchement noire ou franchement blanche la détache — pas une
            // surface du thème, qui la ferait se fondre à nouveau.
            Image("LogoMark")
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
                .padding(14)
                .background(
                    colorScheme == .dark ? Color.black : Color.white,
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.gpBorder, lineWidth: 1)
                )
                // La marque rayonne : c'est le seul néon de cet écran, et c'est ce qui
                // rattache GhostPass au reste de la suite.
                .neon()

            Text(verbatim: "GhostPass")
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(Color.gpInk)

            // Deux `Text` plutôt qu'un ternaire : les deux branches sont des clefs de
            // traduction, et un ternaire les ramènerait à de simples chaînes.
            Group {
                if reouverture {
                    Text("Coffre enregistré sur ce Mac")
                } else {
                    Text("Coffre chiffré de bout en bout")
                }
            }
            .font(.footnote)
            .foregroundStyle(Color.gpMuted)
        }
    }

    // ─── La carte ─────────────────────────────────────────────────────────────

    private var carte: some View {
        VStack(alignment: .leading, spacing: 18) {
            identite
            champSecret("Mot de passe maître", texte: $motDePasse)
            secondFacteurSiDemande
            erreurSiPresente
            action
            autresChemins
        }
        .glassCard()
    }

    @ViewBuilder private var identite: some View {
        if reouverture {
            VStack(alignment: .leading, spacing: 4) {
                Text("Compte")
                    .font(.caption)
                    .foregroundStyle(Color.gpMuted)
                    .textCase(.uppercase)
                Text(verbatim: store.savedEmail).foregroundStyle(Color.gpInk)
            }
        } else {
            champ("Serveur", texte: $serveur, indice: "https://pass.ghostsuite.cloud")
            champ("Adresse de courriel", texte: $courriel, indice: "vous@exemple.ch")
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

    private var action: some View {
        Button {
            Task { await entrer() }
        } label: {
            // Deux libellés, pour la même raison que les deux sous-titres.
            if reouverture {
                Text("Déverrouiller")
            } else {
                Text("Se connecter")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .keyboardShortcut(.defaultAction)
        .disabled(motDePasse.isEmpty || store.isBusy)
    }

    @ViewBuilder private var autresChemins: some View {
        if store.canUnlockWithBiometrics {
            Button {
                Task { _ = await store.unlockWithBiometrics() }
            } label: {
                Label(
                    "Déverrouiller avec \(store.biometryLabel)",
                    systemImage: store.biometryIcon)
            }
            .buttonStyle(SecondaryButtonStyle())
        }

        if !premiereFois {
            Button {
                sessionEnregistree.toggle()
                store.errorMessage = nil
            } label: {
                if sessionEnregistree {
                    Text("Utiliser un autre compte")
                } else {
                    Text("Revenir au compte enregistré")
                }
            }
            .buttonStyle(.link)
            .foregroundStyle(Color.gpAccentText)
        }
    }

    // ─── Les champs ───────────────────────────────────────────────────────────
    //
    // `.plain` et non `.roundedBorder` : le champ du système porte sa propre bordure
    // claire, qui jure avec le verre de la carte. Celui-ci reprend la surface et la
    // bordure du thème, les mêmes que sur l'iPhone.

    private func champ(
        _ intitule: LocalizedStringKey, texte: Binding<String>, indice: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(intitule)
                .font(.caption)
                .foregroundStyle(Color.gpMuted)
                .textCase(.uppercase)
            TextField(indice, text: texte)
                .textFieldStyle(.plain)
                .padding(12)
                .background(Color.gpSurface2, in: RoundedRectangle(cornerRadius: GP.radius))
                .overlay(
                    RoundedRectangle(cornerRadius: GP.radius)
                        .strokeBorder(Color.gpBorder, lineWidth: 1))
                .foregroundStyle(Color.gpInk)
        }
    }

    private func champSecret(
        _ intitule: LocalizedStringKey, texte: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(intitule)
                .font(.caption)
                .foregroundStyle(Color.gpMuted)
                .textCase(.uppercase)
            SecureField("", text: texte)
                .textFieldStyle(.plain)
                .padding(12)
                .background(Color.gpSurface2, in: RoundedRectangle(cornerRadius: GP.radius))
                .overlay(
                    RoundedRectangle(cornerRadius: GP.radius)
                        .strokeBorder(Color.gpBorder, lineWidth: 1))
                .foregroundStyle(Color.gpInk)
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

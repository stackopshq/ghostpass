import SwiftUI

/// Les réglages, dans la fenêtre que ⌘, ouvre.
///
/// Sur l'iPhone ils vivent dans une feuille, faute de place ; ici ils ont leur fenêtre,
/// et les onglets sont la forme que tout le monde reconnaît.
struct ReglagesMac: View {
    @EnvironmentObject private var prefs: Preferences

    var body: some View {
        TabView {
            apparence
                .tabItem { Label("Apparence", systemImage: "paintbrush") }
            securite
                .tabItem { Label("Sécurité", systemImage: "lock") }
        }
        .frame(width: 460, height: 260)
    }

    private var apparence: some View {
        Form {
            Picker("Thème", selection: $prefs.apparence) {
                ForEach(Apparence.allCases) { choix in
                    Text(choix.libelle).tag(choix)
                }
            }
            Picker("Langue", selection: $prefs.langue) {
                ForEach(Langue.allCases) { choix in
                    // Le nom d'une langue s'écrit dans cette langue — voir `nomNatif`.
                    // Seul « Système » se traduit, et c'est le seul qui n'en a pas.
                    if let natif = choix.nomNatif {
                        Text(verbatim: natif).tag(choix)
                    } else {
                        Text("Système").tag(choix)
                    }
                }
            }
            Toggle("Afficher les logos des sites", isOn: $prefs.afficheLesIcones)
        }
        .formStyle(.grouped)
    }

    private var securite: some View {
        Form {
            Picker("Verrouiller le coffre", selection: $prefs.verrouillage) {
                ForEach(Verrouillage.allCases) { choix in
                    Text(choix.libelle).tag(choix)
                }
            }
            Text(
                "Pendant ce délai, le coffre reste ouvert en mémoire. Au-delà, le mot de passe maître est redemandé."
            )
            .font(.footnote)
            .foregroundStyle(Color.gpMuted)
        }
        .formStyle(.grouped)
    }
}

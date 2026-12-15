import SwiftUI

/// Les menus, et les raccourcis qui vont avec.
///
/// C'est ce qui sépare une application Mac d'une application de téléphone posée dans une
/// fenêtre : les commandes s'apprennent en ouvrant un menu, et se répètent au clavier.
/// Rien ici n'est une nouveauté fonctionnelle — ce sont les gestes qui existent déjà,
/// rendus atteignables sans la souris.
struct CommandesDuCoffre: Commands {
    @ObservedObject var store: VaultStore

    var body: some Commands {
        // Dans le menu de l'application, sous « À propos » : la place que lui donnent
        // toutes les applications macOS distribuées hors App Store.
        CommandGroup(after: .appInfo) {
            CommandeDeMiseAJour()
            Divider()
        }

        // Remplace le « Nouvel élément » que le menu Fichier propose par défaut.
        CommandGroup(replacing: .newItem) {
            Button("Nouvel identifiant") { NotificationCenter.default.post(name: .nouvelElement, object: nil) }
                .keyboardShortcut("n")
                .disabled(!store.isUnlocked)

            Divider()

            // Importer et exporter sont des commandes de fichier : c'est le menu où l'on
            // va les chercher, et pas les réglages, où elles passeraient pour un
            // interrupteur.
            Button("Importer un coffre…") {
                NotificationCenter.default.post(name: .importer, object: nil)
            }
            .disabled(!store.isUnlocked)

            Button("Exporter le coffre…") {
                NotificationCenter.default.post(name: .exporter, object: nil)
            }
            .disabled(!store.isUnlocked)
        }

        CommandMenu("Coffre") {
            Button("Verrouiller") { store.lock() }
                .keyboardShortcut("l")
                .disabled(!store.isUnlocked)

            Button("Actualiser") { Task { await store.refresh() } }
                .keyboardShortcut("r")
                .disabled(!store.isUnlocked)

            Divider()

            Button("Générateur de mot de passe…") {
                NotificationCenter.default.post(name: .generateur, object: nil)
            }
            .keyboardShortcut("g")
            .disabled(!store.isUnlocked)

            Button("Partager un secret…") {
                NotificationCenter.default.post(name: .partager, object: nil)
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(!store.isUnlocked)

            Button("Corbeille") {
                NotificationCenter.default.post(name: .corbeille, object: nil)
            }
            .disabled(!store.isUnlocked)

            Divider()

            Button("Se déconnecter") { Task { await store.signOut() } }
                .disabled(!store.isUnlocked)
        }
    }
}

/// Les commandes de menu parlent aux fenêtres par notification plutôt que par un état
/// partagé : une commande vaut pour la fenêtre de devant, et il peut y en avoir
/// plusieurs. Un `@State` dans l'application n'aurait pas su laquelle viser.
extension Notification.Name {
    static let nouvelElement = Notification.Name("ch.stackops.ghostpass.nouvelElement")
    static let generateur = Notification.Name("ch.stackops.ghostpass.generateur")
    static let partager = Notification.Name("ch.stackops.ghostpass.partager")
    static let corbeille = Notification.Name("ch.stackops.ghostpass.corbeille")
    static let importer = Notification.Name("ch.stackops.ghostpass.importer")
    static let exporter = Notification.Name("ch.stackops.ghostpass.exporter")
}

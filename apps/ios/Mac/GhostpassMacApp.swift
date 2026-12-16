import SwiftUI

/// GhostPass pour le Mac.
///
/// ─── Pourquoi une application à part, et pas l'écran de l'iPhone agrandi ───
///
/// Le coffre, les services et le thème sont les mêmes — ils vivent dans `Ghostpass/Model`,
/// `Ghostpass/Services` et `Ghostpass/Theme`, et cette cible-ci les compile tels quels.
/// Ce qui ne se partage pas, c'est **l'interface** : une vue d'iPhone est une pile
/// d'écrans qu'on empile et qu'on dépile, avec des feuilles modales pour tout ce qui
/// dépasse. Posée dans une fenêtre de 1 200 points, elle donne une colonne étroite au
/// milieu du vide, et chaque détour par une feuille masque ce qu'on regardait.
///
/// Un Mac attend l'inverse : trois colonnes qu'on parcourt du regard, une barre de menus
/// où les commandes s'apprennent, des raccourcis, et une fenêtre qu'on redimensionne.
/// C'est ce que fait GhostCal, et c'est ce que fait ce dossier `Mac/`.
@main
struct GhostpassMacApp: App {
    @StateObject private var store = VaultStore()
    @StateObject private var prefs = Preferences.shared

    init() {
        // Aucune réponse réseau ne touche le disque — même raison que sur iOS : les
        // requêtes d'icônes porteraient dans leur URL la liste des sites du coffre, que
        // le chiffrement de bout en bout sert précisément à cacher.
        URLCache.shared = URLCache(memoryCapacity: 16 * 1024 * 1024, diskCapacity: 0)
    }

    var body: some Scene {
        WindowGroup {
            FenetreDuCoffre()
                .environmentObject(store)
                .environmentObject(prefs)
                .preferredColorScheme(prefs.colorScheme)
                .environment(\.locale, prefs.locale ?? Locale.current)
                // Une fenêtre plus étroite que cela donnerait trois colonnes illisibles ;
                // la barre latérale se replie d'elle-même bien avant.
                .frame(minWidth: 820, minHeight: 520)
        }
        .defaultSize(width: 1_180, height: 720)
        .commands { CommandesDuCoffre(store: store) }

        // ⌘, ouvre cette fenêtre : c'est le geste que tout le monde connaît sur un Mac,
        // et il vaut mieux que le menu à trois points de l'iPhone.
        Settings {
            ReglagesMac()
                .environmentObject(store)
                .environmentObject(prefs)
                .preferredColorScheme(prefs.colorScheme)
                .environment(\.locale, prefs.locale ?? Locale.current)
        }
    }
}

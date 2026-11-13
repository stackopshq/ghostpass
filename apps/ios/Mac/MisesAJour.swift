import Sparkle
import SwiftUI

/// Les mises à jour, sans repasser par le site.
///
/// ─── Pourquoi ce fichier existe ───
///
/// L'application Mac se distribue hors App Store : une image disque qu'on télécharge, et
/// rien derrière. Chaque correctif demanderait donc de retourner sur le site, de
/// retélécharger l'archive et de glisser l'application par-dessus l'ancienne. Personne ne
/// le fait, et le parc installé vieillit en silence — y compris pour un correctif de
/// sécurité, ce qui, pour un gestionnaire de mots de passe, est le cas qui compte.
///
/// C'est le même montage que GhostCal macOS, à la version du cadriciel près.
///
/// ─── Ce qu'il fait, et ce qu'il ne fait pas ───
///
/// Il vérifie une fois par jour, et **propose**. Jamais d'installation sans un clic : une
/// application qui vend la confidentialité et qui remplace son propre binaire sans qu'on
/// ait rien demandé envoie un drôle de message. Les trois réglages qui le disent sont
/// dans `Mac/Info.plist`.
///
/// Chaque mise à jour est signée par une clé Ed25519 **propre à Sparkle**, qui n'a rien à
/// voir avec le certificat Developer ID : celui-ci dit qui a produit l'application,
/// celle-là dit que ce flux-ci vient bien de nous. Un serveur qui servirait le site ne
/// pourrait pas pour autant pousser un binaire. `SUPublicEDKey` est encore vide : tant
/// qu'elle l'est, Sparkle refuse toute mise à jour, ce qui est la bonne panne.
enum MisesAJour {
    /// Démarré dès sa création : c'est ce que fait `startingUpdater: true`, et c'est ce
    /// qui pose la vérification périodique. Le laisser à `false` donnerait un menu qui
    /// répond et une application qui ne vérifie jamais d'elle-même.
    ///
    /// `static let` et non une propriété d'une vue : l'objet doit vivre aussi longtemps
    /// que l'application. Relâché, il emporte sa minuterie avec lui, et la vérification
    /// s'arrête sans que rien ne le dise.
    static let controleur = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )
}

/// « Rechercher les mises à jour… », là où macOS le met : dans le menu de l'application,
/// juste sous « À propos ». Assez haut pour qu'on le trouve sans le chercher, et pas dans
/// les Réglages, où il passerait pour une préférence.
///
/// L'élément s'éteint pendant une vérification — c'est `canCheckForUpdates` que Sparkle
/// publie — plutôt que d'empiler les demandes.
struct CommandeDeMiseAJour: View {
    @ObservedObject private var etat = EtatDeLaRecherche()

    var body: some View {
        Button("Rechercher les mises à jour…") {
            MisesAJour.controleur.checkForUpdates(nil)
        }
        .disabled(!etat.possible)
    }

    /// Un relais vers la propriété observable de Sparkle, qui est en Objective-C et ne
    /// se lit pas directement depuis SwiftUI.
    private final class EtatDeLaRecherche: ObservableObject {
        @Published var possible = false
        private var observation: NSKeyValueObservation?

        init() {
            observation = MisesAJour.controleur.updater.observe(
                \.canCheckForUpdates, options: [.initial, .new]
            ) { [weak self] updater, _ in
                Task { @MainActor in self?.possible = updater.canCheckForUpdates }
            }
        }
    }
}

#if canImport(UIKit)
    import UIKit
#else
    import AppKit
#endif
import UniformTypeIdentifiers

/// Copie de secrets dans le presse-papiers.
///
/// Toujours avec une date d'expiration : le presse-papiers d'iOS est lisible par
/// n'importe quelle application au premier plan, et il se synchronise avec les autres
/// appareils du même compte iCloud. Un mot de passe qui y reste jusqu'à la prochaine
/// copie est un mot de passe posé sur la table.
enum Clipboard {
    /// Trente secondes : le temps de coller, pas celui d'oublier.
    static let lifetime: TimeInterval = 30

    #if canImport(UIKit)
        static func copy(_ value: String) {
            UIPasteboard.general.setItems(
                [[UTType.utf8PlainText.identifier: value]],
                options: [
                    .expirationDate: Date().addingTimeInterval(lifetime),
                    // `localOnly` ferme le Presse-papiers universel. Sans elle, un mot de passe
                    // copié ici arrivait dans le presse-papiers de tous les Mac et iPad du même
                    // compte iCloud — et sur un Mac, n'importe quelle application le lit sans
                    // rien demander. L'expiration bornait la durée, pas la portée : ce sont deux
                    // options distinctes, et le commentaire ci-dessus nommait le risque que le
                    // code ne fermait pas.
                    .localOnly: true,
                ])
        }
    #else
        /// La même promesse sur le Mac, tenue autrement : `NSPasteboard` n'a ni date
        /// d'expiration ni option locale dans son écriture.
        ///
        /// - La portée se ferme avec `prepareForNewContents(with: .currentHostOnly)`, qui
        ///   est l'équivalent exact du `localOnly` d'iOS : le contenu ne part pas vers les
        ///   autres appareils du compte.
        /// - La durée se borne nous-mêmes, puisque personne ne le fera. On n'efface que si
        ///   le compteur de changements est resté le nôtre : sans cette condition, on
        ///   effacerait ce qu'une autre application a copié entre-temps — perdre le travail
        ///   de quelqu'un pour protéger un secret qui n'est déjà plus là.
        /// - `org.nspasteboard.ConcealedType` est la convention que suivent les
        ///   gestionnaires de presse-papiers pour ne pas garder un contenu sensible dans
        ///   leur historique. Elle ne protège de rien par elle-même ; elle évite qu'un
        ///   outil installé de bonne foi conserve ce que nous effaçons.
        static func copy(_ value: String) {
            let pb = NSPasteboard.general
            let compteur = pb.prepareForNewContents(with: .currentHostOnly)
            pb.setString(value, forType: .string)
            pb.setString("", forType: .init("org.nspasteboard.ConcealedType"))

            Task { @MainActor in
                try? await Task.sleep(for: .seconds(lifetime))
                guard NSPasteboard.general.changeCount == compteur else { return }
                NSPasteboard.general.clearContents()
            }
        }
    #endif
}

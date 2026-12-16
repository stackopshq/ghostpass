import AppKit
import SwiftUI

/// La protection des captures, version Mac.
///
/// Elle ne ressemble pas à celle d'iOS, et c'est tant mieux : là-bas il faut détourner la
/// couche de rendu d'un champ sécurisé, une technique non documentée qui peut cesser de
/// marcher à une version près. Ici le système le propose — `NSWindow.sharingType` est
/// public, et il couvre la capture d'écran, le partage d'écran et l'enregistrement vidéo,
/// trois choses que l'astuce d'iOS n'arrête pas toutes.
///
/// Une vue SwiftUI ne connaît pas sa fenêtre : il faut une vue AppKit pour la demander, et
/// attendre qu'elle en ait une — `viewDidMoveToWindow` est ce moment-là.
struct ProtecteurDeLaFenetre: NSViewRepresentable {
    /// Lève la protection, pour produire les images de la fiche. Comme sur iOS, cela n'est
    /// possible qu'en `DEBUG` : une protection qu'un argument de lancement désarme n'en
    /// est pas une.
    var desactivee: Bool = Self.captureDeFicheDemandee

    static var captureDeFicheDemandee: Bool {
        #if DEBUG
            return ProcessInfo.processInfo.arguments.contains("-captures-de-fiche")
        #else
            return false
        #endif
    }

    func makeNSView(context: Context) -> NSView { Vue(desactivee: desactivee) }

    func updateNSView(_ vue: NSView, context: Context) {
        (vue as? Vue)?.appliquer(desactivee: desactivee)
    }

    final class Vue: NSView {
        private var desactivee: Bool

        init(desactivee: Bool) {
            self.desactivee = desactivee
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("non disponible") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            appliquer(desactivee: desactivee)
        }

        func appliquer(desactivee: Bool) {
            self.desactivee = desactivee
            // `.none` : la fenêtre ne se laisse ni photographier ni diffuser. `.readOnly`
            // est le comportement ordinaire, celui de toutes les autres fenêtres.
            window?.sharingType = desactivee ? .readOnly : .none
        }
    }
}

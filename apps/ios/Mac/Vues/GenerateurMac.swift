import SwiftUI

/// Le générateur, comme un outil et non comme un bouton perdu dans un formulaire.
///
/// C'est ce que font Bitwarden et Dashlane, et la raison tient en un usage : on génère
/// souvent un mot de passe **avant** de savoir où on le rangera — pour un site qu'on est
/// en train de créer dans le navigateur, à côté. Obliger à ouvrir un élément d'abord
/// invente une étape.
struct GenerateurMac: View {
    @State private var options = GeneratorOptions()
    @State private var propose = PasswordGenerator.generate(GeneratorOptions())
    @State private var copie = false

    var body: some View {
        // Une colonne de lecture, centrée dans la grande fenêtre. Étirer un curseur et
        // quatre interrupteurs sur 1 200 points n'ajoute rien : le regard traverse
        // l'écran entre l'intitulé et sa commande.
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                resultat
                reglages
            }
            .frame(maxWidth: 460, alignment: .leading)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle("Générateur")
        .onChange(of: options) { _, _ in regenerer() }
    }

    private var resultat: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Une hauteur fixe : sans elle, la boîte grandit d'une ligne au gré de la
            // longueur et tout ce qui est dessous saute à chaque régénération.
            Text(verbatim: propose)
                .font(.system(.body, design: .monospaced, weight: .medium))
                .foregroundStyle(Color.gpInk)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.gpSurface2, in: RoundedRectangle(cornerRadius: GP.radius))

            HStack(spacing: 10) {
                Button {
                    Clipboard.copy(propose)
                    copie = true
                } label: {
                    Label(copie ? "Copié" : "Copier", systemImage: "doc.on.doc")
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .help("Copier — effacé du presse-papiers après 30 s")

                Button {
                    regenerer()
                } label: {
                    Label("Régénérer", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }

            // La force se mesure sur ce qui est proposé, pas sur les réglages : deux jeux
            // de cases cochées peuvent donner le même résultat. `PasswordHealth` rend un
            // niveau et sa couleur — les mêmes que la fiche d'un élément, pour qu'un
            // « Faible » veuille dire la même chose aux deux endroits.
            let force = PasswordHealth.force(propose)
            HStack(spacing: 8) {
                ProgressView(value: Double(force.niveau + 1), total: 5)
                    .progressViewStyle(.linear)
                    .tint(force.couleur)
                    .frame(width: 90)
                Text(force.libelle)
                    .font(.footnote)
                    .foregroundStyle(force.couleur)
            }
        }
    }

    private var reglages: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Un curseur plutôt qu'un champ : la longueur est un réglage qu'on essaie,
            // et le résultat se recalcule à mesure qu'on le déplace.
            HStack {
                Text("Longueur").foregroundStyle(Color.gpInk)
                Spacer()
                Text(verbatim: "\(options.length)")
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(Color.gpMuted)
                    .monospacedDigit()
            }
            Slider(
                value: Binding(
                    get: { Double(options.length) },
                    set: { options.length = Int($0) }
                ), in: 8...64, step: 1)

            Divider().overlay(Color.gpBorder)

            bascule("Minuscules", exemple: "a-z", actif: $options.lowercase)
            bascule("Majuscules", exemple: "A-Z", actif: $options.uppercase)
            bascule("Chiffres", exemple: "0-9", actif: $options.digits)
            bascule("Symboles", exemple: "!@#$…", actif: $options.symbols)
        }
        .glassCard()
    }

    /// Un interrupteur du système, à la taille du système — pas une ligne de formulaire
    /// de soixante-quinze points de haut, qui est ce que `Form` rendait ici.
    private func bascule(
        _ titre: LocalizedStringKey, exemple: String, actif: Binding<Bool>
    ) -> some View {
        Toggle(isOn: actif) {
            HStack(spacing: 8) {
                Text(titre).foregroundStyle(Color.gpInk)
                Text(verbatim: exemple)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Color.gpMuted)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private func regenerer() {
        propose = PasswordGenerator.generate(options)
        copie = false
    }
}

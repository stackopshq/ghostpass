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
        VStack(alignment: .leading, spacing: 18) {
            resultat
            reglages
            Spacer(minLength: 0)
        }
        .padding(20)
        .navigationTitle("Générateur")
        .onChange(of: options) { _, _ in regenerer() }
    }

    private var resultat: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: propose)
                .font(.system(.title3, design: .monospaced, weight: .medium))
                .foregroundStyle(Color.gpInk)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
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
        Form {
            // Un curseur plutôt qu'un champ : la longueur est un réglage qu'on essaie,
            // et le résultat se recalcule à mesure qu'on le déplace.
            VStack(alignment: .leading) {
                Text("Longueur — \(options.length) caractères")
                    .font(.caption)
                    .foregroundStyle(Color.gpMuted)
                Slider(
                    value: Binding(
                        get: { Double(options.length) },
                        set: { options.length = Int($0) }
                    ), in: 8...64, step: 1)
            }
            Toggle("Minuscules  a-z", isOn: $options.lowercase)
            Toggle("Majuscules  A-Z", isOn: $options.uppercase)
            Toggle("Chiffres  0-9", isOn: $options.digits)
            Toggle("Symboles  !@#$…", isOn: $options.symbols)
        }
        .formStyle(.grouped)
    }

    private func regenerer() {
        propose = PasswordGenerator.generate(options)
        copie = false
    }
}

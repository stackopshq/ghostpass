import SwiftUI

/// La santé du coffre, à la place qu'elle mérite.
///
/// C'est la meilleure idée de Dashlane : un mot de passe faible qu'on ne voit jamais ne
/// se change jamais. Sur l'iPhone, cet écran vit au fond d'un menu ; ici il est dans la
/// barre latérale, avec le nombre d'éléments à revoir.
///
/// Et c'est une **liste**, pas un tableau de bord : on choisit une ligne, la fiche s'ouvre
/// à droite, et le mot de passe se change dans la foulée. Un score sans porte de sortie
/// culpabilise sans rien régler.
struct SanteDuCoffreMac: View {
    @EnvironmentObject private var store: VaultStore
    @Binding var choisi: VaultEntry.ID?

    private var bilan: PasswordHealth.Bilan { PasswordHealth.bilan(store.entries) }

    var body: some View {
        List(selection: $choisi) {
            if bilan.estSain {
                Section {
                    Label("Rien à revoir", systemImage: "checkmark.seal")
                        .foregroundStyle(Color.gpSuccess)
                }
            }

            section(
                titre: "Mots de passe faibles",
                note: "Trop courts, ou faits d'une seule sorte de caractères.",
                entrees: bilan.faibles,
                icone: "exclamationmark.triangle",
                teinte: Color.gpDanger)

            section(
                titre: "Mots de passe réutilisés",
                note: "Le même mot de passe ouvre plusieurs comptes : une fuite les ouvre tous.",
                entrees: bilan.reutilises,
                icone: "doc.on.doc",
                teinte: Color.gpDanger)

            section(
                titre: "Sans code à usage unique",
                note: "Un second facteur protège même quand le mot de passe a fuité.",
                entrees: bilan.sansCode,
                icone: "number",
                teinte: Color.gpMuted)
        }
        .navigationTitle("Santé du coffre")
    }

    @ViewBuilder private func section(
        titre: LocalizedStringKey,
        note: LocalizedStringKey,
        entrees: [VaultEntry],
        icone: String,
        teinte: Color
    ) -> some View {
        if !entrees.isEmpty {
            Section {
                ForEach(entrees) { entree in
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: entree.item.name).foregroundStyle(Color.gpInk)
                            if let identifiant = entree.login?.username, !identifiant.isEmpty {
                                Text(verbatim: identifiant)
                                    .font(.caption)
                                    .foregroundStyle(Color.gpMuted)
                            }
                        }
                    } icon: {
                        Image(systemName: icone).foregroundStyle(teinte)
                    }
                    .tag(entree.id)
                }
            } header: {
                Text(titre)
            } footer: {
                Text(note).font(.caption).foregroundStyle(Color.gpMuted)
            }
        }
    }
}

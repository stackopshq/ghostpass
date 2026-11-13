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
                    Label {
                        Text("Rien à revoir").foregroundStyle(Color.gpInk)
                    } icon: {
                        Voyant(couleur: Color.gpSuccess)
                    }
                }
            }

            section(
                titre: "Mots de passe faibles",
                note: "Trop courts, ou faits d'une seule sorte de caractères.",
                entrees: bilan.faibles,
                // Le voyant de chaque ligne porte la force de **son** mot de passe :
                // rouge pour « très faible », orange pour « faible ». Une section entière
                // d'une seule couleur ne dit pas par où commencer.
                teinte: { entree in
                    PasswordHealth.force(entree.login?.password ?? "").couleur
                })

            section(
                titre: "Mots de passe réutilisés",
                note: "Le même mot de passe ouvre plusieurs comptes : une fuite les ouvre tous.",
                entrees: bilan.reutilises,
                teinte: { _ in Color.gpWarning })

            section(
                titre: "Sans code à usage unique",
                note: "Un second facteur protège même quand le mot de passe a fuité.",
                entrees: bilan.sansCode,
                teinte: { _ in Color.gpCaution })
        }
        .navigationTitle("Santé du coffre")
    }

    @ViewBuilder private func section(
        titre: LocalizedStringKey,
        note: LocalizedStringKey,
        entrees: [VaultEntry],
        teinte: @escaping (VaultEntry) -> Color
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
                        Voyant(couleur: teinte(entree))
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

/// Un voyant : un point de couleur, et rien d'autre.
///
/// Il remplace les symboles que portaient ces lignes — un triangle, deux feuilles, un
/// dièse. Un symbole doit s'apprendre avant de vouloir dire quelque chose, et celui des
/// réutilisés se lisait « fichier » plutôt que « danger ». Une couleur de feu se lit sans
/// légende, et le texte de la ligne dit déjà de quoi il s'agit.
///
/// Le halo n'est pas un ornement : il distingue le voyant d'une puce de liste, et c'est
/// aussi ce qui le garde visible pour un œil qui distingue mal le rouge du vert — la
/// taille et la position le désignent avant la teinte.
private struct Voyant: View {
    let couleur: Color

    var body: some View {
        Circle()
            .fill(couleur)
            .frame(width: 10, height: 10)
            .shadow(color: couleur.opacity(0.55), radius: 4)
            .frame(width: 16, alignment: .center)
            .accessibilityHidden(true)
    }
}

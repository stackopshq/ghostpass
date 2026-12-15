import SwiftUI

/// La première colonne : par où l'on entre dans le coffre.
///
/// Ce que l'iPhone cache derrière un menu — les dossiers, les équipes — est ici visible
/// en permanence, et c'est tout l'intérêt d'un grand écran : on voit ce qu'on a avant de
/// chercher ce qu'on veut.
struct BarreLaterale: View {
    @EnvironmentObject private var store: VaultStore
    @Binding var rayon: RayonDuCoffre

    var body: some View {
        List(selection: $rayon) {
            Section {
                Label("Tous les éléments", systemImage: "lock.square.stack")
                    .badge(store.entries.count)
                    .tag(RayonDuCoffre.tout)
                Label("Favoris", systemImage: "star")
                    .badge(store.favorites.count)
                    .tag(RayonDuCoffre.favoris)
            }

            // La navigation par sorte, empruntée à Bitwarden : on cherche « ma carte »
            // sans se rappeler dans quel dossier elle est rangée.
            Section("Types") {
                ForEach(SorteDElement.allCases) { sorte in
                    Label(sorte.titre, systemImage: sorte.icone)
                        .badge(store.entries.filter(sorte.correspond).count)
                        .tag(RayonDuCoffre.sorte(sorte))
                }
            }

            // La section paraît même vide, et le dit. Cachée, elle laissait la question
            // ouverte : ce coffre n'a-t-il aucun dossier, ou l'application ne sait-elle
            // pas les afficher ? Sur un Mac, la barre latérale est la carte du coffre ;
            // une carte qui omet ce qui manque ne se lit pas.
            Section("Dossiers") {
                if store.folderPaths.isEmpty {
                    Label("Aucun dossier", systemImage: "folder")
                        .foregroundStyle(Color.gpMuted)
                        .selectionDisabled()
                } else {
                    ForEach(store.folderPaths, id: \.self) { chemin in
                        Label(chemin, systemImage: "folder")
                            .badge(store.entries.filter { $0.item.folder == chemin }.count)
                            .tag(RayonDuCoffre.dossier(chemin))
                    }
                }
            }

            if !store.collectionsVisibles.isEmpty {
                Section("Équipes") {
                    ForEach(store.collectionsVisibles) { equipe in
                        Label {
                            Text(verbatim: equipe.nom)
                        } icon: {
                            // La pastille porte la couleur choisie pour l'équipe, la même
                            // que dans la liste et que sur le web.
                            Image(systemName: "person.2.fill")
                                .foregroundStyle(
                                    CouleurDEquipe.couleur(
                                        de: equipe.collections.first?.organisation ?? equipe.nom,
                                        choisies: store.couleursDEquipe))
                        }
                        .tag(RayonDuCoffre.equipe(equipe.nom))
                    }
                }
            }
            // Les outils, comme Dashlane les présente : visibles, pas enfouis.
            Section("Outils") {
                Label("Générateur", systemImage: "dice")
                    .tag(RayonDuCoffre.generateur)
                Label("Santé du coffre", systemImage: "heart.text.square")
                    .badge(aRevoir == 0 ? nil : Text(verbatim: "\(aRevoir)"))
                    .tag(RayonDuCoffre.sante)
            }

            Section {
                Label("Corbeille", systemImage: "trash")
                    .tag(RayonDuCoffre.corbeille)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) { etatDeLaConnexion }
    }

    /// Combien de mots de passe demandent un changement. La pastille ne paraît que s'il y
    /// en a : un « 0 » permanent à côté de « Santé » apprend à ne plus regarder.
    private var aRevoir: Int {
        let bilan = PasswordHealth.bilan(store.entries)
        return Set(bilan.faibles.map(\.id)).union(bilan.reutilises.map(\.id)).count
    }

    /// Hors ligne, il faut le dire ici plutôt qu'au-dessus de la liste : sur un Mac, le
    /// bandeau d'iOS mangerait la largeur d'une colonne qu'on regarde tout le temps.
    @ViewBuilder private var etatDeLaConnexion: some View {
        if store.isOffline {
            Button {
                Task { await store.refresh() }
            } label: {
                Label(
                    "Hors ligne — coffre affiché depuis cet appareil",
                    systemImage: "wifi.slash"
                )
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.gpMuted)
            .padding(10)
            .help("Réessayer maintenant")
            .task {
                // Le même réessai que sur l'iPhone et sur Android : toutes les trente
                // secondes tant que le bandeau est là, et rien quand tout va bien.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    if Task.isCancelled { return }
                    await store.refresh()
                }
            }
        }
    }
}

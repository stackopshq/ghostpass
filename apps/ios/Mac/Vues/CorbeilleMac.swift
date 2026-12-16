import SwiftUI

/// Ce qu'on a jeté, et qu'on peut encore reprendre.
///
/// La corbeille n'est pas dans `entries` : elle se demande au serveur quand on la
/// regarde, et elle n'encombre pas le coffre le reste du temps. C'est pour cela qu'elle
/// a son écran plutôt qu'un filtre — la liste du milieu, elle, ne connaît que ce qui est
/// chargé.
///
/// Deux gestes, et un seul est réversible : « Remettre dans le coffre », et « Supprimer
/// définitivement », qui demande confirmation parce que rien ne le rattrape.
struct CorbeilleMac: View {
    @EnvironmentObject private var store: VaultStore

    @State private var jetes: [VaultEntry] = []
    @State private var chargement = true
    @State private var aPurger: VaultEntry?

    var body: some View {
        List {
            ForEach(jetes) { entree in
                HStack(spacing: 12) {
                    Image(systemName: icone(entree))
                        .foregroundStyle(Color.gpMuted)
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: entree.item.name).foregroundStyle(Color.gpInk)
                        if let identifiant = entree.login?.username, !identifiant.isEmpty {
                            Text(verbatim: identifiant)
                                .font(.caption)
                                .foregroundStyle(Color.gpMuted)
                        }
                    }
                    Spacer()
                    Button("Remettre") {
                        Task {
                            await store.restore(entree)
                            await recharger()
                        }
                    }
                    .buttonStyle(.link)
                    Button {
                        aPurger = entree
                    } label: {
                        Image(systemName: "trash.slash")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Color.gpDanger)
                    .help("Supprimer définitivement")
                }
                .padding(.vertical, 2)
                .contextMenu {
                    Button("Remettre dans le coffre") {
                        Task {
                            await store.restore(entree)
                            await recharger()
                        }
                    }
                    Divider()
                    Button("Supprimer définitivement", role: .destructive) { aPurger = entree }
                }
            }
        }
        .overlay {
            if chargement {
                ProgressView()
            } else if jetes.isEmpty {
                ContentUnavailableView {
                    Label("Corbeille vide", systemImage: "trash")
                } description: {
                    Text("Les éléments supprimés viennent ici, et peuvent en ressortir.")
                }
                .foregroundStyle(Color.gpMuted)
            }
        }
        .navigationTitle("Corbeille")
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await recharger() }
                } label: {
                    Label("Actualiser", systemImage: "arrow.clockwise")
                }
                .help("Recharger la corbeille")
            }
        }
        .task { await recharger() }
        .alert(item: $aPurger) { entree in
            Alert(
                title: Text("Supprimer « \(entree.item.name) » définitivement ?"),
                message: Text("Rien ne le rattrape : le serveur n'en garde aucune copie."),
                primaryButton: .destructive(Text("Supprimer")) {
                    Task {
                        await store.purge(entree)
                        await recharger()
                    }
                },
                secondaryButton: .cancel(Text("Annuler")))
        }
    }

    private func recharger() async {
        chargement = true
        jetes = await store.loadTrash()
        chargement = false
    }

    private func icone(_ entree: VaultEntry) -> String {
        switch entree.item.data {
        case .login: return "person.badge.key"
        case .card: return "creditcard"
        case .secureNote: return "note.text"
        }
    }
}

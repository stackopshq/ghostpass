import SwiftUI

/// La fenêtre principale : trois colonnes quand le coffre est ouvert, un formulaire
/// centré quand il ne l'est pas.
///
/// `NavigationSplitView` n'est pas un choix d'esthétique. Sur un Mac, on compare : on
/// garde la liste sous les yeux pendant qu'on lit une fiche, on passe d'une entrée à la
/// suivante aux flèches, on cherche sans perdre sa place. Une pile d'écrans interdit tout
/// cela — chaque détour efface ce qu'on regardait.
struct FenetreDuCoffre: View {
    @EnvironmentObject private var store: VaultStore

    @State private var rayon: RayonDuCoffre = .tout
    @State private var choisi: VaultEntry.ID?
    @State private var recherche = ""

    var body: some View {
        Group {
            if store.isUnlocked {
                coffre
            } else {
                DeverrouillageMac()
            }
        }
        // La fenêtre refuse de se laisser photographier, partager ou enregistrer, comme
        // l'application iOS refuse la capture d'écran.
        .background(ProtecteurDeLaFenetre())
        .animation(.default, value: store.isUnlocked)
    }

    private var coffre: some View {
        NavigationSplitView {
            BarreLaterale(rayon: $rayon)
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 320)
        } content: {
            // Les outils prennent la place de la liste plutôt qu'une fenêtre à eux : le
            // générateur se lit d'un coup d'œil, et la santé du coffre **est** une liste
            // — on y choisit un mot de passe faible et sa fiche s'ouvre à droite, ce qui
            // est exactement le geste qu'on veut encourager.
            switch rayon {
            case .generateur:
                GenerateurMac()
                    .navigationSplitViewColumnWidth(min: 300, ideal: 360)
            case .sante:
                SanteDuCoffreMac(choisi: $choisi)
                    .navigationSplitViewColumnWidth(min: 300, ideal: 380)
            default:
                ListeDesIdentifiants(rayon: rayon, recherche: recherche, choisi: $choisi)
                    .navigationSplitViewColumnWidth(min: 260, ideal: 320)
            }
        } detail: {
            if let entree = store.entries.first(where: { $0.id == choisi }) {
                DetailDeLIdentifiant(entree: entree)
            } else {
                // Ni une erreur ni un écran vide : ce que l'on voit avant d'avoir choisi.
                ContentUnavailableView {
                    Label("Aucun élément sélectionné", systemImage: "lock.rectangle")
                } description: {
                    Text("Choisissez un identifiant dans la liste pour en voir le détail.")
                }
                .foregroundStyle(Color.gpMuted)
            }
        }
        // La recherche appartient à la barre de la fenêtre sur un Mac, pas à un champ
        // posé en haut de la liste.
        .searchable(text: $recherche, placement: .sidebar, prompt: "Rechercher")
        .task { await store.refresh() }
    }
}

/// Ce que la barre latérale permet de regarder.
///
/// La forme vient de Bitwarden, dont la navigation par **type** rend un service qu'aucun
/// dossier ne rend : on cherche souvent « ma carte » sans se souvenir où on l'a rangée. Et
/// de Dashlane, dont la meilleure idée est de mettre la **santé du coffre** dans la barre
/// plutôt qu'au fond d'un menu — un mot de passe faible qu'on ne voit jamais ne se change
/// jamais.
enum RayonDuCoffre: Hashable {
    case tout
    case favoris
    case sorte(SorteDElement)
    case dossier(String)
    case equipe(String)
    case generateur
    case sante
    case corbeille
}

/// Les trois sortes d'éléments qu'un coffre contient, telles que la barre latérale les
/// nomme. `ItemData` les porte déjà ; ceci leur donne un titre et une icône.
enum SorteDElement: String, CaseIterable, Identifiable, Hashable {
    case connexion
    case carte
    case note

    var id: String { rawValue }

    var titre: LocalizedStringKey {
        switch self {
        case .connexion: return "Connexions"
        case .carte: return "Cartes"
        case .note: return "Notes"
        }
    }

    var icone: String {
        switch self {
        case .connexion: return "person.badge.key"
        case .carte: return "creditcard"
        case .note: return "note.text"
        }
    }

    func correspond(_ entree: VaultEntry) -> Bool {
        switch (self, entree.item.data) {
        case (.connexion, .login): return true
        case (.carte, .card): return true
        case (.note, .secureNote): return true
        default: return false
        }
    }
}

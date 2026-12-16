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
    @State private var edition: CibleDEdition?
    @State private var aSupprimer: VaultEntry?
    @State private var partageOuvert = false
    @State private var importOuvert = false
    @State private var exportOuvert = false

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
            // La santé du coffre prend la place de la liste parce qu'elle **est** une
            // liste : on y choisit un mot de passe faible et sa fiche s'ouvre à droite,
            // ce qui est exactement le geste qu'on veut encourager.
            switch rayon {
            case .sante:
                SanteDuCoffreMac(choisi: $choisi)
                    .navigationSplitViewColumnWidth(min: 300, ideal: 380)
            case .corbeille:
                // La corbeille se demande au serveur et n'est pas dans `entries` : la
                // liste du milieu ne saurait pas l'afficher, et montrait un rayon vide.
                CorbeilleMac()
                    .navigationSplitViewColumnWidth(min: 340, ideal: 420)
            default:
                // Le générateur ne vide pas la colonne : le coffre reste sous les yeux
                // pendant qu'on fabrique un mot de passe, comme dans Bitwarden.
                ListeDesIdentifiants(
                    rayon: rayon == .generateur ? .tout : rayon,
                    recherche: recherche, choisi: $choisi,
                    modifier: { edition = .existant($0) },
                    supprimer: { aSupprimer = $0 }
                )
                .navigationSplitViewColumnWidth(min: 260, ideal: 320)
            }
        } detail: {
            // Un outil occupe la grande colonne, pas l'étroite : c'est la seule qui ait
            // la largeur de ses commandes. Posé dans celle du milieu, le générateur
            // rendait un formulaire de téléphone dans une colonne de 300 points.
            if rayon == .generateur {
                GenerateurMac()
            } else if let entree = store.entries.first(where: { $0.id == choisi }) {
                DetailDeLIdentifiant(
                    entree: entree,
                    modifier: { edition = .existant(entree) },
                    supprimer: { aSupprimer = entree })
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
        .toolbar {
            ToolbarItem {
                Button {
                    edition = .nouveau(sorteDuRayon)
                } label: {
                    Label("Nouvel élément", systemImage: "plus")
                }
                .keyboardShortcut("n")
                .help("Nouvel élément (⌘N)")
            }
        }
        // Une feuille plutôt qu'une fenêtre : on modifie l'élément qu'on regarde, et la
        // liste doit rester visible derrière pour qu'on sache lequel.
        .sheet(item: $edition) { cible in
            EditeurDElement(cible: cible)
                .environmentObject(store)
        }
        .sheet(isPresented: $partageOuvert) {
            PartageMac().environmentObject(store)
        }
        .sheet(isPresented: $importOuvert) {
            ImportMac().environmentObject(store)
        }
        .sheet(isPresented: $exportOuvert) {
            ExportMac().environmentObject(store)
        }
        // Supprimer ne se confirme pas par habitude : ici le contenu est chiffré et la
        // corbeille du serveur est la seule copie restante. Dire laquelle part évite de
        // confirmer la mauvaise ligne.
        .alert(item: $aSupprimer) { entree in
            Alert(
                title: Text("Supprimer « \(entree.item.name) » ?"),
                message: Text("L'élément part à la corbeille ; il pourra en être sorti."),
                primaryButton: .destructive(Text("Supprimer")) {
                    Task {
                        await store.delete(entree)
                        if choisi == entree.id { choisi = nil }
                    }
                },
                secondaryButton: .cancel(Text("Annuler")))
        }
        .onReceive(NotificationCenter.default.publisher(for: .nouvelElement)) { _ in
            edition = .nouveau(sorteDuRayon)
        }
        .onReceive(NotificationCenter.default.publisher(for: .generateur)) { _ in
            rayon = .generateur
        }
        .onReceive(NotificationCenter.default.publisher(for: .corbeille)) { _ in
            rayon = .corbeille
        }
        .onReceive(NotificationCenter.default.publisher(for: .partager)) { _ in
            partageOuvert = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .importer)) { _ in
            importOuvert = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .exporter)) { _ in
            exportOuvert = true
        }
        // La recherche appartient à la barre de la fenêtre sur un Mac, pas à un champ
        // posé en haut de la liste.
        .searchable(text: $recherche, placement: .sidebar, prompt: "Rechercher")
        .task { await store.refresh() }
    }

    /// Le type que propose « Nouvel élément », déduit de ce qu'on regarde : dans
    /// « Cartes », on veut une carte. Ailleurs, un identifiant — c'est ce qu'on crée
    /// neuf fois sur dix.
    private var sorteDuRayon: SorteDElement {
        if case .sorte(let sorte) = rayon { return sorte }
        return .connexion
    }
}

/// Ce que la feuille d'édition a devant elle.
///
/// `Identifiable` parce que `sheet(item:)` l'exige, et son identité porte la sorte : en
/// passant de « Nouvelle carte » à « Nouvelle note » sans fermer la feuille, SwiftUI doit
/// la reconstruire plutôt que garder le formulaire précédent.
enum CibleDEdition: Identifiable {
    case nouveau(SorteDElement)
    case existant(VaultEntry)

    var id: String {
        switch self {
        case .nouveau(let sorte): return "nouveau:" + sorte.rawValue
        case .existant(let entree): return entree.id
        }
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

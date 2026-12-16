import SwiftUI

/// La colonne du milieu : ce que contient le rayon choisi, filtré par la recherche.
///
/// La sélection se garde pendant qu'on lit la fiche à droite, et les flèches du clavier
/// passent d'une entrée à l'autre — c'est ce qu'on attend d'une liste sur un Mac, et ce
/// qu'une pile d'écrans ne peut pas donner.
struct ListeDesIdentifiants: View {
    @EnvironmentObject private var store: VaultStore
    let rayon: RayonDuCoffre
    let recherche: String
    @Binding var choisi: VaultEntry.ID?
    /// Ce que le menu contextuel déclenche. La liste ne modifie ni ne supprime
    /// elle-même : elle désigne la ligne, la fenêtre tient la feuille et l'alerte — une
    /// seule, partagée avec la fiche de droite, plutôt qu'une par colonne.
    var modifier: (VaultEntry) -> Void
    var supprimer: (VaultEntry) -> Void

    var body: some View {
        List(visibles, selection: $choisi) { entree in
            LigneDIdentifiant(entree: entree)
                .tag(entree.id)
                .contextMenu {
                    Button("Modifier") { modifier(entree) }
                        .disabled(lectureSeule(entree))
                    Button("Copier le mot de passe") {
                        Clipboard.copy(entree.login?.password ?? "")
                    }
                    .disabled(entree.login?.password.isEmpty ?? true)
                    Divider()
                    Button("Supprimer", role: .destructive) { supprimer(entree) }
                        .disabled(lectureSeule(entree))
                }
        }
        .overlay {
            if visibles.isEmpty {
                if recherche.isEmpty {
                    ContentUnavailableView {
                        Label("Rien ici", systemImage: "tray")
                    } description: {
                        Text("Ce rayon ne contient aucun élément.")
                    }
                } else {
                    ContentUnavailableView.search(text: recherche)
                }
            }
        }
        .navigationTitle(titre)
    }

    /// Un élément d'équipe qu'on ne peut pas écrire, ou qu'on n'a pas su ouvrir, ne se
    /// modifie ni ne se supprime : l'enregistrer écraserait un contenu jamais lu.
    private func lectureSeule(_ entree: VaultEntry) -> Bool {
        !entree.lisible || (entree.origine.appartenance.map { !$0.peutEcrire } ?? false)
    }

    private var titre: String {
        switch rayon {
        case .tout: return "Coffre"
        case .favoris: return "Favoris"
        case .sorte(let sorte): return sorte.rawValue.capitalized
        case .dossier(let chemin): return chemin
        case .equipe(let nom): return nom
        case .corbeille: return "Corbeille"
        case .generateur, .sante: return ""
        }
    }

    /// Le rayon d'abord, la recherche ensuite. La recherche porte sur le nom, l'identifiant
    /// et l'équipe — jamais sur le mot de passe, qu'on ne déchiffre pas pour filtrer.
    private var visibles: [VaultEntry] {
        let dansLeRayon = store.entries.filter { entree in
            switch rayon {
            case .tout:
                return true
            case .favoris:
                return store.isFavorite(entree)
            case .dossier(let chemin):
                return entree.item.folder == chemin
            case .equipe(let nom):
                return entree.origine.nomDeLEquipe == nom
            case .sorte(let sorte):
                return sorte.correspond(entree)
            case .corbeille:
                // La corbeille se demande au serveur, elle n'est pas dans `entries` —
                // voir `loadTrash`. Tant qu'elle n'est pas chargée, ce rayon est vide
                // plutôt que trompeur.
                return false
            case .generateur, .sante:
                return false
            }
        }
        let q = recherche.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return dansLeRayon }
        return dansLeRayon.filter { entree in
            entree.item.name.localizedCaseInsensitiveContains(q)
                || (entree.login?.username ?? "").localizedCaseInsensitiveContains(q)
                || (entree.origine.nomDeLEquipe ?? "").localizedCaseInsensitiveContains(q)
                || (entree.item.folder ?? "").localizedCaseInsensitiveContains(q)
        }
    }
}

/// Une ligne : le nom, ce qui sert à le distinguer d'un homonyme, et d'où il vient.
private struct LigneDIdentifiant: View {
    @EnvironmentObject private var store: VaultStore
    let entree: VaultEntry

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: entree.item.name)
                    .foregroundStyle(Color.gpInk)
                HStack(spacing: 6) {
                    if let identifiant = entree.login?.username, !identifiant.isEmpty {
                        Text(verbatim: identifiant)
                    }
                    if let etiquette = entree.origine.etiquette {
                        Text(verbatim: etiquette)
                            .foregroundStyle(
                                CouleurDEquipe.couleur(
                                    de: entree.origine.appartenance?.organisation ?? "",
                                    choisies: store.couleursDEquipe))
                    }
                }
                .font(.caption)
                .foregroundStyle(Color.gpMuted)
            }
            Spacer(minLength: 0)
            if store.isFavorite(entree) {
                Image(systemName: "star.fill").foregroundStyle(Color.gpAccentText)
            }
            // Une entrée qu'on n'a pas pu déchiffrer se signale : sans cela, elle
            // ressemblerait à une entrée vide, et l'on croirait l'avoir perdue.
            if !entree.lisible {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.gpDanger)
            }
        }
        .padding(.vertical, 3)
    }
}

import SwiftUI

/// Le système visuel néon de la suite, partagé avec `ghostbit`, `ghostmon`, `ghostboard`,
/// `ghostauth` et `ghostcal`.
///
/// La structure est commune à tous les produits : une base sombre dérivée de Dracula, des
/// surfaces de verre fumé, et un halo coloré diffusé depuis le haut. Ce qui les distingue
/// est leur teinte néon, celle de leur logo — violet pour ghostbit, lime pour ghostmon,
/// orange pour ghostboard, menthe pour ghostauth, cyan pour ghostcal, jaune pour
/// ghostmail. Pour GhostPass, c'est le **bleu `#2E7DFF`**, seul créneau froid encore libre
/// et déjà celui de la marque.
///
/// Le néon n'est pas dans la couleur mais dans son rayonnement : deux halos superposés,
/// l'un serré et vif, l'autre large et discret. Voir `neon()`.
///
/// Les deux palettes existent, comme sur le web : le sombre est la teinte d'origine, le
/// clair une déclinaison de plein jour. On suit le réglage du système plutôt que d'imposer
/// l'un des deux.
extension Color {
    // ─── Base sombre commune à la suite (Dracula) ───

    /// Fond de page.
    static let gpBase = adaptative(sombre: 0x21222C, clair: 0xF5F8FC)
    /// Cartes et lignes.
    static let gpSurface = adaptative(sombre: 0x282A36, clair: 0xFFFFFF)
    /// Champs et surfaces imbriquées.
    static let gpSurface2 = adaptative(sombre: 0x323445, clair: 0xEEF3F9)
    /// Texte principal.
    static let gpInk = adaptative(sombre: 0xF8F8F2, clair: 0x0F1B2D)
    /// Texte secondaire.
    static let gpMuted = adaptative(sombre: 0x8B9CC8, clair: 0x5B6B82)

    // ─── Teinte de marque : bleu néon ───

    /// Accent plein : fonds de boutons, pastilles. Assez sombre pour porter du blanc.
    static let gpAccent = adaptative(sombre: 0x2E7DFF, clair: 0x1A4FCC)
    /// Accent en texte ou en icône. Sur fond de nuit, le bleu plein manque de clarté :
    /// c'est la teinte haute de la marque qui prend le relais.
    static let gpAccentText = adaptative(sombre: 0x7FB2FF, clair: 0x1A4FCC)
    /// Ce qui se pose sur `gpAccent`.
    static let gpOnAccent = Color.white
    /// La teinte du halo. Fixe : un néon garde sa couleur, c'est ce qui le fait lire comme
    /// une source lumineuse plutôt que comme une ombre portée teintée.
    static let gpNeon = Color(rgb: 0x2E7DFF)

    static let gpBorder = adaptativeAlpha(sombre: (0xFFFFFF, 0.08), clair: (0x0F172A, 0.10))
    static let gpBorderStrong = adaptativeAlpha(sombre: (0xFFFFFF, 0.16), clair: (0x0F172A, 0.16))

    /// Sémantiques, reprises telles quelles de la base Dracula partagée.
    static let gpDanger = adaptative(sombre: 0xFF5555, clair: 0xD11F45)
    static let gpSuccess = adaptative(sombre: 0x50FA7B, clair: 0x15803D)

    /// Les deux degrés entre « rien à signaler » et « danger ».
    ///
    /// Quatre couleurs de feu plutôt que deux : un coffre n'a pas deux états mais une
    /// pente, et « à surveiller » n'est pas « à corriger tout de suite ». Elles ne servent
    /// qu'à ça — ni accent, ni décor — pour que l'orange veuille dire la même chose
    /// partout où il paraît.
    static let gpWarning = adaptative(sombre: 0xFFB86C, clair: 0xB45309)
    static let gpCaution = adaptative(sombre: 0xF1FA8C, clair: 0xA16207)

    /// Une teinte fixe, en hexadécimal. Sert aux couleurs qui ne dépendent pas du thème :
    /// les pastilles d'initiale, dont la palette est partagée avec la web app.
    init(rgb: Int) {
        self.init(CouleurNative(rgb: rgb, alpha: 1))
    }

    private static func adaptative(sombre: Int, clair: Int) -> Color {
        adaptativeAlpha(sombre: (sombre, 1), clair: (clair, 1))
    }

    /// La même couleur dans les deux thèmes, résolue par le système au moment de peindre.
    ///
    /// Les deux plateformes savent le faire, et aucune des deux ne le dit pareil : iOS
    /// donne les `traits` de l'environnement, macOS l'apparence effective de la vue. Le
    /// reste du thème ignore cette différence — il demande une couleur, il en reçoit une.
    private static func adaptativeAlpha(
        sombre: (Int, CGFloat), clair: (Int, CGFloat)
    ) -> Color {
        #if canImport(UIKit)
            return Color(
                CouleurNative { traits in
                    let (rgb, alpha) = traits.userInterfaceStyle == .dark ? sombre : clair
                    return CouleurNative(rgb: rgb, alpha: alpha)
                })
        #else
            return Color(
                CouleurNative(name: nil) { apparence in
                    let nuit = apparence.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                    let (rgb, alpha) = nuit ? sombre : clair
                    return CouleurNative(rgb: rgb, alpha: alpha)
                })
        #endif
    }
}

/// La couleur du système, sous le nom qu'elle porte ici. `UIColor` et `NSColor` partagent
/// le constructeur qui nous sert ; seule leur façon de suivre le thème diffère.
#if canImport(UIKit)
    typealias CouleurNative = UIColor
#else
    typealias CouleurNative = NSColor
#endif

extension CouleurNative {
    fileprivate convenience init(rgb: Int, alpha: CGFloat) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha)
    }
}

/// Mesures partagées. Les mêmes que sur le web : contrôles à 8, cartes à 16.
enum GP {
    /// Les rayons de la charte partagée — `ghost-theme.css` de la suite, jetons
    /// `--radius` et `--radius-lg`.
    ///
    /// **Les boutons ne suivent pas `--radius-pill`, et c'est délibéré.** Le web les
    /// arrondit en pilule ; iOS les garde rectangulaires, décidé le 2026-08-31 en
    /// regardant l'écran : la barre de recherche appartient au système, elle ne peut pas
    /// devenir une pilule, et un bouton en pilule à côté d'un champ qui n'en est pas une
    /// jure davantage que l'écart avec le web.
    ///
    /// Une exception assumée et écrite n'est pas une dérive. Ce qui rendait l'ancien
    /// écart nuisible, c'est que personne ne savait qu'il existait.
    static let radius: CGFloat = 12
    static let radiusCard: CGFloat = 18
    static let gap: CGFloat = 12
    static let padding: CGFloat = 16
    static let paddingCard: CGFloat = 24
}

/// Le halo néon de la suite : deux rayonnements superposés, l'un serré et vif, l'autre
/// large et diffus.
///
/// C'est la transposition exacte du `--brand-glow` partagé — `drop-shadow(0 0 8px …0.6)`
/// puis `drop-shadow(0 0 20px …0.35)`. Les deux comptent : un seul halo fait une tache
/// molle, tandis que la superposition d'un noyau net et d'une aura étalée est ce qui donne
/// l'impression d'une source de lumière. Le rayon est réduit en thème clair, où un néon
/// sur fond blanc devient une bavure.
struct Neon: ViewModifier {
    /// Multiplicateur d'intensité : 1 pour une marque, moins pour un détail.
    var force: Double = 1

    @Environment(\.colorScheme) private var schema

    func body(content: Content) -> some View {
        let echelle = schema == .dark ? force : force * 0.45
        return
            content
            .shadow(color: Color.gpNeon.opacity(0.60 * echelle), radius: 8 * echelle)
            .shadow(color: Color.gpNeon.opacity(0.35 * echelle), radius: 20 * echelle)
    }
}

extension View {
    /// Fait rayonner un élément dans la teinte de la marque.
    func neon(_ force: Double = 1) -> some View { modifier(Neon(force: force)) }
}

/// Le fond de l'application : nuit profonde et halo néon diffusé depuis le haut — la lueur
/// du fantôme, qui donne sa profondeur à l'ensemble sans rien coûter en lisibilité.
///
/// Le dégradé du fond est celui de la suite : quatre arrêts à 150°, teintés de la couleur
/// de marque, qui empêchent le noir d'être plat.
struct GhostBackground: View {
    @Environment(\.colorScheme) private var schema

    var body: some View {
        fond
            .overlay(alignment: .top) {
                RadialGradient(
                    colors: [Color.gpNeon.opacity(schema == .dark ? 0.26 : 0.12), .clear],
                    center: .top, startRadius: 0, endRadius: 520
                )
                .frame(height: 620)
                .offset(y: -140)
                .blur(radius: 40)
            }
            .ignoresSafeArea()
    }

    @ViewBuilder private var fond: some View {
        if schema == .dark {
            LinearGradient(
                colors: [
                    Color(rgb: 0x080D18), Color(rgb: 0x0A1220),
                    Color(rgb: 0x080F1A), Color(rgb: 0x090A10),
                ],
                startPoint: .top, endPoint: .bottom)
        } else {
            Color.gpBase
        }
    }
}

/// Carte de verre fumé : la surface translucide, bordée d'un filet clair.
struct GlassCard: ViewModifier {
    var padding: CGFloat = GP.paddingCard

    func body(content: Content) -> some View {
        // Apple (Materials) : pas de Liquid Glass dans la couche de contenu, et un matériau
        // standard plutôt qu'une teinte posée dessus. Le matériau suit de lui-même le mode
        // sombre, « Réduire la transparence » et « Augmenter le contraste » ; une couleur
        // semi-opaque et un filet dessinés à la main ne le font pas. Comme GhostCal.
        content
            .padding(padding)
            .background(.thinMaterial, in: rect)
    }

    private var rect: RoundedRectangle {
        RoundedRectangle(cornerRadius: GP.radiusCard, style: .continuous)
    }
}

extension View {
    func glassCard(padding: CGFloat = GP.paddingCard) -> some View {
        modifier(GlassCard(padding: padding))
    }
}

/// Action principale : un bloc d'accent plein, pleine largeur.
/// Bouton principal. Comme le secondaire, il honore le rôle destructif : un bouton qui
/// détruit ne doit pas ressembler à celui qui valide.
struct PrimaryButtonStyle: ButtonStyle {
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, weight: .semibold))
            .foregroundStyle(Color.gpOnAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                (configuration.role == .destructive ? Color.gpDanger : Color.gpAccent)
                    .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.35),
                in: RoundedRectangle(cornerRadius: GP.radius)
            )
            // Seule l'action disponible rayonne. Faire luire un bouton inerte reviendrait
            // à appeler l'œil vers ce sur quoi on ne peut pas appuyer.
            .neon(enabled ? (configuration.isPressed ? 0.5 : 0.85) : 0)
            .contentShape(RoundedRectangle(cornerRadius: GP.radius))
    }
}

/// Action secondaire : le même bloc, mais creusé plutôt que plein.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, weight: .medium))
            // Le rôle décide de la couleur.
            //
            // Un style personnalisé **écrase** le rendu que SwiftUI donne au rôle
            // destructif : « Supprimer ce groupe » portait bien `role: .destructive` et
            // s'affichait en bleu, comme n'importe quelle action ordinaire. Le défaut
            // paraît juste à la lecture du code et faux à l'écran — c'est celui qu'on ne
            // trouve qu'en regardant.
            //
            // Le lire ici plutôt qu'à chaque appel corrige la classe entière, y compris
            // les boutons qui n'existent pas encore.
            .foregroundStyle(
                configuration.role == .destructive ? Color.gpDanger : Color.gpAccentText
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                Color.gpSurface2.opacity(configuration.isPressed ? 0.6 : 1),
                in: RoundedRectangle(cornerRadius: GP.radius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: GP.radius)
                    .strokeBorder(Color.gpBorder, lineWidth: 1))
    }
}

/// Champ de saisie : surface creusée, bordure discrète, texte au repos lisible.
/// Le bouton principal d'un écran : le style du système, qui prend le Liquid Glass sur iOS 26.
///
/// Sur iOS 26, `glassProminent` teinté de l'accent, comme GhostCal : le verre réagit au
/// toucher, suit « Réduire la transparence » et s'estompe de lui-même quand le bouton est
/// désactivé. Avant iOS 26 il n'y a pas de verre à adopter : le style de GhostPass reste.
/// `actif` ne sert qu'à ce repli ; l'état réel vient de `.disabled`, posé par l'appelant.
struct ActionPrincipale: ViewModifier {
    var actif = true

    func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            content
                .buttonStyle(.glassProminent)
                .buttonSizing(.flexible)
                .controlSize(.large)
                .tint(.gpAccent)
        } else {
            content.buttonStyle(PrimaryButtonStyle(enabled: actif))
        }
    }
}

/// Le bouton secondaire : le verre clair d'iOS 26, le style de GhostPass avant.
///
/// Le rôle destructif est rendu par le système (texte rouge), ce qu'un style personnalisé
/// écrasait : voir `SecondaryButtonStyle`.
struct ActionSecondaire: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            content
                .buttonStyle(.glass)
                .buttonSizing(.flexible)
                .controlSize(.large)
                .tint(.gpAccentText)
        } else {
            content.buttonStyle(SecondaryButtonStyle())
        }
    }
}

extension View {
    func actionPrincipale(actif: Bool = true) -> some View {
        modifier(ActionPrincipale(actif: actif))
    }

    func actionSecondaire() -> some View { modifier(ActionSecondaire()) }
}

struct GhostFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(Color.gpInk)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.gpSurface2, in: RoundedRectangle(cornerRadius: GP.radius))
            .overlay(
                RoundedRectangle(cornerRadius: GP.radius)
                    .strokeBorder(Color.gpBorder, lineWidth: 1))
    }
}

extension View {
    func ghostField() -> some View { modifier(GhostFieldStyle()) }

    /// Intitulé de section : petites capitales espacées, comme sur le web.
    func sectionLabel() -> some View {
        font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .kerning(0.6)
            .foregroundStyle(Color.gpMuted)
    }
}

// ─── Structures d'écran ───

/// Un écran de la suite : le fond de nuit, et un contenu qui défile par-dessus.
struct GhostScreen<Contenu: View>: View {
    var espacement: CGFloat = 22
    @ViewBuilder var contenu: () -> Contenu

    var body: some View {
        ZStack {
            GhostBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: espacement) {
                    contenu()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

/// Une section : un intitulé en petites capitales, puis une carte qui réunit ses lignes.
struct GhostSection<Contenu: View>: View {
    // Clefs de traduction, pas des chaînes : ce qui s'écrit ici s'affiche, et doit donc
    // passer par le catalogue. Une `String` s'afficherait telle quelle, en français.
    var titre: LocalizedStringKey?
    var note: LocalizedStringKey?
    @ViewBuilder var contenu: () -> Contenu

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let titre { Text(titre).sectionLabel() }
            // Le même matériau que les cartes, sans filet : voir `GlassCard`.
            VStack(spacing: 0) { contenu() }
                .background(
                    .thinMaterial,
                    in: RoundedRectangle(cornerRadius: GP.radiusCard, style: .continuous))
            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Color.gpMuted)
                    .padding(.horizontal, 2)
            }
        }
    }
}

/// Un filet de séparation entre deux lignes d'une même carte.
struct GhostDivider: View {
    var body: some View {
        // Le séparateur du système : sa couleur et son épaisseur suivent le contraste choisi.
        Divider().padding(.leading, 14)
    }
}

/// Une ligne de consultation : un intitulé, une valeur, et ce qu'on peut en faire.
struct GhostRow<Actions: View>: View {
    /// L'intitulé, **déjà rendu**. C'était une `LocalizedStringKey`, ce qui convenait aux
    /// libellés de l'application mais pas aux noms venus du coffre : passer un nom
    /// d'élément par ce chemin le fait chercher dans le catalogue de traduction, et
    /// surtout interpréter ses `%@` comme un format. Un coéquipier pouvait ainsi nommer un
    /// élément `%@ %@` et corrompre — voire faire tomber — l'écran des autres membres.
    /// En prenant un `Text`, l'appelant choisit explicitement entre `Text("clé")` et
    /// `Text(verbatim:)`, et le compilateur ne peut plus confondre les deux.
    let intitule: Text
    /// Le contenu du coffre, jamais traduit : un mot de passe reste ce qu'il est.
    let valeur: String
    var monospace = false
    var estSecret = false
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                intitule
                    .font(.caption)
                    .foregroundStyle(Color.gpMuted)
                // `.enabled` et `.disabled` sont deux types distincts : un ternaire ne
                // les unifie pas. Le modificateur ne porte donc que sur ce qui se copie.
                Group {
                    if estSecret {
                        Text(verbatim: valeur)
                    } else {
                        Text(verbatim: valeur).textSelection(.enabled)
                    }
                }
                .font(monospace ? .system(.body, design: .monospaced) : .body)
                .foregroundStyle(Color.gpInk)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            HStack(spacing: 14) { actions() }
                .foregroundStyle(Color.gpAccentText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}

/// Bouton d'action discret d'une ligne : une icône, une zone de frappe correcte.
struct GhostIconButton: View {
    let systemImage: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            // 44 points de zone de toucher, le minimum d'Apple (HIG, Accessibility), pour
            // une icône qui en dessine 30. La marge négative garde la place qu'elle occupait
            // dans la ligne : seule la zone sensible grandit.
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .padding(-7)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.gpAccentText)
    }
}

/// Ce que voit le sélecteur d'applications à la place du coffre : l'enseigne, rien d'autre.
///
/// iOS photographie l'écran quand l'application le quitte et garde cette vignette sur
/// disque. Un coffre déverrouillé s'y retrouverait en clair — noms de sites, identifiants —
/// visible d'un simple glissement, et lisible par qui inspecte le système de fichiers.
struct VoileDeConfidentialite: View {
    var body: some View {
        ZStack {
            GhostBackground()
            VStack(spacing: 12) {
                Image("LogoMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 56)
                Text("GhostPass")
                    .font(.system(.headline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Color.gpMuted)
            }
        }
        .ignoresSafeArea()
        .transition(.opacity)
        .accessibilityIdentifier("view.privacyVeil")
    }
}

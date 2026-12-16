package ch.stackops.ghostpass.theme

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * Le système visuel néon de la suite, porté depuis `apps/ios/Ghostpass/Theme/Theme.swift`.
 *
 * La structure est commune à tous les produits : une base sombre dérivée de Dracula, des
 * surfaces de verre fumé, et un halo coloré diffusé depuis le haut. Ce qui les distingue
 * est leur teinte néon, celle de leur logo — pour GhostPass, le **bleu `#2E7DFF`**.
 *
 * Le néon n'est pas dans la couleur mais dans son rayonnement : deux halos superposés,
 * l'un serré et vif, l'autre large et discret. Voir [neon].
 *
 * **Material 3 depuis décembre 2026** (demande de Kevin : suivre les guides d'Apple et de
 * Google, comme GhostCal). La règle §10 du brief voulait qu'Android reprenne les formes
 * d'iOS — cartes cerclées d'un filet, champs creusés, boutons qui rayonnent — pour éviter
 * « des composants Material simplement recolorés ». Elle est levée : sur Android, ce sont
 * les composants Material 3 qui se lisent comme natifs. L'identité tient au bleu de la
 * marque, porté par un schéma complet, et au halo du fond et du logo.
 */

// ─── Teinte de marque : bleu néon ───

/**
 * La teinte du halo. **Fixe** : un néon garde sa couleur, c'est ce qui le fait lire comme
 * une source lumineuse plutôt que comme une ombre portée teintée.
 */
val Neon = Color(0xFF2E7DFF)

private val SuccesSombre = Color(0xFF50FA7B)
private val SuccesClair = Color(0xFF15803D)

/** Les couleurs du produit, au-delà de ce que porte [MaterialTheme]. */
data class CouleursGhost(
    val base: Color,
    val surface: Color,
    val surface2: Color,
    val encre: Color,
    val attenue: Color,
    val accent: Color,
    val accentTexte: Color,
    val surAccent: Color,
    val bordure: Color,
    val bordureForte: Color,
    val danger: Color,
    val succes: Color,
    val sombre: Boolean,
)

val LocalCouleurs = staticCompositionLocalOf {
    couleursDe(sombre = true)
}

/**
 * Les couleurs de GhostPass, **tirées du schéma Material 3** plutôt que posées à la main.
 *
 * Un composant du système (dialogue, interrupteur, menu) lit le `MaterialTheme` ; nos
 * composants lisaient `LocalCouleurs`. Deux sources donnaient deux bleus et deux gris côte à
 * côte. Elles n'en font plus qu'une : chaque couleur nommée ici est un rôle du schéma.
 */
private fun couleursDe(sombre: Boolean): CouleursGhost {
    val s = if (sombre) SchemaSombre else SchemaClair
    return CouleursGhost(
        base = s.background,
        surface = s.surfaceContainerLow,
        surface2 = s.surfaceContainerHighest,
        encre = s.onSurface,
        attenue = s.onSurfaceVariant,
        accent = s.primary,
        accentTexte = s.primary,
        surAccent = s.onPrimary,
        bordure = s.outlineVariant,
        bordureForte = s.outline,
        danger = s.error,
        succes = if (sombre) SuccesSombre else SuccesClair,
        sombre = sombre,
    )
}

/**
 * Le schéma Material 3 complet, généré depuis la teinte de marque `#2E7DFF`
 * (material-color-utilities, `SchemeFidelity` : la variante qui garde la couleur source
 * reconnaissable, là où `TonalSpot` la délave en gris-bleu). Les 36 rôles sont posés :
 * un rôle oublié prend la valeur de base de Material, un violet qui n'est pas le nôtre.
 */
val SchemaClair = lightColorScheme(
    primary = Color(0xFF0057C3),
    onPrimary = Color(0xFFFFFFFF),
    primaryContainer = Color(0xFF0F6EF0),
    onPrimaryContainer = Color(0xFFFEFCFF),
    inversePrimary = Color(0xFFAFC6FF),
    secondary = Color(0xFF455D93),
    onSecondary = Color(0xFFFFFFFF),
    secondaryContainer = Color(0xFFABC3FF),
    onSecondaryContainer = Color(0xFF364F84),
    tertiary = Color(0xFF994200),
    onTertiary = Color(0xFFFFFFFF),
    tertiaryContainer = Color(0xFFC05400),
    onTertiaryContainer = Color(0xFFFFFBFF),
    background = Color(0xFFFAF8FF),
    onBackground = Color(0xFF191B23),
    surface = Color(0xFFFAF8FF),
    onSurface = Color(0xFF191B23),
    surfaceVariant = Color(0xFFDEE2F3),
    onSurfaceVariant = Color(0xFF424754),
    surfaceTint = Color(0xFF0059C7),
    inverseSurface = Color(0xFF2D3039),
    inverseOnSurface = Color(0xFFEFF0FB),
    error = Color(0xFFBA1A1A),
    onError = Color(0xFFFFFFFF),
    errorContainer = Color(0xFFFFDAD6),
    onErrorContainer = Color(0xFF93000A),
    outline = Color(0xFF727786),
    outlineVariant = Color(0xFFC2C6D7),
    scrim = Color(0xFF000000),
    surfaceBright = Color(0xFFFAF8FF),
    surfaceDim = Color(0xFFD8D9E4),
    surfaceContainerLowest = Color(0xFFFFFFFF),
    surfaceContainerLow = Color(0xFFF2F3FE),
    surfaceContainer = Color(0xFFECEDF8),
    surfaceContainerHigh = Color(0xFFE6E7F3),
    surfaceContainerHighest = Color(0xFFE1E2ED),
)

val SchemaSombre = darkColorScheme(
    primary = Color(0xFFAFC6FF),
    onPrimary = Color(0xFF002D6D),
    primaryContainer = Color(0xFF528DFF),
    onPrimaryContainer = Color(0xFF001841),
    inversePrimary = Color(0xFF0059C7),
    secondary = Color(0xFFAFC6FF),
    onSecondary = Color(0xFF122E62),
    secondaryContainer = Color(0xFF2C457A),
    onSecondaryContainer = Color(0xFF9CB4F0),
    tertiary = Color(0xFFFFB68F),
    onTertiary = Color(0xFF542100),
    tertiaryContainer = Color(0xFFE96C16),
    onTertiaryContainer = Color(0xFF321100),
    background = Color(0xFF10131B),
    onBackground = Color(0xFFE1E2ED),
    surface = Color(0xFF10131B),
    onSurface = Color(0xFFE1E2ED),
    surfaceVariant = Color(0xFF424754),
    onSurfaceVariant = Color(0xFFC2C6D7),
    surfaceTint = Color(0xFFAFC6FF),
    inverseSurface = Color(0xFFE1E2ED),
    inverseOnSurface = Color(0xFF2D3039),
    error = Color(0xFFFFB4AB),
    onError = Color(0xFF690005),
    errorContainer = Color(0xFF93000A),
    onErrorContainer = Color(0xFFFFDAD6),
    outline = Color(0xFF8C90A0),
    outlineVariant = Color(0xFF424754),
    scrim = Color(0xFF000000),
    surfaceBright = Color(0xFF363941),
    surfaceDim = Color(0xFF10131B),
    surfaceContainerLowest = Color(0xFF0B0E15),
    surfaceContainerLow = Color(0xFF191B23),
    surfaceContainer = Color(0xFF1D1F27),
    surfaceContainerHigh = Color(0xFF272A32),
    surfaceContainerHighest = Color(0xFF32353D),
)

/**
 * Mesures partagées, relevées dans `suite/docs/charte-mobile.md` §5.
 *
 * **Les jetons de `ghost-theme.css` font foi, pas l'implémentation d'iOS.** La charte le
 * dit d'expérience : sa première version avait été écrite en observant GhostPass iOS, qui
 * avait dérivé du web — cartes à 16 au lieu de 18 — et un document écrit en observant une
 * implémentation ne fait que graver sa dérive. Les valeurs ci-dessous viennent donc du CSS.
 *
 * Trois rayons distincts, et l'écart entre eux est délibéré : **un champ moins arrondi
 * qu'un bouton creuse la hiérarchie** entre ce qu'on remplit et ce sur quoi on appuie.
 * Les aplatir sur une seule valeur ferait disparaître cette lecture.
 */
object GP {
    /** `--radius-sm` : les champs de saisie. */
    val rayonChamp: Dp = 8.dp

    /**
     * `--radius` : les boutons.
     *
     * **Pas `--radius-pill`**, et c'est une exception assumée de la charte (§5, §7) : le web
     * arrondit ses boutons en pilule, iOS les garde rectangulaires parce que sa barre de
     * recherche appartient au système et ne peut pas devenir une pilule. Android reprend le
     * rectangle — non par imitation d'iOS, mais parce que le champ de recherche de Material
     * n'est pas une pilule non plus, et qu'un bouton en pilule posé à côté jurerait de la
     * même façon. Le motif est le même ; il a été revérifié plutôt que transposé.
     */
    val rayon: Dp = 12.dp

    /** `--radius-lg` : les cartes. */
    // Material 3 : moyen (12) pour les commandes, grand (16) pour les cartes.
    val rayonCarte: Dp = 16.dp

    val ecart: Dp = 12.dp
    val marge: Dp = 16.dp
    /** Marge intérieure d'une carte — absente du CSS, propre au mobile. */
    val margeCarte: Dp = 24.dp
    /** Écart entre deux champs. */
    val ecartChamps: Dp = 18.dp
    /** Écart d'un libellé à son champ. */
    val ecartLibelle: Dp = 7.dp
    /** Au-delà, sur tablette, les champs s'étirent et le formulaire perd sa forme. */
    val largeurMax: Dp = 420.dp
}

/**
 * **`testTagsAsResourceId` est posé ici, et c'est ce qui rend les `testTag` observables.**
 *
 * Sans ce drapeau, un `testTag` n'existe que pour les tests Compose ; il ne remonte dans
 * l'arbre d'accessibilité d'Android ni pour UiAutomator, ni pour `uiautomator dump`. Avec
 * lui, chaque `testTag` devient le `resource-id` du nœud — un champ qui **ne se prononce
 * pas**, et que `By.res` sait lire.
 *
 * Il est posé à la racine du thème plutôt qu'à chaque activité : les deux activités du
 * produit — l'écran principal et celui du remplissage — passent par ici, et l'oublier dans
 * l'une des deux rendrait ses témoins aveugles **sans rien afficher d'anormal**. C'est
 * exactement la classe de panne silencieuse qu'on cherche à éviter : un témoin qui ne
 * trouve plus rien accuse le produit.
 *
 * ## Vérifié à l'écran, et le premier contrôle mentait
 *
 * `uiautomator dump` montre bien les `resource-id` — le `FLAG_SECURE` du produit noircit les
 * captures d'image, pas l'arbre d'accessibilité. Le premier dépouillement n'en a pourtant
 * montré aucun, et la conclusion « le drapeau ne se propage pas aux descendants » était
 * fausse : **l'APK installé était périmé**. `:app:assembleDebugAndroidTest` compile bien le
 * paquet de test, mais ne reconstruit pas `app-debug.apk` ; l'installer après lui revient à
 * mesurer le code d'avant.
 *
 * Ce n'est pas une anecdote de construction, c'est l'instrument qui n'a pas su rougir : il a
 * rendu un arbre parfaitement bien formé, d'une application parfaitement lancée, et rien
 * dans sa sortie ne disait de quelle version. Reconstruire explicitement et regarder
 * l'horodatage de l'APK avant de l'installer coûte une ligne.
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun ThemeGhostPass(
    sombre: Boolean = isSystemInDarkTheme(),
    contenu: @Composable () -> Unit,
) {
    val couleurs = couleursDe(sombre)
    // On suit le réglage du système plutôt que d'imposer l'un des deux thèmes, comme sur le
    // web et sur iOS.
    val schema = if (sombre) SchemaSombre else SchemaClair
    // Les icônes des barres système suivent le thème **de l'application**, pas celui de
    // l'appareil : avec « Clair » choisi sur un téléphone en mode sombre, l'heure et la
    // batterie restaient blanches sur fond blanc, donc invisibles.
    val vue = LocalView.current
    if (!vue.isInEditMode) {
        SideEffect {
            val fenetre = vue.context.activite()?.window ?: return@SideEffect
            WindowCompat.getInsetsController(fenetre, vue).apply {
                isAppearanceLightStatusBars = !sombre
                isAppearanceLightNavigationBars = !sombre
            }
        }
    }
    CompositionLocalProvider(LocalCouleurs provides couleurs) {
        MaterialTheme(colorScheme = schema) {
            // L'application dessine sous les barres système (obligatoire à partir
            // d'Android 15, et demandé partout par `enableEdgeToEdge`). Le fond de la
            // suite remplit donc la bande de la barre d'état et celle des gestes, et le
            // contenu se tient entre les deux : sans cette marge, l'en-tête des écrans
            // passait sous l'heure, et « Terminé » des réglages devenait intouchable.
            Box(
                Modifier
                    .fillMaxSize()
                    .background(couleurs.base)
                    .windowInsetsPadding(WindowInsets.safeDrawing)
                    .semantics { testTagsAsResourceId = true },
            ) { contenu() }
        }
    }
}

/** L'activité qui porte ce contexte, s'il y en a une, sous les enveloppes éventuelles. */
private tailrec fun Context.activite(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activite()
    else -> null
}

/**
 * Le fond de l'application : nuit profonde et halo néon diffusé depuis le haut — la lueur
 * du fantôme, qui donne sa profondeur à l'ensemble sans rien coûter en lisibilité.
 *
 * Le dégradé du fond est celui de la suite : quatre arrêts, teintés de la couleur de
 * marque, qui empêchent le noir d'être plat. Le halo est un dégradé radial centré en haut,
 * flouté — c'est lui qui distingue cet écran d'un fond uni sombre.
 */
@Composable
fun FondGhost(modifier: Modifier = Modifier) {
    val couleurs = LocalCouleurs.current
    // La surface du schéma, et non un dégradé à part : la barre système, les feuilles et
    // les dialogues se posent sur cette couleur, et un fond différent les détacherait.
    val fond = Brush.verticalGradient(listOf(couleurs.base, couleurs.base))
    Box(modifier.fillMaxSize().background(fond)) {
        Box(
            Modifier
                .fillMaxWidth()
                .padding(bottom = 0.dp)
                .background(
                    Brush.radialGradient(
                        colors = listOf(
                            Neon.copy(alpha = if (couleurs.sombre) 0.26f else 0.12f),
                            Color.Transparent,
                        ),
                        center = Offset(0.5f, 0f),
                        radius = 900f,
                    ),
                )
                .blur(40.dp),
        )
    }
}

/**
 * Carte de verre fumé : la surface translucide, bordée d'un filet clair.
 *
 * L'opacité de 0,65 n'est pas un détail : c'est ce qui laisse transparaître le halo du
 * fond et fait lire la carte comme posée *sur* quelque chose. Une surface opaque donnerait
 * une boîte, et l'écran d'entrée ressemblerait à n'importe quel formulaire.
 *
 * **Écart avec la charte §4, assumé et à inscrire au tableau §7 : le flou d'arrière-plan
 * manque.** SwiftUI le donne (`.ultraThinMaterial`) ; Compose n'a aucun équivalent. Son
 * `Modifier.blur` floute le composant *lui-même*, pas ce qui est derrière — l'appliquer ici
 * rendrait les champs illisibles au lieu d'adoucir le fond. Un vrai flou d'arrière-plan
 * demande `RenderEffect`, disponible seulement à partir de l'API 31, alors que le `minSdk`
 * du produit est 24 ; le faire dépendre de la version donnerait deux apparences selon
 * l'appareil, ce qui est pire qu'une seule apparence assumée.
 *
 * Ce que la charte redoute — « sans lui la carte n'est qu'un rectangle gris » — est
 * partiellement évité ici parce que le fond n'est pas uni : c'est un dégradé portant un
 * halo radial, et la translucidité en laisse voir la variation. La carte lit donc comme une
 * surface posée sur une lueur, à défaut de lire comme du verre.
 */
@Composable
fun Modifier.carteDeVerre(marge: Dp = GP.margeCarte): Modifier {
    val couleurs = LocalCouleurs.current
    val forme = RoundedCornerShape(GP.rayonCarte)
    return this
        // Carte pleine de Material 3 : un conteneur de surface, sans bordure ni transparence.
        .background(couleurs.surface, forme)
        .padding(marge)
}

/**
 * Champ de saisie : surface creusée, bordure discrète, au rayon des **champs** (8).
 *
 * Moins arrondi que les boutons (12), délibérément : c'est ce qui distingue à l'œil ce
 * qu'on remplit de ce sur quoi on appuie.
 */
@Composable
fun Modifier.champGhost(): Modifier {
    val couleurs = LocalCouleurs.current
    val forme = RoundedCornerShape(GP.rayonChamp)
    return this
        .background(couleurs.surface2, forme)
        .border(1.dp, couleurs.bordure, forme)
}

/** La famille de caractères arrondie de l'enseigne, comme le `design: .rounded` d'iOS. */
val PoliceArrondie = FontFamily.SansSerif

/**
 * Fait rayonner un élément dans la teinte de la marque.
 *
 * Transposition du `--brand-glow` partagé — `drop-shadow(0 0 8px …0.6)` puis
 * `drop-shadow(0 0 20px …0.35)`. **Les deux comptent** : un seul halo fait une tache molle,
 * tandis que la superposition d'un noyau net et d'une aura étalée est ce qui donne
 * l'impression d'une source de lumière. Le rayon est réduit en thème clair, où un néon sur
 * fond blanc devient une bavure.
 *
 * Dessiné à la main plutôt que confié à `Modifier.shadow` : les couleurs d'ombre de Compose
 * ne sont honorées qu'à partir de l'API 28, et le `minSdk` du produit est 24. Sur un
 * appareil ancien, `shadow` aurait rendu une ombre grise — c'est-à-dire de la saleté sous
 * un bouton, là où on voulait de la lumière autour. Personne ne l'aurait vu depuis un
 * émulateur récent.
 */
@Composable
fun Modifier.neon(force: Float = 1f, rayon: Dp = GP.rayon): Modifier {
    val couleurs = LocalCouleurs.current
    val echelle = if (couleurs.sombre) force else force * 0.45f
    if (echelle <= 0f) return this
    return this.drawBehind {
        val forme = androidx.compose.ui.geometry.Size(size.width, size.height)
        // L'aura large et discrète, puis le noyau serré et vif, dans cet ordre : le second
        // se pose sur le premier.
        for ((etalement, opacite) in listOf(20.dp to 0.35f, 8.dp to 0.60f)) {
            val marge = etalement.toPx() * echelle
            drawRoundRect(
                brush = Brush.radialGradient(
                    colors = listOf(
                        Neon.copy(alpha = opacite * echelle),
                        Color.Transparent,
                    ),
                    center = androidx.compose.ui.geometry.Offset(
                        forme.width / 2f, forme.height / 2f),
                    radius = (maxOf(forme.width, forme.height) / 2f) + marge,
                ),
                topLeft = androidx.compose.ui.geometry.Offset(-marge, -marge),
                size = androidx.compose.ui.geometry.Size(
                    forme.width + marge * 2, forme.height + marge * 2),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(
                    (rayon.toPx() + marge)),
            )
        }
    }
}

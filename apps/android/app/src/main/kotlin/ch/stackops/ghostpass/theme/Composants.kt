package ch.stackops.ghostpass.theme

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.TextButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.ui.semantics.heading
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.layout.height
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.clickable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics

/**
 * Les composants du langage visuel de la suite.
 *
 * Portés de `Theme.swift`, pas approchés : ce sont eux qui font que l'application est le
 * petit frère de celle d'iOS plutôt qu'un cousin (§10).
 */

/**
 * Les deux repères d'un composant — et les confondre a coûté une icône.
 *
 * `identifiant` est ce par quoi un témoin **désigne** le composant ; `description` est ce
 * qu'un lecteur d'écran **prononce**. Ils logeaient au même endroit : la
 * `contentDescription` portait l'identifiant. Un composant ne pouvait donc pas avoir les
 * deux à la fois — lui donner une voix lui faisait perdre son nom de témoin, et garder son
 * nom de témoin le faisait annoncer « button.biometric » à haute voix.
 *
 * Le blocage était visible à l'écran : iOS pose sur son bouton biométrique une **icône
 * seule**, dont le nom parlé (« Déverrouiller avec Face ID ») est distinct de
 * l'identifiant de test. Android ne pouvait pas le suivre, et affichait un libellé en
 * toutes lettres à la place.
 *
 * `testTag` est l'emplacement prévu pour le premier. Le drapeau `testTagsAsResourceId`,
 * posé une fois à la racine du thème (voir [ThemeGhostPass]), le fait remonter dans l'arbre
 * d'accessibilité comme `resource-id` — un champ qu'UiAutomator lit par `By.res`, et qui
 * **ne se prononce pas**. Les deux repères redeviennent indépendants.
 */
fun Modifier.reperes(identifiant: String?, description: String? = null): Modifier = this
    .then(if (identifiant != null) Modifier.testTag(identifiant) else Modifier)
    .then(
        if (description != null) {
            Modifier.semantics { contentDescription = description }
        } else {
            Modifier
        },
    )

/**
 * Action principale : le bouton plein de Material 3, pleine largeur.
 *
 * Le composant du système plutôt qu'un bloc dessiné : il porte l'ondulation au toucher,
 * l'état désactivé, la hauteur minimale de 48 dp et le rôle de bouton pour TalkBack.
 * Le halo néon est retiré : Material 3 marque l'action principale par le remplissage, et
 * un éclat ajouté ne passe ni en mode clair ni en contraste élevé.
 */
@Composable
fun BoutonPrincipal(
    texte: String,
    actif: Boolean,
    occupe: Boolean = false,
    identifiant: String? = null,
    description: String? = null,
    onClick: () -> Unit,
) {
    Button(
        onClick = onClick,
        enabled = actif && !occupe,
        shape = RoundedCornerShape(GP.rayon),
        contentPadding = PaddingValues(vertical = 14.dp, horizontal = 24.dp),
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .reperes(identifiant, description),
    ) {
        if (occupe) {
            CircularProgressIndicator(
                Modifier.size(20.dp),
                color = MaterialTheme.colorScheme.onPrimary,
                strokeWidth = 2.dp,
            )
        } else {
            Text(texte, style = MaterialTheme.typography.labelLarge, fontSize = 16.sp)
        }
    }
}

/**
 * Action secondaire : le même bloc, mais creusé plutôt que plein.
 *
 * `contenu` remplace le texte quand le geste se reconnaît mieux à un symbole qu'il ne se
 * lit — le bouton biométrique d'iOS, qui porte une icône seule. Le bouton garde alors sa
 * forme, sa surface et sa zone de toucher ; seul ce qu'il montre change. `texte` reste
 * exigé parce qu'il sert de repli : un composant qui n'aurait *que* son icône n'aurait
 * rien à dire si l'icône venait à manquer, et une icône absente se lit comme un bouton
 * vide plutôt que comme un défaut.
 */
@Composable
fun BoutonSecondaire(
    texte: String,
    actif: Boolean = true,
    destructif: Boolean = false,
    identifiant: String? = null,
    description: String? = null,
    contenu: (@Composable () -> Unit)? = null,
    onClick: () -> Unit,
) {
    // Le bouton tonal de Material 3 : moins appuyé que le principal, plus présent qu'un
    // lien. Le rôle décide de la couleur, ici plutôt qu'à chaque appel : côté iOS,
    // « Supprimer ce groupe » portait un rôle destructif et s'affichait en bleu, parce
    // qu'un style personnalisé écrase le rendu que le système donne au rôle.
    val schema = MaterialTheme.colorScheme
    FilledTonalButton(
        onClick = onClick,
        enabled = actif,
        shape = RoundedCornerShape(GP.rayon),
        colors = if (destructif) {
            ButtonDefaults.filledTonalButtonColors(
                containerColor = schema.errorContainer,
                contentColor = schema.onErrorContainer,
            )
        } else {
            ButtonDefaults.filledTonalButtonColors()
        },
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .reperes(identifiant, description),
    ) {
        if (contenu != null) contenu() else Text(texte, style = MaterialTheme.typography.labelLarge)
    }
}

/** Un lien discret, en pied de carte. */
@Composable
fun LienDiscret(
    texte: String,
    actif: Boolean = true,
    identifiant: String? = null,
    // Le placement appartient à l'appelant, pas au composant : un lien posé dans une carte
    // et un lien posé en pleine page n'ont pas la même marge.
    modifierExterne: Modifier = Modifier,
    onClick: () -> Unit,
) {
    // Le bouton texte de Material 3 : une zone de toucher de 48 dp, là où un texte
    // cliquable n'offrait que la hauteur de sa ligne.
    TextButton(
        onClick = onClick,
        enabled = actif,
        contentPadding = PaddingValues(horizontal = 4.dp),
        modifier = modifierExterne.reperes(identifiant),
    ) { Text(texte, style = MaterialTheme.typography.labelLarge) }
}

/**
 * Intitulé de section : le sous-titre de liste de Material 3, en couleur primaire et en
 * casse normale. Les petites capitales sont la façon d'iOS ; Android ne les emploie pas.
 */
@Composable
fun IntituleDeSection(texte: String) {
    Text(
        texte,
        color = MaterialTheme.colorScheme.primary,
        style = MaterialTheme.typography.titleSmall,
        modifier = Modifier.semantics { heading() },
    )
}

/**
 * Un champ : le champ à contour de Material 3, son intitulé en étiquette flottante.
 *
 * L'étiquette reste visible pendant la saisie, ce qu'une invite seule ne fait pas : une
 * fois le champ rempli, on sait encore ce qu'on a tapé et où.
 */
@Composable
fun ChampGhost(
    intitule: String,
    valeur: String,
    invite: String,
    identifiant: String? = null,
    secret: Boolean = false,
    typeDeClavier: KeyboardType = KeyboardType.Text,
    onChange: (String) -> Unit,
) {
    OutlinedTextField(
        value = valeur,
        onValueChange = onChange,
        singleLine = true,
        // Un intitulé vide n'affiche rien : le champ vit alors dans une section qui porte
        // déjà son nom, et le répéter ferait lire deux réglages là où il n'y en a qu'un.
        label = if (intitule.isNotBlank()) ({ Text(intitule) }) else null,
        placeholder = { Text(invite) },
        visualTransformation =
            if (secret) PasswordVisualTransformation() else VisualTransformation.None,
        keyboardOptions = KeyboardOptions(keyboardType = typeDeClavier),
        shape = RoundedCornerShape(GP.rayonChamp),
        modifier = Modifier.fillMaxWidth().reperes(identifiant),
    )
}

/** Une valeur qu'on montre sans pouvoir la modifier — le compte d'une session enregistrée. */
@Composable
fun ValeurFigee(intitule: String, valeur: String) {
    OutlinedTextField(
        value = valeur,
        onValueChange = {},
        readOnly = true,
        singleLine = true,
        label = { Text(intitule) },
        shape = RoundedCornerShape(GP.rayonChamp),
        modifier = Modifier.fillMaxWidth(),
    )
}

/** La carte d'une section : la carte pleine de Material 3, sans bordure. */
@Composable
fun CarteDeSection(contenu: @Composable () -> Unit) {
    Card(
        shape = RoundedCornerShape(GP.rayonCarte),
        colors = CardDefaults.cardColors(
            containerColor = MaterialTheme.colorScheme.surfaceContainerLow,
        ),
        modifier = Modifier.fillMaxWidth(),
    ) { contenu() }
}

/** Un filet de séparation entre deux lignes d'une même carte — le `GhostDivider` d'iOS. */
@Composable
fun FiletDeSection() {
    HorizontalDivider(
        Modifier.padding(start = 16.dp),
        color = MaterialTheme.colorScheme.outlineVariant,
    )
}

/**
 * Une section entière : son intitulé en petites capitales, sa carte, et sa note en pied.
 *
 * C'est le `GhostSection` d'iOS au complet. La **note compte autant que le reste** : c'est
 * elle qui dit pourquoi une liste est là — « Trop courts, ou faits d'une seule sorte de
 * caractères », « Seuls les cinq premiers caractères de l'empreinte sont envoyés ». Une
 * liste de noms sans sa note laisse deviner le critère, et on devine mal.
 */
@Composable
fun SectionGhost(
    titre: String? = null,
    note: String? = null,
    contenu: @Composable () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (titre != null) IntituleDeSection(titre)
        CarteDeSection { contenu() }
        if (note != null) {
            Text(
                note,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                style = MaterialTheme.typography.bodySmall,
                modifier = Modifier.padding(horizontal = 4.dp),
            )
        }
    }
}

/**
 * L'ossature d'un écran de la suite : le fond, le défilement, et les marges.
 *
 * Le `GhostScreen` d'iOS. Les trois valeurs — 20 de marge latérale, 22 entre sections, 40
 * en pied — viennent de là-bas ; la quatrième est propre à Android : **le pied est plus
 * généreux qu'il n'y paraît** parce que la navigation par gestes se réserve une bande en
 * bas d'écran et avale les touchers qui y tombent. Un bouton parfaitement visible y est
 * parfaitement inerte, et cela se lit comme une panne.
 */
@Composable
fun EcranGhost(
    identifiant: String? = null,
    contenu: @Composable ColumnScope.() -> Unit,
) {
    Box(Modifier.fillMaxSize()) {
        FondGhost()
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 96.dp)
                .reperes(identifiant),
            verticalArrangement = Arrangement.spacedBy(22.dp),
            content = contenu,
        )
    }
}

/**
 * La barre d'une feuille modale, comme celle d'un dialogue plein écran de Material 3 :
 * l'action de retrait à gauche, le titre, l'action de validation à droite, en boutons
 * texte.
 */
@Composable
fun BarreDeFeuille(
    titre: String,
    gauche: String,
    identifiantGauche: String,
    surGauche: () -> Unit,
    droite: String? = null,
    identifiantDroite: String? = null,
    droiteActive: Boolean = true,
    surDroite: () -> Unit = {},
) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TextButton(onClick = surGauche, modifier = Modifier.reperes(identifiantGauche)) {
            Text(gauche)
        }
        Text(
            titre,
            color = MaterialTheme.colorScheme.onSurface,
            style = MaterialTheme.typography.titleLarge,
            maxLines = 1,
            modifier = Modifier.weight(1f).padding(horizontal = 8.dp),
        )
        if (droite != null) {
            TextButton(
                onClick = surDroite,
                enabled = droiteActive,
                modifier = Modifier.reperes(identifiantDroite),
            ) { Text(droite) }
        }
    }
}

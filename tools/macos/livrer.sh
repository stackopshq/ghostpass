#!/usr/bin/env bash
# Fabrique la version Mac livrable : signée Developer ID, notariée, agrafée, dans une
# image disque, avec l'entrée d'appcast que Sparkle ira lire.
#
# Rien ici n'est publié : le script dépose tout dans un dossier et s'arrête. La mise en
# ligne de l'image et de l'appcast est un geste à part, fait depuis suite-site.
#
#   tools/macos/livrer.sh [dossier-de-sortie]
#
# Prérequis, tous vérifiés avant de commencer :
#   - le certificat « Developer ID Application » dans le trousseau ;
#   - le profil « GhostPass Mac Developer ID » installé (voir docs/macos.md) ;
#   - la clé privée Sparkle dans le trousseau, compte `ghostpass` ;
#   - la clé d'API App Store Connect pour `notarytool`.
set -euo pipefail

RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SORTIE="${1:-$RACINE/build/macos}"
EQUIPE="9WHCJ5W7S6"
# Les profils sont nommés **par cible** dans `apps/ios/project.yml` : passés ici, ils
# s'appliqueraient aux deux, et l'extension se verrait proposer celui de l'application —
# « does not match the bundle ID », sur une ligne qui a l'air juste.
PROFIL_APP="GhostPass Mac Developer ID"
PROFIL_EXT="GhostPass AutoFill Mac Developer ID"
COMPTE_SPARKLE="ghostpass"
CLE_ASC="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_TR6QWX32HT.p8}"
ID_CLE_ASC="${ASC_KEY_ID:-TR6QWX32HT}"
EMETTEUR_ASC="${ASC_ISSUER_ID:-377225bb-69ce-4948-8d44-dacea921ab1e}"

echo "→ vérifications"
security find-identity -v -p codesigning | grep -q "Developer ID Application: .*($EQUIPE)" \
  || { echo "certificat Developer ID absent du trousseau" >&2; exit 1; }
for profil in "$PROFIL_APP" "$PROFIL_EXT"; do
  grep -qr "$profil" ~/Library/Developer/Xcode/UserData/Provisioning\ Profiles/ 2>/dev/null \
    || { echo "profil absent : $profil (voir docs/macos.md)" >&2; exit 1; }
done
[ -f "$CLE_ASC" ] || { echo "clé App Store Connect absente : $CLE_ASC" >&2; exit 1; }

# Sparkle garde sa clé privée dans le trousseau. `-p` ne fait que lire la moitié publique :
# s'il ne rend rien, la clé manque, et une version signée par personne ne s'installera
# nulle part — autant le savoir avant de notarier.
SPARKLE_BIN="$(find "$RACINE/apps/ios" ~/Library/Developer/Xcode/DerivedData "$SORTIE" \
  -name generate_appcast -type f 2>/dev/null | head -1 || true)"
[ -n "$SPARKLE_BIN" ] || { echo "outils Sparkle introuvables : compiler GhostpassMac une fois" >&2; exit 1; }
SPARKLE_BIN="$(dirname "$SPARKLE_BIN")"
"$SPARKLE_BIN/generate_keys" --account "$COMPTE_SPARKLE" -p >/dev/null \
  || { echo "clé Sparkle absente du trousseau (compte $COMPTE_SPARKLE)" >&2; exit 1; }

rm -rf "$SORTIE"
mkdir -p "$SORTIE"
ARCHIVE="$SORTIE/GhostpassMac.xcarchive"
EXPORT="$SORTIE/export"

echo "→ archive"
# Signature manuelle et profil nommé : l'automatique choisit un profil géré dans le nuage,
# qui ne contient pas le certificat Developer ID de cette machine.
xcodebuild -project "$RACINE/apps/ios/Ghostpass.xcodeproj" -scheme GhostpassMac \
  -configuration Release -archivePath "$ARCHIVE" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
  DEVELOPMENT_TEAM="$EQUIPE" \
  archive >"$SORTIE/archive.log" 2>&1

echo "→ export"
# L'export, et pas la copie du .app de l'archive : lui seul retire
# `com.apple.security.get-task-allow`, que le service de notarisation refuse.
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" \
  -exportOptionsPlist "$RACINE/apps/ios/ExportOptions-macos.plist" \
  >"$SORTIE/export.log" 2>&1

APP="$EXPORT/GhostpassMac.app"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
DMG="$SORTIE/GhostPass-$VERSION.dmg"

echo "→ vérification de ce qui va être livré"
codesign --verify --deep --strict "$APP"

# La sortie est capturée **avant** d'être filtrée, et ce n'est pas un détail de style :
# sous `pipefail`, un `grep -q` qui s'arrête au premier résultat ferme le tuyau, `codesign`
# meurt d'un SIGPIPE, et le pipeline rend 141 alors que la vérification vient de réussir.
# Le script refusait ainsi une application correctement durcie, en annonçant l'inverse de
# ce qu'il avait constaté.
SIGNATURE="$(codesign -dvvv "$APP" 2>&1)"
case "$SIGNATURE" in
  *"flags=0x10000(runtime)"*) ;;
  *) echo "durcissement absent : la notarisation refusera" >&2; exit 1 ;;
esac
DROITS="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null || true)"
case "$DROITS" in
  *get-task-allow*) echo "droit de débogage présent : la notarisation refusera" >&2; exit 1 ;;
esac

echo "→ image disque"
RACINE_DMG="$SORTIE/dmg"
mkdir -p "$RACINE_DMG"
cp -R "$APP" "$RACINE_DMG/GhostPass.app"
# Le raccourci vers /Applications : c'est tout ce que l'image doit apprendre à faire.
ln -s /Applications "$RACINE_DMG/Applications"
hdiutil create -volname GhostPass -srcfolder "$RACINE_DMG" -ov -format UDZO "$DMG" >/dev/null
codesign --sign "Developer ID Application: Clara Vanacker ($EQUIPE)" --timestamp "$DMG"

echo "→ notarisation (quelques minutes)"
xcrun notarytool submit "$DMG" --key "$CLE_ASC" --key-id "$ID_CLE_ASC" \
  --issuer "$EMETTEUR_ASC" --wait | tee "$SORTIE/notarisation.log" | tail -2
grep -q "status: Accepted" "$SORTIE/notarisation.log" \
  || { echo "refusée — xcrun notarytool log <id> pour savoir pourquoi" >&2; exit 1; }

# Agrafer, pour qu'un Mac hors ligne puisse vérifier sans joindre Apple.
xcrun stapler staple "$DMG" >/dev/null
spctl -a -t open --context context:primary-signature -v "$DMG"

echo "→ appcast"
# Signé par la clé Ed25519 de GhostPass, distincte de celle de GhostCal : une fuite ne
# doit pas donner le droit de pousser un binaire aux deux produits.
APPCAST="$SORTIE/appcast"
mkdir -p "$APPCAST"
cp "$DMG" "$APPCAST/"
"$SPARKLE_BIN/generate_appcast" --account "$COMPTE_SPARKLE" \
  --download-url-prefix "https://ghostsuite.cloud/ghostpass/" \
  --link "https://ghostsuite.cloud/ghostpass/" "$APPCAST" >/dev/null

echo
echo "prêt — rien n'a été publié :"
echo "  image   $DMG"
echo "  appcast $APPCAST/appcast.xml"

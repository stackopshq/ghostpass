#!/usr/bin/env bash
#
# Archive l'application iOS native, l'exporte signée et l'envoie sur TestFlight.
# Après ios/release.sh de Le Terrier : la même méthode, avec les variables d'équipe du
# groupe stackopsplatform :
#
#   DEVELOPMENT_TEAM   l'identifiant d'équipe. Pas un secret.
#   ASC_KEY_ID         la clé d'API App Store Connect. Pas un secret.
#   ASC_ISSUER_ID      son émetteur. Pas un secret.
#   ASC_KEY_B64 | ASC_KEY | ASC_KEY_PATH   le .p8 : base64, PEM ou chemin.
#   BUILD_NUMBER       facultatif ; sinon $CI_PIPELINE_IID, sinon l'heure.
#   MARKETING_VERSION  facultatif : la version affichée, sinon celle de project.yml.
#
# Puis le build est mis en test (testflight.py) : groupes internes, et externes après la
# revue bêta d'Apple.
#
# Signature automatique (-allowProvisioningUpdates avec la clé), pour l'application et son
# extension de remplissage automatique. Repris de GhostCal (tools/ios/release-ios.sh).
set -euo pipefail

PRODUIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IOS="$PRODUIT/apps/ios"

[ -n "${DEVELOPMENT_TEAM:-}" ] || { echo "DEVELOPMENT_TEAM is not set (see the header of this script)" >&2; exit 1; }
# shellcheck source=asc-key.sh
. "$PRODUIT/tools/ios/asc-key.sh"

for outil in xcodebuild xcrun xcodegen; do
  command -v "$outil" >/dev/null || { echo "$outil not found on this machine" >&2; exit 1; }
done

BUILD_NUMBER="${BUILD_NUMBER:-${CI_PIPELINE_IID:-$(date +%Y%m%d%H%M)}}"
echo "== build : $BUILD_NUMBER"
VERSION_ARGS=()
if [ -n "${MARKETING_VERSION:-}" ]; then
  VERSION_ARGS=(MARKETING_VERSION="$MARKETING_VERSION")
  echo "== version : $MARKETING_VERSION"
fi

# shellcheck source=mac-lock.sh
. "$PRODUIT/tools/ios/mac-lock.sh"
# Le verrou a remplacé le piège de asc-key.sh : la clé temporaire part avec lui.
trap 'rm -rf "$IOS_RUNNER_LOCK"; [ -n "$CLEAN_KEY" ] && rm -f "$CLEAN_KEY"' EXIT INT TERM

"$PRODUIT/tools/ios/build-xcframework.sh"
cd "$IOS"
xcodegen generate --quiet
rm -rf Release
mkdir -p Release

AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH"
  -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")

echo "== archive"
set -o pipefail
xcodebuild archive \
  -project Ghostpass.xcodeproj -scheme Ghostpass \
  -destination "generic/platform=iOS" \
  -archivePath Release/Ghostpass.xcarchive \
  -derivedDataPath .build/DerivedData-release \
  "${AUTH[@]}" \
  DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" ${VERSION_ARGS[@]+"${VERSION_ARGS[@]}"} \
  >Release/archive.log 2>&1 || { grep -E "error:|warning: .*(sign|provision)" Release/archive.log | head -40; exit 1; }
grep -E "^\*\* ARCHIVE" Release/archive.log || true

cat >Release/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>teamID</key><string>$DEVELOPMENT_TEAM</string>
	<key>destination</key><string>upload</string>
	<key>uploadSymbols</key><true/>
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

echo "== export et envoi sur TestFlight"
xcodebuild -exportArchive \
  -archivePath Release/Ghostpass.xcarchive \
  -exportPath Release/export \
  -exportOptionsPlist Release/ExportOptions.plist \
  "${AUTH[@]}" >Release/export.log 2>&1 || { grep -E "error|Error" Release/export.log | head -40; exit 1; }
tail -5 Release/export.log
echo "== build $BUILD_NUMBER envoyé"

# En test : les groupes de testeurs le reçoivent dès qu'Apple l'a traité (tools/ios/testflight.py).
python3 "$PRODUIT/tools/ios/testflight.py" "$BUILD_NUMBER"

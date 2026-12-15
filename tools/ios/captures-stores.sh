#!/usr/bin/env bash
# Les captures des fiches App Store, au format que lit soumission.py :
#
#   apps/ios/Vitrine/{iphone,ipad}/{fr,en}/*.jpg
#
# sur un iPhone 6,9 pouces (1320 x 2868) et un iPad 13 pouces (2064 x 2752), en français et
# en anglais. Chaque jeu est pris par captures-appstore.sh, qui vérifie déjà la taille
# native du simulateur ; ce script les range et les passe en JPEG, comme GhostCal.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IOS="$ROOT/apps/ios"
VITRINE="$IOS/Vitrine"
rm -rf "$VITRINE"

for appareil in iphone ipad; do
  case "$appareil" in
    iphone) nom="${GHOSTPASS_IPHONE:-iPhone 17 Pro Max}" taille="1320 2868" source="captures" ;;
    ipad) nom="${GHOSTPASS_IPAD:-iPad Pro 13-inch (M5)}" taille="2064 2752" source="captures-ipad" ;;
  esac
  for langue in fr en; do
    GHOSTPASS_APPAREIL="$nom" GHOSTPASS_LANGUE="$langue" "$ROOT/tools/ios/captures-appstore.sh"
    brut="$IOS/AppStore/$source"
    [ "$langue" = fr ] || brut="$brut-$langue"
    sortie="$VITRINE/$appareil/$langue"
    mkdir -p "$sortie"
    for png in "$brut"/*.png; do
      sips -s format jpeg -s formatOptions 92 "$png" --out "$sortie/$(basename "${png%.png}").jpg" >/dev/null
    done
    for jpg in "$sortie"/*.jpg; do
      lue="$(sips -g pixelWidth -g pixelHeight "$jpg" | awk '/pixel/{print $2}' | xargs)"
      [ "$lue" = "$taille" ] || { echo "$jpg : $lue au lieu de $taille" >&2; exit 1; }
    done
    echo "== $appareil/$langue : $(find "$sortie" -name '*.jpg' | wc -l | xargs) captures en ${taille/ / x }"
  done
done

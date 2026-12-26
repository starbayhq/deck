#!/bin/bash
# Puts the reviewed pictures from run.sh on the site, as WebP.
#
#   scripts/desktop/save.sh <folder with pictures> [desktop|windows|systems|comet]
set -eu
from=$(realpath "$1")
cd "$(dirname "$0")/../../public/screens"
save() { magick "$from/$1.png" "${@:3}" -strip -define webp:method=6 -quality 82 "$2.webp"; }

# Wide displays get two resolutions. Phones get their own full-height desktop.
screens() {
  for name; do
    save "$name" "$name"
    save "$name" "$name-small" -resize 50%
    save "$name-phone" "$name-phone" -resize '1040x>'
  done
}

case ${2:-all} in
  desktop) screens desktop theme; exit ;;
  windows) screens sunrise windows; exit ;;
  systems) screens systems-{overview,tasks,insights}; exit ;;
  comet|all) ;;
  *) echo "Unknown set of pictures: $2" >&2; exit 2 ;;
esac
for name in comet-{black,theme,red,green,blue,magenta,custom}; do save "$name" "$name" -resize '1300x1300>'; done
if [[ ${2:-} == comet ]]; then exit 0; fi
screens desktop theme sunrise windows systems-{overview,tasks,insights}
for name in launcher-{app,time,menu,clipboard,files,windows,emoji} dock-live dock-folder; do save "$name" "$name" -resize '1300x1300>'; done
for name in kit-12 kit-14; do save "$name" "$name"; done

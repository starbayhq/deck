#!/bin/bash
# Puts the pictures from run.sh on the site, as WebP.
#
#   scripts/desktop/save.sh <folder with pictures> [comet]
set -eu
from=$(realpath "$1")
cd "$(dirname "$0")/../../public/screens"
save() { magick "$from/$1.png" "${@:3}" -strip -define webp:method=6 -quality 82 "$2.webp"; }
for name in comet-{black,theme,red,green,blue,magenta,custom}; do save "$name" "$name" -resize '1300x1300>'; done
if [[ ${2:-} == comet ]]; then exit 0; fi
# Large, half as large, and a closer look for phones.
save desktop desktop; save desktop desktop-small -resize 50%
save desktop desktop-phone -crop 1720x1400+524+200 +repage -resize 1000x
save windows windows; save windows windows-small -resize 50%
save windows windows-phone -crop 1268x1500+0+60 +repage -resize 1000x
for name in launcher-{app,time,menu,clipboard,files,windows,emoji} dock-live dock-folder; do save $name $name -resize '1300x1300>'; done
for name in kit-12 kit-14; do save $name $name; done

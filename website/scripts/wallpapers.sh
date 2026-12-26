#!/usr/bin/env bash
# Publish only the illustrated scenes, never personal or stock wallpapers.
set -euo pipefail
CDPATH= cd -P -- "$(dirname -- "$0")/.."
parts=${PARTS_DIR:-../..}
out=public/wallpapers
mkdir -p "$out"
export MAGICK_THREAD_LIMIT=${MAGICK_THREAD_LIMIT:-2}

gallery() {
  local theme=$1 size=$2 name dir
  shift 2
  dir="$parts/starship-$theme"
  if [[ $theme == afterglow ]]; then cp "$dir/LICENSE" "$out/afterglow-LICENSE.txt"; fi
  for name; do
    local still="$dir/backgrounds/$name.webp"
    [[ $(magick identify -ping -format '%wx%h' "$still") == "$size" ]]
    magick "$still" -resize 880x -strip -quality 91 "$out/$name.webp"
    if [[ $name == 0[12]-* ]]; then
      ffmpeg -nostdin -v error -threads 2 -filter_threads 2 -i "$dir/backgrounds/intros/$name.mp4" \
        -vf 'scale=1280:-2:flags=lanczos' -an -c:v libvpx-vp9 -threads 3 -row-mt 1 \
        -deadline good -cpu-used 4 -crf 26 -b:v 0 -y "$out/$name.webm"
    fi
  done
}
gallery dawn 7680x4320 01-first-light 02-cloudbreak 03-first-orbit
gallery afterglow 7680x4800 01-flight-14-at-dawn 02-raptor 03-green-hour 04-afterimage

#!/bin/bash
# Takes the pictures of the desktop: Omarchy's own shell with Starship Dawn,
# Hatchway, Dockside and Comet, all turned on. It runs under Hyprland inside a
# headless Sway, in a sandbox with an empty home folder and no network, so
# nothing of it reaches the desktop it is started from.
#
#   scripts/desktop/run.sh <new folder for pictures and logs> [scene…]
#
# Each scene runs on a private desktop using the latest commits beside Deck.
# Keep at most two desktops in memory while capturing both layouts.
set -eu
here=$(dirname "$(realpath "$0")")

if [[ ${1:-} != --inside ]]; then
  set -o pipefail
  out=$(realpath -m "${1:?Name a folder for the pictures}"); shift
  (($#)) || set -- launcher launcher-phone windows windows-phone dock comet kit systems systems-phone
  deck=$(realpath "$here/../../..")
  parts=${PARTS_DIR:-$deck/..}
  mkdir -p "$out"; mkdir "$out/parts" "$out/logs"
  sources=(starship-dawn hatchway dockside comet)
  for scene; do
    if [[ ${scene%-phone} == systems ]]; then sources+=(systems); break; fi
  done
  for part in "${sources[@]}"; do
    repo=$parts/$part
    if [[ $part == starship-dawn ]]; then repo=${DAWN_DIR:-$repo}; fi
    mkdir "$out/parts/$part"
    git -C "$repo" archive HEAD | tar -x -C "$out/parts/$part"
  done
  mkdir "$out/parts/flight-kit"
  git -C "$deck" archive HEAD:flight-kit | tar -x -C "$out/parts/flight-kit"
  printf 'root:x:0:0::/root:/bin/bash\nyou:x:%s:%s::/home/you:/bin/bash\n' "$(id -u)" "$(id -g)" > "$out/passwd"
  # Hyprland needs a graphics card that Sway can draw on without a display.
  card=""
  for node in /sys/class/drm/renderD*; do
    [[ $(basename "$(readlink "$node/device/driver")") == nvidia ]] || card=/dev/dri/${node##*/}
  done
  [[ -n $card ]] || { echo "no graphics card to draw on"; exit 77; }
  children=()
  for scene; do
    if (( ${#children[@]} == 2 )); then
      wait "${children[0]}" || failed=1
      children=("${children[1]}")
    fi
    mkdir "$out/logs/$scene"
    # The time zone makes it nine in the morning, whenever this runs.
    bwrap --ro-bind / / --dev /dev --dev-bind "$card" "$card" --proc /proc --tmpfs /tmp --tmpfs /run/user --tmpfs /home \
      --ro-bind "$out/passwd" /etc/passwd --ro-bind "$here" /home/kit --bind "$out" /home/out \
      --dir /run/user/1000 --dir /home/you --unshare-net --unshare-pid --unshare-ipc --unshare-uts --hostname deck --die-with-parent --clearenv \
      --setenv HOME /home/you --setenv USER you --setenv SHELL /bin/bash --setenv XDG_RUNTIME_DIR /run/user/1000 \
      --setenv PATH /home/you/bin:/home/you/.local/bin:/usr/share/omarchy/bin:/usr/bin \
      --setenv LANG C.UTF-8 --setenv TZ "HBR$(($(date -u +%-H) - 9))" --setenv OMARCHY_PATH /usr/share/omarchy --setenv CARD "$card" \
      --setenv XCURSOR_SIZE 24 --setenv HYPRCURSOR_SIZE 24 --setenv XDG_CURRENT_DESKTOP Hyprland \
      --setenv DBUS_SESSION_BUS_ADDRESS unix:path=/run/user/1000/bus --setenv DBUS_SYSTEM_BUS_ADDRESS unix:path=/run/user/1000/no-bus \
      --setenv QT_QPA_PLATFORM wayland --setenv QS_NO_CRASH_HANDLER 1 --setenv LIBGL_DEBUG quiet \
      --chdir /home/you /bin/bash /home/kit/run.sh --inside "$scene" &
    children+=("$!")
  done
  for pid in "${children[@]}"; do wait "$pid" || failed=1; done
  exit "${failed:-0}"
fi

scene=$2 logs=/home/out/logs/$2
wait_for() { for _ in {1..200}; do [[ -S $1 ]] && return; sleep .02; done; echo "no $1"; exit 1; }
prlimit --core=1:1 --pid $$
mkdir -p ~/bin ~/.config ~/.config/omarchy/{plugins,themes}
cp -r /usr/share/omarchy/config/. ~/.config/
cp /etc/skel/.bashrc ~/
# Stage only Dawn’s own First Light illustration, even if the checkout has other wallpapers.
dawn=/home/out/parts/starship-dawn
theme=~/.config/omarchy/themes/starship-dawn
mkdir -p "$theme/backgrounds"
cp "$dawn/colors.toml" "$theme/"
cp "$dawn/backgrounds/01-first-light.webp" "$theme/backgrounds/"
for part in hatchway dockside comet; do cp -r "/home/out/parts/$part" ~/.config/omarchy/plugins/starbay.$part; done
# Omarchy's shell logs to the journal. Here it gets a file.
printf '#!/bin/bash\nshift 3\nexec "$@" >> %s/shell.log 2>&1\n' "$logs" > ~/bin/systemd-cat
chmod +x ~/bin/systemd-cat
dbus-daemon --session --address="$DBUS_SESSION_BUS_ADDRESS" --nofork --nopidfile > "$logs/bus.log" 2>&1 &
wait_for "$XDG_RUNTIME_DIR/bus"
# First Light is 16:9. Keep the whole sky and leave the rocket on the right
# clear of the launcher. Phones get their own desktop layout.
case $scene in
  launcher) width=1600 height=900 ;;
  launcher-phone) width=1040 height=900 ;;
  windows-phone) width=680 height=1020 ;;
  systems) width=1440 height=900 ;;
  systems-phone) width=520 height=724 ;;
  *) width=1280 height=800 ;;
esac
printf 'xwayland disable\nswaybg_command -\noutput * mode %dx%d@60Hz\ndefault_border none\n' "$((width * 2))" "$((height * 2))" > ~/sway.conf
WLR_BACKENDS=headless WLR_RENDERER=gles2 WLR_RENDER_DRM_DEVICE=$CARD WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 \
  sway -c ~/sway.conf > "$logs/sway.log" 2>&1 &
wait_for "$XDG_RUNTIME_DIR/wayland-1"
python3 -I /home/out/parts/comet/tests/desktop/relay.py > "$logs/relay.log" 2>&1 &
wait_for "$XDG_RUNTIME_DIR/wayland-relay"
# Omarchy's own Hyprland setup, without what it starts and without motion.
cat > ~/hyprland.lua <<'C'
package.preload["default.hypr.autostart"] = function() return true end
dofile(os.getenv("HOME") .. "/.config/hypr/hyprland.lua")
hl.config({ animations = { enabled = false }, misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true }, xwayland = { enabled = false } })
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 2 })
C
export HYPRLAND_NO_CRASHREPORTER=1 HYPRLAND_NO_RT=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_TARGET=1
WAYLAND_DISPLAY=wayland-relay Hyprland --config ~/hyprland.lua > "$logs/hyprland.log" 2>&1 &
for _ in {1..200}; do
  HYPRLAND_INSTANCE_SIGNATURE=$(ls "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1)
  [[ -n $HYPRLAND_INSTANCE_SIGNATURE && -S $XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock ]] && break
  sleep .02
done
export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY=wayland-2
wait_for "$XDG_RUNTIME_DIR/wayland-2"
exec python3 -B /home/kit/desktop.py "$scene" "$width" "$height"

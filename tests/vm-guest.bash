# The host supplies this script to the disposable image only.
set -Eeuo pipefail
[[ $PWD == /run/deck-trial && $EUID == 0 && -b /dev/vdb && $(systemd-detect-virt) == kvm &&
   $(readlink /proc/self/ns/mnt) != "$(readlink /proc/1/ns/mnt)" ]] || exit 2
phase=$1
[[ $phase =~ ^(update|setup|offline|cache|kit|verify|undo)$ ]]
# Show the failing line and each line that called it.
trap 'echo "Deck trial failed on guest line $LINENO ${BASH_LINENO[*]::${#BASH_LINENO[@]}-1}"' ERR
trap 'systemctl --no-block poweroff' EXIT
echo
echo "Deck trial $phase on Omarchy $(pacman -Q omarchy | cut -d" " -f2), kernel $(uname -r)"
[[ $(id -u omarchy) == 1000 ]]
if [[ $phase == update || $phase == setup || $phase == cache ]]; then
    # Only DHCP, the QEMU resolver and public HTTPS from the test guest.
    nft -f - <<'RULES'
table inet decktrial {
    chain output {
        type filter hook output priority 0; policy drop;
        oifname "lo" accept
        udp dport 67 accept
        ip daddr 10.0.2.3 meta l4proto { udp, tcp } th dport 53 accept
        ip daddr { 10.0.0.0/8, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16 } drop
        meta nfproto ipv4 tcp dport 443 accept
    }
}
RULES
else
    [[ $(ls /sys/class/net) == lo ]]
fi

# Borrow only the test user's desktop variables, never source a profile.
user=(runuser -u omarchy -- env HOME=/home/omarchy XDG_RUNTIME_DIR=/run/user/1000
    DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus TERM=xterm-256color)
for _ in {1..90}; do
    if "${user[@]}" systemctl --user is-active --quiet graphical-session.target 2>/dev/null; then break; fi
    sleep 1
done
mapfile -t session < <("${user[@]}" systemctl --user show-environment |
    grep -E '^(HYPRLAND_INSTANCE_SIGNATURE|WAYLAND_DISPLAY|DISPLAY|XDG_CURRENT_DESKTOP|OMARCHY_PATH|XDG_DATA_DIRS|XDG_SESSION_TYPE)=')
user+=("${session[@]}")
for _ in {1..60}; do
    if "${user[@]}" timeout 3 omarchy-shell idle status >/dev/null 2>&1; then break; fi
    sleep .5
done
timeout 5 "${user[@]}" omarchy-shell idle status >/dev/null
"${user[@]}" hyprctl -j monitors | jq -e 'length>0' >/dev/null
echo 'Deck trial graphical session ready'
# Mount only inside this service's private namespace. The desktop itself
# never gets these grants and no rule survives the end of the process.
grant() {
    cp -p /etc/sudoers /run/deck-trial/sudoers
    printf 'omarchy ALL=(root) NOPASSWD: %s\n' "$1" >>/run/deck-trial/sudoers
    visudo -cf /run/deck-trial/sudoers
    mount --bind /run/deck-trial/sudoers /etc/sudoers
}
owner() { "${user[@]}" "$@"; }
home=/home/omarchy
deck=$home/starbay-deck
kit=$home/flight-kit
shortcut='o.bind("SUPER + CTRL + Y", "Next wallpaper", "omarchy theme bg next")'
install_step() {
    local preview id
    preview=$(owner ./install.sh "$@" --dry-run --json)
    id=$(jq -er 'select(.ready and all(.actions[]; .status=="present" or .status=="pending"))
        | .plan_id' <<<"$preview")
    owner ./install.sh "$@" --yes --expect-plan "$id" --json |
        jq -e --arg mode "$phase" '.ready and
            (if $mode=="offline" or $mode=="verify" then .applied==false and .changes==[] else .applied end)' >/dev/null
    owner ./check.sh "$@" --json | jq -e '.ready and all(.actions[]; .status=="present")' >/dev/null
}

# Omarchy's shell has found all four plugins and runs none of them.
plugins_off() {
    [[ $(owner ./enable.sh | grep -Ec '^  (Hatchway|Dockside|Comet|Systems) +off$') == 4 ]] &&
        ! owner omarchy-shell hatchway ping >/dev/null 2>&1
}
restart_shell() {
    owner omarchy restart shell
    for _ in {1..60}; do
        if owner omarchy-shell shell ping >/dev/null 2>&1; then return 0; fi
        sleep .5
    done
    return 1
}
plugins_on() {
    for _ in {1..60}; do
        if [[ $(owner ./enable.sh | grep -Ec '^  (Hatchway|Dockside|Comet|Systems) +on$') == 4 &&
              $(owner omarchy-shell comet ping 2>/dev/null) == ok && $(owner omarchy-shell hatchway ping 2>/dev/null) == ok ]] &&
            owner hyprctl -j binds | jq -e 'any(.[]; .description=="Hatchway launcher")' >/dev/null; then return 0; fi
        sleep .5
    done
    return 1
}
commit() { owner git -C "$home/.config/omarchy/plugins/starbay.$1" rev-parse "${2:-HEAD}"; }

# Turn them on as an owner would. Use the reviewed Comet, because setup can have
# brought a later one. This file outlives a reboot and says they were turned on.
hypr_before=/root/deck-trial-hyprland
icons=$home/.local/share/icons
turn_on_plugins() {
    source lib/plugins.sh
    owner git -C "$home/.config/omarchy/plugins/starbay.comet" reset --quiet --hard "${plugin_commit[comet]}"
    restart_shell
    plugins_off
    grep -v '^$' "$home/.config/hypr/hyprland.lua" >"$hypr_before"
    # Comet draws next to this folder, and leaves it alone.
    owner mkdir -p "$icons/.comet"
    echo mine | owner tee "$icons/.comet/mine" >/dev/null
    owner ./enable.sh all --yes
    plugins_on
}

undo_step() {
    local id
    id=$(owner ./uninstall.sh "$@" --dry-run --json |
        jq -er 'select(.ready and any(.actions[]; .status=="pending") and
            all(.actions[]; .status!="preserved")) | .plan_id')
    owner ./uninstall.sh "$@" --yes --expect-plan "$id" --json |
        jq -e '.ready and .applied and all(.actions[]; .status=="present")' >/dev/null
}

if [[ $phase == update ]]; then
    if [[ -d $deck ]]; then
        cd "$deck"
        turn_on_plugins
        echo 'Deck trial turned on all four plugins before the update'
    fi
    before=$(pacman -Q omarchy)
    grant ALL
    (cd "$home"; owner omarchy update -y </dev/null)
    umount /etc/sudoers
    [[ $(pacman -Q omarchy) != "$before" ]]
    echo
    echo 'Deck trial passed update'
    exit
fi

# A full kit has one online preparation boot, then runs with no adapter.
if [[ $phase == cache ]]; then
    owner tar -xzf - -C "$home" <public.tar.gz
    mapfile -t names <requests
    cd "$deck"
    owner omarchy hyprland monitor resolution 1440x900
    install_step
    plugins_off
    if [[ " ${names[*]} " == *" zed "* ]] && ! pacman -T vulkan-driver >/dev/null; then
        pacman -S --needed --noconfirm vulkan-swrast
    fi
    pacman -Sw --needed --noconfirm -- "${names[@]}"
    echo
    echo 'Deck trial passed cache'
    exit
fi

if [[ $phase == kit || $phase == verify || $phase == undo ]]; then
    data=$PWD
    cd "$deck"
    args=(--flight-kit "$kit")
    # A kit may supply explicit test assertions. Run them only as the guest
    # desktop user, offline and outside the temporary package grant.
    check_kit() {
        if [[ -f $kit/tests/verify-kit.bash ]]; then
            (cd "$kit" && owner bash tests/verify-kit.bash "$phase" "$deck")
        fi
    }
    case $phase in
        kit)
            owner mkdir "$kit"
            owner tar -xf - -C "$kit" <"$data/kit.tar"
            wanted=$(jq -Rsc 'split("\n")|map(select(length>0))' "$data/requests")
            plan=$(owner ./install.sh "${args[@]}" --dry-run --json)
            packages=$(jq -er --argjson wanted "$wanted" 'select(.ready and .packages.requested==$wanted
                and (.packages.missing - $wanted)==[])| .packages.missing | join(" ")' <<<"$plan")
            if [[ -n $packages ]]; then grant "/usr/bin/pacman -S --noconfirm --needed -- $packages"; fi
            install_step "${args[@]}"
            if [[ -n $packages ]]; then umount /etc/sudoers; fi
            check_kit
            ;;
        verify)
            install_step
            install_step "${args[@]}"
            check_kit
            ;;
        undo)
            check_kit
            undo_step --flight-kit "$kit"
            undo_step
            ;;
    esac
    echo "Deck trial passed $phase"
    exit
fi

if [[ $phase == setup ]]; then
    owner tar -xzf - -C "$home" <public.tar.gz
    cd "$deck"
    owner mkdir "$kit"
    owner cp -R flight-kit/. "$kit/"
    owner omarchy hyprland monitor resolution 1440x900
    pacman -Q >/run/deck-trial/before
    install_step
    pacman -Q | cmp - /run/deck-trial/before
    [[ $(owner omarchy theme current) == 'Starship Dawn' ]]
    plugins_off
    source lib/plugins.sh
    for name in "${!plugin_commit[@]}"; do [[ $(commit "$name") == "${plugin_commit[$name]}" ]]; done
    # Go back one commit and let Omarchy update it. The new version loads after a restart.
    owner git -C "$home/.config/omarchy/plugins/starbay.comet" reset --quiet --hard HEAD~1
    # After updating, Omarchy gives the shell two seconds to reload and fails if a
    # slow guest needs longer. The next lines check the update and restart the shell.
    owner omarchy plugin update starbay.comet --yes || echo 'Deck trial shell was slow to reload Comet'
    [[ $(commit comet) == "$(commit comet FETCH_HEAD)" ]]
    restart_shell
    plugins_off
    owner ./check.sh --json | jq -e '.ready and all(.actions[]; .status=="present")' >/dev/null
    echo 'Deck trial updated Comet through Omarchy'
    echo 'Deck trial Dawn installed without package changes'
    args=(--flight-kit "$kit")
    if ! pacman -T vulkan-driver >/dev/null; then
        rc=0
        plan=$(owner ./install.sh "${args[@]}" --dry-run --json) || rc=$?
        [[ $rc == 3 ]]
        jq -e 'any(.actions[]; .reason=="missing-provider" and .requires=="vulkan-driver")' <<<"$plan" >/dev/null
        pacman -S --needed --noconfirm vulkan-swrast
    fi
    plan=$(owner ./install.sh "${args[@]}" --dry-run --json)
    packages=$(jq -er 'select(.ready and .packages.requested==["ghostty","zed","omazed","mpv"])
       | .packages.missing | select(all(.[]; IN("ghostty","zed","omazed","mpv"))) | join(" ")' <<<"$plan")
    if [[ -n $packages ]]; then grant "/usr/bin/pacman -S --noconfirm --needed -- $packages"; fi
    install_step "${args[@]}"
    if [[ -n $packages ]]; then umount /etc/sudoers; fi
    owner ./tests/workstation.sh
    owner sed -i 's/^font-size = 12$/font-size = 14/' "$kit/ghostty/deck.conf"
    # What someone does next. Follow the guide, tweak a file, obey Omazed's package message.
    owner tee -a "$home/.config/hypr/bindings.lua" <<<"$shortcut" >/dev/null
    owner tee -a "$home/.config/mpv/mpv.conf" <<<'volume=60' >/dev/null
    owner omazed setup >/dev/null
    [[ $(stat -c %a "$home/.config/omarchy/hooks/theme-set.d/omazed") != 700 ]]
    owner ./check.sh "${args[@]}" --json | jq -e '.ready and all(.actions[]; .status=="present")' >/dev/null
    echo 'Deck trial later edits left the kit ready'
    echo 'Deck trial passed setup'
    exit
fi

[[ -z $(ip route show default) ]]
cd "$deck"
args=(--flight-kit "$kit")
[[ $(owner omarchy hyprland monitor resolution) == 1440x900 ]]
owner ./tests/workstation.sh | jq -e 'all(.checks[]; .)' >/dev/null
owner ./check.sh "${args[@]}" --json | jq -e '(.ghostty_font_size|tonumber)==14' >/dev/null
if [[ -e $hypr_before ]]; then
    plugins_on
    echo 'Deck trial all four plugins still run after the update'
else
    plugins_off
fi
echo 'Deck trial desktop and personal font edit survived reboot'

# Check generated palettes after the real hooks finish in both directions.
colors=("$home/.local/state/omarchy/current/theme/ghostty.conf" "$home/.config/zed/themes/omazed.json")
sha256sum "${colors[@]}" > /run/deck-trial/colors
for theme in tokyo-night starship-dawn; do
    owner env OMARCHY_THEME_WAIT=1 OMARCHY_THEME_SYNC_FROM=deck-trial omarchy theme set "$theme"
    [[ $(<"$home/.local/state/omarchy/current/theme.name") == "$theme" ]]
    if [[ $theme == tokyo-night ]]; then
        ! sha256sum -c --quiet /run/deck-trial/colors >/dev/null 2>&1 || exit 1
    fi
done
sha256sum -c --quiet /run/deck-trial/colors
install_step
install_step "${args[@]}"
echo 'Deck trial restored palettes and repeated both plans offline without changes'

# Verify mapped windows on the actual compositor, not just running processes.
window() {
    for _ in {1..120}; do
        if owner hyprctl -j clients | jq -e --arg class "$1" \
            'any(.[]; .mapped and (.class|test($class;"i")))' >/dev/null; then return; fi
        sleep .3
    done
    owner hyprctl -j clients | jq -c '[.[].class]'
    owner journalctl --user -u deck-trial-zed --no-pager -n 8
    return 1
}
owner systemd-run --user --collect --quiet ghostty --gtk-single-instance=false
window 'ghostty'
# zeditor starts the GUI as a child and exits before the window is mapped.
owner systemd-run --user --unit=deck-trial-zed --collect --quiet --property=ExitType=cgroup \
    --setenv=ZED_ALLOW_EMULATED_GPU=1 zeditor "$kit/ghostty/deck.conf"
window 'zed'
# Opening Zed again makes it save a setting beside Deck's. Undo has to cope.
owner systemd-run --user --collect --quiet --property=ExitType=cgroup \
    --setenv=ZED_ALLOW_EMULATED_GPU=1 zeditor
for _ in {1..40}; do
    if grep -q cli_default_open_behavior "$home/.config/zed/settings.json"; then
        echo 'Deck trial Zed added its own setting'
        break
    fi
    sleep .5
done
echo 'Deck trial Ghostty and Zed windows opened'
owner ffmpeg -nostdin -loglevel error -f lavfi -i testsrc2=s=480x270:r=24 \
    -f lavfi -i sine=frequency=440 -t 5 -c:v mpeg4 -c:a aac "$home/clip.mp4"
# shellcheck disable=SC2016 # mpv expands the frame property itself.
owner mpv --keep-open=no --vo=gpu --gpu-api=opengl --gpu-sw=yes --ao=pipewire \
    --term-status-msg='Frame ${estimated-frame-number}' "$home/clip.mp4" >/run/deck-trial/player 2>&1 &
player=$!
window '^mpv$'
wait "$player"
grep -Fq 'AO: [pipewire]' /run/deck-trial/player
grep -Fq 'VO: [gpu]' /run/deck-trial/player
grep -Eq 'Frame [1-9][0-9]+' /run/deck-trial/player
echo 'Deck trial video frames and PipeWire playback verified'

# Take the command, the key and the plugins out again.
if [[ ! -e $hypr_before ]]; then turn_on_plugins; fi
hypr=$(<"$hypr_before")
owner ./uninstall.sh --dry-run --json |
    jq -e '[.actions[] | select(.status=="preserved" and (.effect|contains("turned on"))) | .key]==["hatchway","dockside","comet","systems"]' >/dev/null
# Hatchway takes its line out of a linked file, and keeps the link.
owner mv "$home/.config/hypr/hyprland.lua" "$home/hyprland.lua"
owner ln -s "$home/hyprland.lua" "$home/.config/hypr/hyprland.lua"
owner "$home/.local/bin/hatchway" uninstall --yes
owner "$home/.local/bin/comet" uninstall
owner omarchy plugin remove starbay.dockside --yes
owner omarchy plugin disable starbay.systems
[[ ! -e $home/.config/hypr/hatchway.lua && ! -L $home/.local/bin/hatchway && ! -L $home/.local/bin/comet ]]
[[ -L $home/.config/hypr/hyprland.lua && $(grep -v '^$' "$home/hyprland.lua") == "$hypr" ]]
owner mv "$home/hyprland.lua" "$home/.config/hypr/hyprland.lua"
[[ $(<"$icons/.comet/mine") == mine && -z $(find "$icons" -maxdepth 1 \( -name 'Comet-*' -o -name '.comet-*' \) -print) ]]
owner rm -r "$icons/.comet"
echo 'Deck trial turned on all four plugins and prepared them for undo'

undo_step
owner ./check.sh "${args[@]}" --json | jq -e '.ready and (.ghostty_font_size|tonumber)==14' >/dev/null
undo_step --flight-kit "$kit"
[[ ! -L $home/.config/ghostty/deck.conf && ! -e $home/.config/zed/themes/omazed.json ]]
if [[ -e $home/.config/zed/settings.json ]]; then
    jq -e 'has("theme") or has("buffer_font_family") | not' "$home/.config/zed/settings.json" >/dev/null
fi
grep -qx 'font-size = 14' "$kit/ghostty/deck.conf"
{ cat /usr/share/omarchy/config/hypr/bindings.lua; echo "$shortcut"; } | cmp - "$home/.config/hypr/bindings.lua"
[[ $(<"$home/.config/mpv/mpv.conf") == volume=60 && ! -L $home/.config/mpv/deck.conf ]]
echo 'Deck trial removed both scopes and kept the edited copy and later edits'

# Someone who set up Omazed before Deck. Moving settings.json aside, as the
# preview says, connects the kit. Their palette and hook outlive it.
zed=$home/.config/zed
omazed_kit=$home/omazed-kit
owner cp -R "$kit" "$omazed_kit"
printf '%s\n' zed omazed | owner tee "$omazed_kit/packages.list" >/dev/null
printf '%s\n' --keep-editor --keep-terminal --skip-volume | owner tee "$omazed_kit/options.list" >/dev/null
owner omazed setup >/dev/null
echo '{"theme":"Omazed","tab_size":2}' | owner tee "$zed/settings.json" >/dev/null
sha256sum "$zed/themes/omazed.json" "$home/.config/omarchy/hooks/theme-set.d/omazed" >/run/deck-trial/omazed
plan=$(owner ./install.sh --flight-kit "$omazed_kit" --dry-run --json)
jq -e '.ready and any(.actions[]; .key=="zed" and .status=="preserved")' <<<"$plan" >/dev/null
owner mv "$zed/settings.json" "$zed/settings.mine"
plan=$(owner ./install.sh --flight-kit "$omazed_kit" --dry-run --json)
id=$(jq -er 'select(.ready and any(.actions[]; .key=="palette" and .status=="present")) | .plan_id' <<<"$plan")
owner ./install.sh --flight-kit "$omazed_kit" --yes --expect-plan "$id" --json | jq -e '.ready and .applied' >/dev/null
owner ./check.sh --flight-kit "$omazed_kit" --json | jq -e '.ready and all(.actions[]; .status=="present")' >/dev/null
[[ $zed/global_settings.json -ef $omazed_kit/zed/settings.json ]]
undo_step --flight-kit "$omazed_kit"
[[ ! -e $zed/settings.json && ! -L $zed/global_settings.json ]]
sha256sum -c --quiet /run/deck-trial/omazed
echo 'Deck trial connected and removed the kit beside an existing Omazed setup'
echo 'Deck trial passed offline'

# Invoked by vm.sh on two boots of one disposable, disconnected overlay.
set -Eeuo pipefail
[[ $PWD == /run/deck-trial && $EUID == 0 && -b /dev/vdb && $(systemd-detect-virt) == kvm &&
   $(readlink /proc/self/ns/mnt) != "$(readlink /proc/1/ns/mnt)" && ( $1 == apply || $1 == recover ) ]] || exit 2
trap 'systemctl --no-block poweroff' EXIT
trap 'echo "Deck trial failed on guest line $LINENO"' ERR
[[ $(ls /sys/class/net) == lo ]]
home=~omarchy
[[ $home == /* && -d $home ]]
deck=$home/starbay-deck
kit=$home/flight-kit
player=$home/.config/mpv
sample=$PWD/sample
owner() { runuser -u omarchy -- env HOME="$home" "$@"; }
baseline() {
    local target
    for target in "$player"/{mpv,deck}.conf "$home/.local/state/starbay-flight-kit"/{flight-kit,selection,mpv,mpv_config}; do
        [[ ! -e $target && ! -L $target ]]
    done
    cmp "$sample" "$kit/mpv/deck.conf"
    pacman -Q
}
# Allow only these two settings. Refuse any package transaction, even in the VM.
review() {
    local action=$1 expected=$2 id
    id=$(owner "./$action.sh" --flight-kit "$kit" --dry-run --json |
        jq -er --arg action "$action" --argjson expected "$expected" '
            select(.ready and .operation==$action and
                (if $action=="install" then
                    .packages=={requested:["mpv"],missing:[]} and
                    [.actions[].key]==["packages","mpv","mpv_config"]
                else [.actions[].key]==["mpv_config","mpv"] end) and
                all(.actions[]; .status=="present" or .status=="pending") and
                ([.actions[]|select(.status=="pending")|.key]|sort)==$expected)
            | .plan_id')
    owner "./$action.sh" --flight-kit "$kit" --yes --expect-plan "$id" --json |
        jq -e --argjson expected "$expected" '.ready and .applied==($expected!=[]) and
            ([.changes[].key]|sort)==$expected and all(.actions[]; .status=="present")' >/dev/null
}
verify() {
    owner ./check.sh --flight-kit "$kit" --json |
        jq -e '.ready and [.actions[].key]==["packages","mpv","mpv_config"] and
            all(.actions[]; .status=="present")' >/dev/null
    [[ -L $player/deck.conf && $player/deck.conf -ef $kit/mpv/deck.conf ]]
    cmp "$sample" "$player/deck.conf"
    cmp "$player/mpv.conf" - <<<'include=~~/deck.conf'
}
expected='["mpv","mpv_config"]'
if [[ $1 == apply ]]; then
    owner tar -xzf - -C "$home" <public.tar.gz
    owner mkdir -p "$kit/mpv"
    owner tee "$kit/mpv/deck.conf" <"$sample" >/dev/null
    owner tee "$kit/packages.list" <<<mpv >/dev/null
    owner tee "$kit/options.list" <<<'--skip-volume' >/dev/null
    cd "$deck"
    baseline > /root/baseline
    review install "$expected"
    verify
    review install '[]'
    verify
    echo 'Deck trial linked the settings and repeated setup with no changes'
else
    cd "$deck"
    verify
    review uninstall "$expected"
    baseline > /run/deck-trial/after
    cmp /root/baseline /run/deck-trial/after
    echo 'Deck trial verified settings after reboot and restored the baseline'
fi
echo "Deck trial passed $1"

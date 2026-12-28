#!/usr/bin/env bash
# Never boot the source disk writable or mount a host directory.
set -euo pipefail
if ! [[ $# == 2 && ( $1 == --run || $1 == --update || $1 == --rehearse ) ||
        $# == 4 && $1 == --rehearse && $3 == --mpv ||
        $# == 6 && $1 == --full && $3 == --flight-kit && $5 == --files ||
        ( $# == 8 || $# == 9 && $9 == --record-rehearsal ) &&
            $1 == --recover && $3 == --archive && $5 == --sha256 && $7 == --files ]]; then
    echo "Usage: ./tests/vm.sh --run READ_ONLY_IMAGE | --update READ_ONLY_IMAGE | --rehearse READ_ONLY_IMAGE [--mpv FILE]" >&2
    echo "       ./tests/vm.sh --full READ_ONLY_IMAGE --flight-kit DIRECTORY --files LIST" >&2
    echo "       ./tests/vm.sh --recover READ_ONLY_IMAGE --archive FILE --sha256 DIGEST --files KIT_RELATIVE_LIST [--record-rehearsal]" >&2
    exit 2
fi
guest_script=vm-guest.bash
resources=(-smp 6 -m 8192)
extra=()
image=$(realpath -e -- "$2")
mode=$1
if [[ $1 == --recover ]]; then
    archive=$(realpath -ms -- "$4")
    [[ $8 =~ ^[a-zA-Z0-9._/-]+$ && $8 != /* && ! $8 =~ (^|/)\.\.?(/|$) ]] || exit 2
    mode=--full
fi
if [[ $mode == --full ]]; then resources=(-smp 4 -m 8192); fi
if [[ $1 == --full ]]; then
    kit=$(realpath -ms -- "$4")
    list=$(realpath -ms -- "$6")
fi
if [[ $1 == --rehearse ]]; then
    guest_script=rehearse-guest.bash
    resources=(-smp 2 -m 2048)
    sample=$(realpath -ms -- "${4-$(dirname -- "$0")/../flight-kit/mpv/deck.conf}")
    [[ -f $sample && $(realpath -e -- "$sample") == "$sample" && $(stat -c %h "$sample") == 1 ]] ||
        { echo 'Use one regular mpv file without links.' >&2; exit 2; }
fi
if [[ $1 != --run ]]; then
    export TMPDIR=${XDG_CACHE_HOME:-$HOME/.cache}
    filesystem=$(stat -f -c %T -- "$TMPDIR")
    [[ $TMPDIR == /* && -d $TMPDIR && -O $TMPDIR && ! $filesystem =~ ^(tmpfs|ramfs)$ ]] ||
        { echo 'Use an existing disk-backed user cache.' >&2; exit 2; }
fi
cd -P "$(dirname -- "$0")/.."
digest=9ba6c2b3ce5b565a430d22047caf9e85e3e54c1f74f996cbd6d8056e8a3f68b8
firmware=${OVMF_DIR:-/usr/share/edk2/x64}
qemu_data=${QEMU_DATA_DIR:-/usr/share/qemu}
[[ $EUID != 0 && -r /dev/kvm && -w /dev/kvm && -f $image && ! -w $image &&
    $image != *,* && -r $firmware/OVMF_CODE.4m.fd && -r $firmware/OVMF_VARS.4m.fd ]] ||
    { echo 'Use an unprivileged KVM account, read-only image and OVMF firmware.' >&2; exit 2; }
[[ $(sha256sum <"$image") == "$digest  -" ]] || { echo 'Unexpected base image.' >&2; exit 2; }
umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
if [[ $1 == --recover ]]; then
    # Only the trusted checkout runs on the host. Archive code runs in the guest.
    verifier=$PWD/tools/recovery-archive.py
    "$verifier" --verify "$archive" --sha256 "$6" --extract "$work/restored" --json |
        jq -e 'select(.verified and .status=="extracted") | {deck_revision,kit_revision,files}'
    kit=$work/restored/flight-kit
    list=$kit/$8
    tar -czf "$work/public.tar.gz" -C "$work/restored" starbay-deck
else
    ./tools/export-release.sh >"$work/public.tar.gz"
fi
if [[ $1 == --rehearse ]]; then
    cat <"$sample" >"$work/sample"
    extra=(sample)
elif [[ $mode == --full ]]; then
    ./tests/prepare-kit.sh "$kit" "$list" "$work"
    # Online boots get just the public export and repository package names.
    extra=(requests)
fi
cp "tests/$guest_script" "$work/guest"
cd "$work"
sha256sum public.tar.gz
tar -cf transfer.tar guest public.tar.gz "${extra[@]}"
qemu-img create -q -f qcow2 -F qcow2 -b "$image" overlay.qcow2
cp "$firmware/OVMF_VARS.4m.fd" vars.fd
chmod 600 vars.fd
# Board-supplied credentials exist only for this boot. Start a fixed test
# driver from a read-only data disk, with no shell or port exposed to the host.
credential() { printf 'type=11,value=io.systemd.credential.binary:%s=%s' "$1" "$(base64 -w0)"; }
wants=$(printf '[Unit]\nWants=deck-trial.service\n' | credential systemd.unit-dropin.multi-user.target)
boot() {
    local phase=$1 unit network=(-nic none)
    if [[ $phase == update || $phase == setup || $phase == cache ]]; then network=(-nic "user,model=virtio-net-pci,ipv6=off"); fi
    unit=$(credential systemd.extra-unit.deck-trial.service <<EOF
[Unit]
ConditionPathExists=!/etc/initrd-release
Requires=dev-vdb.device
After=dev-vdb.device systemd-user-sessions.service
[Service]
RuntimeDirectory=deck-trial
WorkingDirectory=/run/deck-trial
PrivateMounts=yes
ExecStart=/usr/bin/bash -ec 'tar -xf /dev/vdb; exec bash guest $phase'
StandardOutput=tty
StandardError=tty
TTYPath=/dev/ttyS1
EOF
)
    echo "Booting $phase"
    timeout --kill-after=15 15m qemu-system-x86_64 -name DeckTrial -L "$qemu_data" \
        -no-user-config -nodefaults -no-reboot -machine q35,accel=kvm -cpu host "${resources[@]}" \
        -display none -device virtio-vga,xres=1440,yres=900 -device virtio-keyboard-pci -device virtio-rng-pci \
        -audiodev none,id=snd -device ich9-intel-hda -device hda-output,audiodev=snd \
        -drive if=pflash,format=raw,unit=0,file="$firmware/OVMF_CODE.4m.fd",readonly=on \
        -drive if=pflash,format=raw,unit=1,file=vars.fd \
        -drive file=overlay.qcow2,if=virtio,format=qcow2 \
        -drive file=transfer.tar,if=virtio,format=raw,readonly=on \
        -smbios "$wants" -smbios "$unit" "${network[@]}" -serial null -serial file:"$phase.log"
    if [[ $mode == --full ]]; then
        tr -d '\r' <"$phase.log" | grep -Ex 'Deck trial (passed [a-z-]+|failed on guest line [0-9 ]+)' || :
    else
        tr -cd '\11\12\40-\176' <"$phase.log" | grep -E '^Deck trial ' || :
    fi
    if ! tr -d '\r' <"$phase.log" | grep -Fx "Deck trial passed $phase" >/dev/null; then
        if [[ $mode == --run || $mode == --update ]]; then tail -c 2200 "$phase.log" | tr -cd '\11\12\15\40-\176' >&2; fi
        exit 1
    fi
}
if [[ $1 == --rehearse ]]; then
    boot apply
    boot recover
    qemu-img check -q overlay.qcow2
    echo 'Offline mpv rehearsal passed.'
    exit
fi
# Deck and its plugins are already in use when Omarchy moves to a new release.
if [[ $mode == --update ]]; then
    boot setup
    boot update
    boot offline
    qemu-img check -q overlay.qcow2
    echo 'Omarchy update rehearsal passed with Deck installed and its plugins on. Review visual quality by hand.'
    exit
fi
boot update
if [[ $mode == --full ]]; then
    boot cache
    # Never reattach a network adapter to this overlay after this point.
    tar -cf transfer.tar guest requests kit.tar
    boot kit
    boot verify
    boot undo
    qemu-img check -q overlay.qcow2
    echo 'Full Flight Kit rehearsal passed. Reboot, unchanged repeat plans and recovery verified.'
    if [[ $# == 9 ]]; then
        /usr/bin/python3 -IBS - "$verifier" "$6" "$list" <<'PY'
from pathlib import Path
import runpy
import sys

try:
    runpy.run_path(sys.argv[1])["rehearsal"](sys.argv[2], Path(sys.argv[3]))
except (OSError, ValueError, RuntimeError):
    sys.exit("Rehearsal passed but the private receipt could not be saved.")
PY
        echo 'Recorded the last successful archive rehearsal locally.'
    fi
    exit
fi
boot setup
boot offline
qemu-img check -q overlay.qcow2
echo 'Public VM rehearsal passed. Review actual shortcuts, note editing and visual quality by hand.'

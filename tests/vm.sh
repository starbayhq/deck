#!/usr/bin/env bash
# Public rehearsal only. Never boot the source disk writable or mount a host directory.
set -euo pipefail
cd -P "$(dirname -- "$0")/.."
if [[ $# != 2 || $1 != --run ]]; then
    echo "Usage: ./tests/vm.sh --run /path/to/read-only-omarchy-4.6.1-build-544.qcow2" >&2
    exit 2
fi
image=$(realpath -e -- "$2")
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
./tools/export-release.sh >"$work/public.tar.gz"
cd "$work"
sha256sum public.tar.gz
tar -xOf public.tar.gz starbay-deck/tests/vm-guest.bash >guest
tar -cf transfer.tar guest public.tar.gz
qemu-img create -q -f qcow2 -F qcow2 -b "$image" overlay.qcow2
cp "$firmware/OVMF_VARS.4m.fd" vars.fd
chmod 600 vars.fd
# Board-supplied credentials exist only for this boot. Start a fixed test
# driver from a read-only data disk, with no shell or port exposed to the host.
credential() { printf 'type=11,value=io.systemd.credential.binary:%s=%s' "$1" "$(base64 -w0)"; }
wants=$(printf '[Unit]\nWants=deck-trial.service\n' | credential systemd.unit-dropin.multi-user.target)
boot() {
    local phase=$1 unit network=(-nic none)
    if [[ $phase != offline ]]; then network=(-nic user,model=virtio-net-pci,ipv6=off); fi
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
        -no-user-config -nodefaults -no-reboot -machine q35,accel=kvm -cpu host -smp 6 -m 8192 \
        -display none -device virtio-vga,xres=1440,yres=900 -device virtio-keyboard-pci -device virtio-rng-pci \
        -audiodev none,id=snd -device ich9-intel-hda -device hda-output,audiodev=snd \
        -drive if=pflash,format=raw,unit=0,file="$firmware/OVMF_CODE.4m.fd",readonly=on \
        -drive if=pflash,format=raw,unit=1,file=vars.fd \
        -drive file=overlay.qcow2,if=virtio,format=qcow2 \
        -drive file=transfer.tar,if=virtio,format=raw,readonly=on \
        -smbios "$wants" -smbios "$unit" "${network[@]}" -serial null -serial file:"$phase.log"
    tr -cd '\11\12\40-\176' <"$phase.log" | grep -E '^Deck trial ' || :
    if ! tr -d '\r' <"$phase.log" | grep -Fx "Deck trial passed $phase" >/dev/null; then
        tail -c 2200 "$phase.log" | tr -cd '\11\12\15\40-\176' >&2
        exit 1
    fi
}
boot update
boot setup
boot offline
qemu-img check -q overlay.qcow2
echo 'Public VM rehearsal passed. Review actual shortcuts, note editing and visual quality by hand.'

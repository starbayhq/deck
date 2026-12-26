# Pinned public snapshots. Preview and installation check the same digest.
declare -Ar archive_source=(
    [afterglow]=starbayhq/starship-afterglow/tar.gz/1b98524b5cd52968497e3b57ee18a432cbc9075a
    [systems]=starbayhq/systems/tar.gz/1ef9d794049ea457cfdb3bce5b088d612eb74f9f
    [dawn]=starbayhq/starship-dawn/tar.gz/f640aa744b57667e842487a472ab64191bc01fba
)
declare -Ar archive_digest=(
    [afterglow]=1ae8a913a5d12ffa61856b6c25c647d0c8994ba5c2f818d86a8bde990ba5f5d6
    [systems]=701ef7830c2f9901826a804d90bb5c64d2fd847fcc375aecfbcf374746136fce
    [dawn]=f191749f0f55f634362b9c5b5e7b27058b50a089bcb9922d66d47ee481dc2456
)

verify_archive() {
    [[ -f $2 && $(sha256sum <"$2" | cut -d' ' -f1) == "${archive_digest[$1]}" ]]
}

# Always verify a private copy before unpacking or running a helper.
prepare_archive() {
    local key=$1 stage=$2 file=$2/archive.tar.gz
    if [[ -n ${3:-} ]]; then
        cp -- "$3" "$file"
    else
        curl -q -fsS "https://codeload.github.com/${archive_source[$key]}" -o "$file" ||
            stop 3 "Could not download $key. Check your connection, then preview again."
    fi
    verify_archive "$key" "$file" || { echo "The $key archive does not match the reviewed revision." >&2; return 1; }
    mkdir "$stage/new"
    tar -xzf "$file" --strip-components=1 -C "$stage/new"
    rm -- "$file"
    if [[ $key == dawn ]]; then "$stage/new/setup-wallpapers" >/dev/null; fi
}

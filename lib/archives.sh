# Pinned public snapshots. Preview and installation check the same digest.
declare -Ar archive_source=(
    [dawn]=starbayhq/starship-dawn/tar.gz/6c16ab5250facb00525a4ffcf9101b3d40d5d3da
    [jotdown]=arpitjalan/omarchy-jotdown/tar.gz/1468c7968f32901369f01d8b3e7233a2fbcb1be1
)
declare -Ar archive_digest=(
    [dawn]=a69fcd2e33298930d4da1849006a1bd3aec8af8bc33cab4c45640b086731c67f
    [jotdown]=fd8c82e9db3648b87cf4b0bb4e90dc45699c521cdf45de5ccb7e426f7ca91f71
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

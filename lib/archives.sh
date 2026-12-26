# Pinned public snapshots. Preview and installation check the same digest.
declare -Ar archive_source=(
    [afterglow]=starbayhq/starship-afterglow/tar.gz/d5a4bc866ae2e4b6c6f2b5f7faa43520e4a65ab8
    [dawn]=starbayhq/starship-dawn/tar.gz/f640aa744b57667e842487a472ab64191bc01fba
    [jotdown]=arpitjalan/omarchy-jotdown/tar.gz/1468c7968f32901369f01d8b3e7233a2fbcb1be1
)
declare -Ar archive_digest=(
    [afterglow]=917a727aaf7e0661f4463df5e719a533995b94547b2ae7994ac05313b42dc34d
    [dawn]=f191749f0f55f634362b9c5b5e7b27058b50a089bcb9922d66d47ee481dc2456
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

plan_desktop() {
    local launcher="$HOME/.local/share/applications/starbay.systems.desktop"
    if [[ ! -d $state/systems-desktop && ( -e $launcher || -L $launcher ) ]]; then
        row systems-desktop preserved "$launcher" "Keep your existing Systems desktop launcher."
    else
        plan_archive systems-desktop "Install the Systems desktop package without creating a launcher or starting it."
    fi
}

# Build once in Deck's private workspace. The upstream widget installer also
# enables the bar, so publish just its validated package through Deck instead.
prepare_systems() {
    local key=$1 target=$2/new source=$work/systems-source package=$work/starbay.systems
    if [[ ! -d $package ]]; then
        mkdir "$source"
        prepare_archive systems "$source" "${archives:+$archives/systems.tar.gz}"
        /usr/bin/python3 -IBS "$source/new/tools/package.py" "$(realpath -m "$package")" >/dev/null
        jq -e '.id == "starbay.systems"' "$package/manifest.json" >/dev/null &&
            omarchy-plugin-validate "$package" >&2 || stop 3 "Invalid Systems widget."
    fi
    if [[ $key == systems ]]; then
        cp -a -- "$package" "$target"
    else
        # Keep a standalone copy. Only an explicit desktop.py run publishes a launcher.
        mkdir -p "$target/tools"
        cp -a -- "$package" "$source/new/desktop" "$target/"
        cp -- "$source/new/tools/desktop.py" "$target/tools/"
    fi
}

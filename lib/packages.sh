# Package selection, transaction preview and installation. Undo leaves packages in place.
read_package_list() {
    local list=$1 package line=0 LC_ALL=C # In other languages a-z can include é.
    local -A seen=()
    stage_list packages.list "$list"
    requested=()
    choices=packages
    while IFS= read -r package || [[ -n $package ]]; do
        ((++line))
        [[ -z $package || $package == '#'* ]] && continue
        [[ $package =~ ^[a-z0-9][a-z0-9+._-]*$ ]] ||
            stop 2 "$list:$line: Invalid package name. Use one repository package name per line."
        [[ ! -v seen[$package] ]] ||
            stop 2 "$list:$line: Duplicate package. The first entry is on line ${seen[$package]}."
        seen[$package]=$line
        requested+=("$package")
        [[ -n $flight_kit ]] || continue
        case $package in
            ghostty|mpv|zed) choices+=",$package" ;;
        esac
    done <"$work/packages.list"
    if [[ -n $flight_kit && -v seen[zed] && ! -v seen[omazed] ]]; then
        stop 2 "$list:${seen[zed]}: Add omazed on a separate line for theme integration or remove zed."
    fi
}

# pacman -Sp lists the transaction but skips conflict checks. Either package
# can declare the conflict. Match it against package names and virtual provides,
# ignoring the old copy of any dependency that pacman will upgrade.
package_conflict() {
    local pairs name other rule version cmp constraint='([<=>]+)(.+)$'
    pairs=$(expac -Q -l ' ' '%n %v|%H|%P' | awk -F'|' '
        NF != 3 || split($1, pkg, " ") != 2 {exit 1}
        FILENAME != "-" {incoming[pkg[1]]=1}
        FILENAME == "-" {inspected=1; if (pkg[1] in incoming) next}
        {
            if ($2 != "") conflicts[pkg[1]]=$2
            split(pkg[1] "=" pkg[2] " " $3, offers, " ")
            for (i in offers) {
                split(offers[i], item, "=")
                owners[item[1]]=owners[item[1]] " " pkg[1] "=" item[2]
            }
        }
        END {
            if (!inspected) exit 1
            for (name in conflicts) {
                split(conflicts[name], rules, " ")
                for (i in rules) {
                    key=rules[i]; sub(/[<=>].*/, "", key)
                    split(owners[key], matches, " ")
                    for (j in matches) {
                        split(matches[j], other, "=")
                        if (name != other[1] && (name in incoming || other[1] in incoming))
                            print name, other[1], rules[i], other[2]
                    }
                }
            }
        }' "$work/packages" -) || stop 2 "Cannot inspect package conflicts. Check expac and the local package database."
    while read -r name other rule version; do
        [[ -n $name ]] || continue
        if [[ $rule =~ $constraint ]]; then
            [[ -n $version ]] || continue
            cmp=$(vercmp "$version" "${BASH_REMATCH[2]}") || stop 2 "Cannot compare package versions."
            case ${BASH_REMATCH[1]}:$cmp in
                '<'*:-1|'>'*:1|*'=':0) ;;
                *) continue ;;
            esac
        fi
        row packages conflict "Install ${missing[*]}" "$name conflicts with $other. Choose which package to keep and preview again."
        return 0
    done <<<"$pairs"
    return 1
}

# Read names from the first column of either a list or a pacman transaction.
# Keep the order of the second list, even when the first is empty.
missing_from() {
    LC_ALL=C awk 'FILENAME == ARGV[1] {have[$1]=1; next} !($1 in have) {print $1}' "$1" "$2"
}

plan_packages() {
    local unresolved
    missing=()
    if [[ -z $flight_kit$package_list ]]; then
        requested=()
        if selected ghostty; then requested+=(ghostty); fi
        if selected zed; then requested+=(zed omazed); fi
        if selected mpv; then requested+=(mpv); fi
    fi
    (( ${#requested[@]} )) || return 0
    pacman -Qq >"$work/installed" || stop 2 "Cannot inspect installed packages."
    printf '%s\n' "${requested[@]}" | missing_from "$work/installed" - >"$work/missing" ||
        stop 2 "Cannot compare installed packages."
    mapfile -t missing <"$work/missing"
    if (( ! ${#missing[@]} )); then
        row packages present "Packages" "Already installed: ${requested[*]}. No network or sudo."
    elif [[ " ${missing[*]} " == *" zed "* ]] && ! pacman -T vulkan-driver >/dev/null; then
        # With no provider, unattended pacman can select a driver for the
        # wrong hardware. Leave that decision to Omarchy and the owner.
        local hint="leave Zed out of the selection."
        if [[ -n $flight_kit ]]; then hint="remove zed and omazed from your copy of packages.list."; fi
        row packages waiting "Zed" "Zed needs a Vulkan driver. In a virtual machine, run omarchy pkg add vulkan-swrast. On hardware, install the driver for your GPU. To skip Zed, $hint" "" "" vulkan-driver
    elif pacman -Sp --needed --print-format '%n %v|%H|%P' -- "${missing[@]}" >"$work/packages" && [[ -s $work/packages ]]; then
        package_conflict && return
        # A group or virtual name won't be present by that name after setup.
        unresolved=$(missing_from "$work/packages" "$work/missing") || stop 2 "Cannot check the package transaction."
        if [[ -n $unresolved ]]; then
            row packages conflict "Install ${missing[*]}" "${unresolved%%$'\n'*} is a package group or virtual name. List the exact packages you want instead."
            return
        fi
        row packages pending "Install ${missing[*]}" \
            "Omarchy packages and dependencies. Uses sudo, package mirrors and system hooks. No app launches. Packages stay installed after undo." \
            "$(<"$work/packages")" "$(cut -d'|' -f1 "$work/packages")"
    else
        row packages failed "Packages" "Check local package metadata for ${missing[*]}."
    fi
}

apply_packages() {
    unset OMARCHY_PKG_DEFER OMARCHY_PKG_QUEUE_FILE
    # Keep the reviewed dependency list even if the transaction
    # is interrupted. Undo reports only names still installed. Leave
    # out upgrades of packages that were here before.
    if [[ -n $state ]]; then
        missing_from "$work/installed" "$work/packages" >>"$state/packages" ||
            stop 2 "Cannot record new packages."
    fi
    if (( yes )); then
        sudo -n pacman -S --noconfirm --needed -- "${missing[@]}" ||
            stop 3 "Package installation needs attention. Run omarchy pkg add ${missing[*]}, then preview again." waiting
    else
        omarchy pkg add "${missing[@]}" ||
            stop 3 "The packages did not install. Fix the problem above, then preview again."
    fi
    pacman -Q "${missing[@]}" >/dev/null || stop 3 "Some packages are still missing. Preview again."
    # Its package message asks for a setup command. Deck has a reviewed equivalent.
    if [[ -v observed[hook] && " ${missing[*]} " == *" omazed "* ]]; then
        echo '    Deck sets up Omazed for you. Skip the "omazed setup" step above.'
    fi
    verify_inputs
}

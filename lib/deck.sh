# Common interface for people and agents. All inspections use a disposable stage.
#
# The functions in lib/ share the variables that deck() declares, through Bash's
# dynamic scope. Each inspection resets and fills these from scratch.
#   observed     fingerprint of each target when it was reviewed
#   wanted       fingerprint each target should have afterwards
#   source_file  staged file or link that will become the target
#   changes      keys with pending work, in the order they are applied
# state is the journal in use. A function that needs another journal declares its
# own local state and calls choose_state.
usage() {
    cat <<'HELP'
./install.sh [--archives DIRECTORY]              Dawn, four inactive plugins, Systems desktop, Sunrise and Afterglow
./install.sh --only dawn                         Starship Dawn without the plugins
./enable.sh all                                  Turn on the installed plugins
./install.sh --flight-kit DIRECTORY [--keep-terminal] [--keep-editor]
             [--skip-volume] [--archives DIRECTORY]
./install.sh --packages FILE                    Repository packages only
./check.sh   [same selection options] [--json]
./uninstall.sh [--flight-kit DIRECTORY]

Preview install or undo with --dry-run [--json]. To apply noninteractively,
repeat the same choices with --yes --expect-plan ID [--json].
Deck and Flight Kit have separate recovery records. Packages stay installed.
Use --only all for the current defaults, or name the parts you want, separated
by commas: dawn,hatchway,dockside,comet,systems,systems-desktop,sunrise,afterglow.
Earlier selections still support ghostty,zed,mpv,volume.
HELP
}

stop() {
    echo "$2" >&2
    if (( json && BASHPID == $$ && ! reported )); then
        jq -Mcn --arg status "${3:-failed}" --arg message "$2" \
            '{ready:false,status:$status,message:$message}' >&3
        reported=1
    fi
    exit "$1"
}

cleanup() {
    local code=$?
    if (( code && json && ! reported )); then
        jq -Mcn --argjson code "$code" \
            '{ready:false,status:"failed",exit_code:$code,message:"See stderr and preview again before retrying."}' >&3
    fi
    rm -rf -- "$work"
    # Undo stopped while it held a file or folder of yours.
    if [[ -n $held && ( -e $scratch/old || -L $scratch/old ) ]] && ! mv -T --update=none-fail -- "$scratch/old" "$held"; then
        echo "Your version of $held is in $scratch/old." >&2
        scratch=''
    fi
    if [[ -n $scratch ]]; then rm -rf -- "$scratch"; fi
    if [[ -n $journal ]]; then rm -rf -- "$journal"; fi
}

selected() { [[ ,$choices, == *,"$1",* ]]; }

# Is this Deck's own setup, without a kit or an app?
stock_selection() { [[ -z $flight_kit$package_list && $choices =~ ^($stock)(,($stock))*$ ]]; }

# Every action contributes its observed inputs to the approval digest.
row() {
    local key=$1 status=$2 path=$3 effect=$4 input=${5:-} diff=${6:-} link=''
    # Report differences without changing ownership or proposing a downgrade.
    local pinned=${plugin_commit[$key]:-${archive_source[${key%-desktop}]:-}} installed=''
    if [[ $operation == check && -n $pinned && ( $status == present || $status == preserved ) ]]; then
        pinned=${pinned##*/}
        if [[ -e $path/.git ]]; then
            installed=$(plugin_git "$path" rev-parse --verify HEAD) || installed=''
        elif [[ $status == present && -f $state/$key/public ]]; then
            installed=$(<"$state/$key/public")
        fi
        if [[ $installed =~ ^[0-9a-f]{40}$ && $installed != "$pinned" ]]; then
            effect+=" Installed ${installed:0:7} differs from Deck’s ${pinned:0:7}."
        else
            installed=''
        fi
    fi
    if [[ -n $flight_kit && -L ${source_file[$key]:-} && ( $status == pending || $status == present ) ]]; then
        link=$(readlink -- "${source_file[$key]}")
    fi
    printf '%s\0%s\0' "$key" "$input" >>"$work/inputs"
    jq -cn --arg key "$key" --arg status "$status" --arg target "$path" --arg installed "$installed" --arg pinned "$pinned" \
        --arg effect "$effect" --arg diff "$diff" --arg link "$link" --arg requires "${7:-}" --arg missing "${missing[*]}" \
        '{key:$key,status:$status,target:$target,effect:$effect} +
         (if $installed!="" then {drift:{$installed,$pinned}} else {} end) +
         (if $requires!="" then {reason:"missing-provider",requires:$requires}
          elif $key=="packages" and $status=="pending" then
            {elevation:{required:true,interactive:(["omarchy","pkg","add"]+($missing|split(" "))),preview_again:true}}
          else {} end) +
         (if $link=="" then {} else {source:$link} end) +
         (if $diff=="" then {} else {diff:$diff} end)' >>"$work/actions"
    case $status in
        pending) changes+=("$key") ;;
        present|preserved) ;;
        *) blocked=1 ;;
    esac
}

inspect() {
    changes=() observed=() wanted=() source_file=() kit_inputs=() blocked=0
    terminal=$cli_terminal editor=$cli_editor volume=$cli_volume
    : >"$work/actions"
    {
        printf '%s\0' "$operation" "$HOME" "$state" "$flight_kit" "$terminal" "$editor" "$volume" "$archives" "$defaults"
        sha256sum ./{check,install,uninstall}.sh lib/*.sh
        if [[ -d $state ]]; then fingerprint "$state"; fi
    } >"$work/inputs"
    if [[ $operation == uninstall ]]; then
        plan_undo
    else
        if [[ -n $package_list ]]; then
            printf '%s\0' "$package_list" >>"$work/inputs"
            read_package_list "$package_list"
        elif [[ -n $flight_kit ]]; then
            read_flight_kit
        fi
        printf '%s\0' "$choices" >>"$work/inputs"
        if selected volume; then sha256sum config/hypr/* >>"$work/inputs"; fi
        plan_selection
        # Switching between a fixed list and Deck's defaults can be the only change.
        if (( ! blocked && ! ${#changes[@]} )) && stock_selection &&
            [[ -f $state/selection && $(<"$state/selection") != "${defaults:-$choices} "* ]]; then
            row selection pending "$state/selection" "Remember --only ${defaults:-$choices} for future reviewed runs."
        fi
    fi
    id=$(cat "$work/inputs" "$work/actions" | sha256sum | cut -d' ' -f1)
}

# Keep existing recovery records in place across the brand rename. A preview
# never moves backups, and two nonempty journals need an owner's review.
choose_state() {
    # Package-only transactions never own files or change either saved selection.
    if [[ $1 == packages ]]; then state=''; return; fi
    local current="$HOME/.local/state/starbay-$1" legacy="$HOME/.local/state/starbase-$1" path
    state=$current
    for path in "$legacy" "$current"; do
        safe_path "$path" && [[ ! -e $path || ( -d $path && -O $path && $(stat -c %a "$path") == 700 ) ]] ||
            stop 2 "Deck needs an owner-only state directory without links at $path."
        [[ -d $path ]] || continue
        # Some records are written in place. A second hard link would share the change.
        [[ -z $(find "$path" ! -type d \( ! -type f -o -links +1 \) -print -quit) ]] ||
            stop 2 "Unexpected link or special file in $path."
        [[ -n $(find "$path" -mindepth 1 -print -quit) ]] || continue
        [[ $state != "$legacy" ]] || stop 2 "Recovery records exist in both $legacy and $current. Review both before continuing."
        state=$path
    done
}

deck() {
    local operation=$1
    shift
    umask 077
    local state scope=deck id expected='' answer
    local dry=0 yes=0 applied=false blocked=0
    json=0 reported=0
    # Even a mistake in an earlier argument should get a JSON answer.
    for answer; do if [[ $answer == --json ]]; then json=1; fi; done
    exec 3>&1
    local choices='' archives='' terminal=1 editor=1 volume=1 flight_kit='' typed_kit='' package_list=''
    local -a changes=() missing=() requested=()
    local -A source_file=() observed=() wanted=() kit_inputs=()
    while (( $# )); do
        case $1 in
            --help|-h) usage; return ;;
            --json) ;;
            --dry-run) dry=1 ;;
            --yes) yes=1 ;;
            --expect-plan) expected=${2:-}; [[ -n $expected ]] || stop 2 "Expected a plan ID."; shift ;;
            --only) choices=${2:-}; [[ -n $choices ]] || stop 2 "Expected a selection."; shift ;;
            --packages)
                [[ -z $package_list && -n ${2:-} ]] || stop 2 "Expected one package list."
                [[ ! -L $2 ]] || stop 2 "Use a regular package list, not a link."
                package_list=$(realpath -e -- "$2") || stop 2 "Cannot resolve the package list."
                shift ;;
            --flight-kit)
                [[ -n ${2:-} ]] || stop 2 "Expected a Flight Kit directory."
                flight_kit=$(realpath -m -- "$2") && typed_kit=$(realpath -ms -- "$2") || stop 2 "Cannot resolve the Flight Kit directory."
                scope=flight-kit
                shift ;;
            --skip-volume) volume=0 ;;
            --keep-terminal) terminal=0 ;;
            --keep-editor) editor=0 ;;
            --archives)
                [[ -d ${2:-} ]] || stop 2 "Expected a readable archive directory."
                archives=$(realpath -e -- "$2")
                shift ;;
            *) stop 2 "Unknown option $1. See --help." ;;
        esac
        shift
    done
    # Resolve command-line paths in the caller's directory before loading Deck.
    CDPATH='' cd -- "${BASH_SOURCE[0]%/*}/.." || stop 2 "Cannot open the Deck checkout."
    source lib/files.sh
    source lib/selection.sh
    source lib/report.sh

    [[ $HOME == /* && $HOME != / && $EUID != 0 ]] || stop 2 "Run Deck as the workstation owner, without sudo."
    [[ ${XDG_CONFIG_HOME:-$HOME/.config} == "$HOME/.config" &&
       ${XDG_STATE_HOME:-$HOME/.local/state} == "$HOME/.local/state" &&
       ${XDG_DATA_HOME:-$HOME/.local/share} == "$HOME/.local/share" ]] ||
        stop 2 "This trial supports Omarchy's standard user directories."
    if [[ -n $package_list ]]; then
        [[ $operation != uninstall && -z $choices$archives$flight_kit && $terminal$editor$volume == 111 ]] ||
            stop 2 "Use --packages by itself with check or install. Package removal is separate."
        scope=packages
    fi
    choose_state "$scope"
    if [[ -n $flight_kit ]]; then
        [[ -z $choices ]] || stop 2 "Edit packages.list in your Flight Kit instead of using --only."
        if [[ $operation == install && ! -f $state/flight-kit && $flight_kit -ef flight-kit ]]; then
            stop 2 "This is Deck's starter. Copy it to a new directory first, then preview your copy. See flight-kit/README.md."
        fi
        # A moved kit can leave a link at its old path. Undo still goes by that path.
        if [[ $operation == uninstall && -f $state/flight-kit && $typed_kit == "$(connected_kit)" ]]; then flight_kit=$typed_kit; fi
        if [[ -f $state/flight-kit ]] && ! printf '%s\0' "$flight_kit" | cmp -s - "$state/flight-kit"; then
            stop 2 "Another Flight Kit owns these settings: $(connected_kit). Use that path to preview removal first, even if the folder has moved." other-kit
        fi
    elif (( ! volume )); then
        stop 2 "--skip-volume requires --flight-kit."
    fi
    if [[ -n $package_list ]]; then
        choices=packages
    elif [[ $operation == uninstall ]]; then
        [[ -z $choices$archives && $terminal$editor$volume == 111 ]] || stop 2 "Undo applies to all recorded changes. Preview it with --dry-run."
        choices=recorded
    elif [[ -z $choices && -f $state/selection ]]; then
        read -r choices old_terminal old_editor old_volume < "$state/selection"
        [[ $old_terminal == 0 ]] && terminal=0
        [[ $old_editor == 0 ]] && editor=0
        if [[ -n $flight_kit ]]; then
            [[ $old_volume == 0 ]] && volume=0
        fi
    fi
    local stock defaults=''
    printf -v stock '%s|' dawn "${plugins[@]}" systems-desktop sunrise afterglow
    stock=${stock%|}
    if [[ -z $flight_kit && ( -z $choices || $choices == all ) ]]; then
        choices=${stock//|/,}
        defaults=all
    fi
    if stock_selection && [[ $terminal$editor != 11 ]]; then
        stop 2 "App and shortcut options need --flight-kit DIRECTORY. See --help."
    fi
    [[ $operation == uninstall || -n $flight_kit$package_list || $choices =~ ^($stock|ghostty|zed|mpv|volume)(,($stock|ghostty|zed|mpv|volume))*$ ]] ||
        stop 2 "Unknown selection. Preview a supported selection with --only. See --help."
    if (( dry )) || [[ $operation == check ]]; then
        [[ $yes == 0 && -z $expected ]] || stop 2 "Inspection cannot accept apply flags."
    elif (( yes )); then
        [[ $expected =~ ^[a-f0-9]{64}$ ]] || stop 2 "Preview first. --yes requires --expect-plan ID."
    elif [[ -n $expected || ! -t 0 || ! -t 1 || $json == 1 ]]; then
        stop 2 "Preview with --dry-run. Applying without a terminal requires --yes --expect-plan ID."
    fi

    local cli_terminal=$terminal cli_editor=$editor cli_volume=$volume
    work=$(mktemp -d)
    scratch='' journal='' held=''
    trap cleanup EXIT
    : >"$work/previous"
    # --yes already has a reviewed plan. Rebuild it only under the lock.
    if (( ! yes )); then
        inspect
        show
        if (( blocked )); then exit 3; fi
        (( ${#changes[@]} )) || exit 0
        if [[ $operation == check ]]; then exit 1; fi
        if (( dry )); then exit 0; fi
        read -r -p 'Apply these changes? [y/N] ' answer || answer=''
        if [[ ${answer,,} != y && ${answer,,} != yes ]]; then
            echo "Nothing changed."
            exit 0
        fi
        expected=$id
    fi

    # Lock the home directory itself. Even a stale plan creates no state.
    exec 9<"$HOME"
    flock -n 9 || stop 4 "Another Deck operation is in progress. Retry after it finishes."
    choose_state "$scope"
    inspect
    if (( yes && blocked )); then show; exit 3; fi
    [[ $expected == "$id" ]] || stop 4 "The plan changed. Preview this selection again." stale
    (( ! blocked )) || stop 3 "Resolve conflicts before applying."
    if (( ${#changes[@]} )); then
        jq -c 'select(.status=="pending")' "$work/actions" >"$work/previous"
        if [[ -n $state ]]; then mkdir -p -- "$state"; fi
        apply_changes 9<&- >&2
        applied=true
        inspect
    fi
    show
    if (( blocked || ${#changes[@]} )); then stop 3 "Verification incomplete. Review a fresh preview."; fi
    exit 0
}

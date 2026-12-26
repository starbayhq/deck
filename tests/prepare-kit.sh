#!/usr/bin/env bash
# Snapshot only the reviewed files. No traversal of the kit, no Git or startup scripts.
set -euo pipefail
umask 077
export LC_ALL=C
[[ $# == 3 ]] || exit 2
kit=$1 list=$2 work=$3
single() { [[ -f $1 && $(realpath -e -- "$1") == "$1" && $(stat -c %h -- "$1") == 1 ]]; }
if [[ ! -d $kit || ! -d $work || ! -O $work || $(stat -c %a -- "$work") != 700 ]] || ! single "$list"; then
    echo 'Check the kit, file list and private staging directory.' >&2
    exit 2
fi
if IFS= read -r -d '' _ <"$list"; then echo 'Use a plain text file list.' >&2; exit 2; fi
mkdir "$work/kit-files"
while IFS= read -r file || [[ -n $file ]]; do
    [[ -n $file && $file != '#'* ]] || continue
    if [[ ! $file =~ ^[a-zA-Z0-9._/-]+$ || $file == /* || $file =~ (^|/)(\.|\.\.|\.git)(/|$) ||
          -e $work/kit-files/$file ]] || ! single "$kit/$file"; then
        echo 'Use unique regular kit files without links or Git metadata.' >&2
        exit 2
    fi
    mode=644
    if [[ -x $kit/$file ]]; then mode=755; fi
    install -Dm "$mode" -- "$kit/$file" "$work/kit-files/$file"
done <"$list"

# Reuse the installer's parser. Do not pass comments or any other settings to the online boots.
cd -P "$(dirname "$0")/.."
source lib/selection.sh
stop() { echo 'Check the repository package list.' >&2; exit 2; }
declare -A kit_inputs=()
requested=()
flight_kit=$work/kit-files
read_package_list "$flight_kit/packages.list"
(( ${#requested[@]} )) || stop
printf '%s\n' "${requested[@]}" >"$work/requests"
tar -C "$work/kit-files" -cf "$work/kit.tar" .

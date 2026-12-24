#!/usr/bin/env bash
# Inspect a configured reference session in a guest. Never apply it.
set -euo pipefail

binds=$(hyprctl -j binds)
plugins=$(omarchy plugin list --json)
terminal=$(xdg-terminal-exec --print-id)
editor=$(omarchy default editor)
errors=$(hyprctl configerrors)

# Check effective symbolic bindings, including ones hidden by the shortcut menu.
# This is a smoke test, not authorization to add or replace a shortcut.
# A busy session has more bindings than one argument can hold, so read them from stdin.
jq -Me --argjson plugins "$plugins" \
    --arg terminal "$terminal" --arg editor "$editor" --arg errors "$errors" '
    . as $binds |
    def keys($mask; $key):
        [$binds[] | select(.modmask == $mask and .submap == "" and .key != ""
            and (.key | split("+") | last | gsub("\\s"; "") | ascii_upcase) == $key)];
    def named($mask; $key; $name):
        keys($mask; $key) | length == 1 and .[0].description == $name;
    def volume($key; $name):
        named(68; $key; $name) and
        (keys(68; $key)[0] | .repeat and (.submap_universal | tostring)=="true");
    if ($plugins | type) != "array" or ($plugins | length) == 0 or ($binds | type) != "array"
        then error("Cannot inspect plugins or keys") else . end |
    any($plugins[]; .id == "arpitjalan.jotdown" and .enabled) as $notes |
    {
        terminal: $terminal,
        editor: $editor,
        jotdown_enabled: $notes,
        checks: {
            config: ($errors | test("^\\s*$")),
            ghostty: ($terminal == "com.mitchellh.ghostty.desktop"),
            zed: ($editor == "zeditor"),
            terminal_key: named(64; "RETURN"; "Terminal"),
            editor_key: named(65; "N"; "Editor"),
            help: named(64; "K"; "Keybindings"),
            menu: named(64; "SPACE"; "Omarchy menu"),
            system_menu: named(64; "ESCAPE"; "System menu"),
            power: named(68; "P"; "Power"),
            display: named(68; "D"; "Display"),
            next_monitor: named(12; "TAB"; "Focus on next monitor"),
            previous_monitor: named(13; "TAB"; "Focus on previous monitor"),
            volume_up: volume("UP"; "Volume up"),
            volume_down: volume("DOWN"; "Volume down"),
            jotdown: (keys(68; "J") |
                if $notes then length == 1 and .[0].description == "JotDown"
                else all(.[]; .description != "JotDown") end)
        }
    } | ., (if all(.checks[]; .) then empty else "Workstation checks failed.\n" | halt_error(1) end)
' <<<"$binds"

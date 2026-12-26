# Starship Dawn by Arpit Jalan (MIT). Each cell draws two pixels.
# Build one printf format string at setup so Bash only has to print it.
sunrise() {
    # Only the installer needs a fixed sky to recognize the original greeting.
    local -A color=(
        [.]="${1:-}" [i]='255;241;216' [y]='255;218;152' [a]='255;171;115'
        [r]='251;148;142' [s]='72;99;86' [c]='128;193;178'
    )
    local top bottom x pair last upper lower glyph
    while read -r top bottom; do
        printf '  '
        last=
        for (( x=0; x<14; x++ )); do
            pair=${top:x:1}${bottom:x:1}
            if [[ $pair != "$last" ]]; then
                upper=${color[${pair:0:1}]}
                lower=${color[${pair:1:1}]}
                # SGR 49 leaves the sky in the terminal's default background.
                if [[ $upper && $lower ]]; then
                    printf '\\e[38;2;%s;48;2;%sm' "$upper" "$lower"
                    glyph=▀
                elif [[ $upper || $lower ]]; then
                    printf '\\e[38;2;%s;49m' "${upper:-$lower}"
                    if [[ $upper ]]; then glyph=▀; else glyph=▄; fi
                else
                    printf '\\e[49m'
                    glyph=' '
                fi
                last=$pair
            fi
            printf '%s' "$glyph"
        done
        printf '\\e[0m\n'
    done <<'SKY'
.....iiii..... ...iiiiiiii...
..yyyyyyyyyy.. ..yyyyyyyyyy..
.aaaaaaaaaaaa. .aaaaaaaaaaaa.
.rrrrrrrrrrrr. ssrrrrrrrrrrss
ssssrrrrrrssss cccccccccccccc
.............. ....aaaaaa....
.............. ......aa......
SKY
}

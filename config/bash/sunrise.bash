# Starship Dawn by Arpit Jalan (MIT). Each ▀ draws two pixels.
# Build one printf format string at setup so Bash only has to print it.
sunrise() {
    local -A color=(
        [.]='30;40;43' [i]='255;241;216' [y]='255;218;152' [a]='255;171;115'
        [r]='251;148;142' [s]='72;99;86' [c]='128;193;178'
    )
    local top bottom x pair last
    while read -r top bottom; do
        printf '  '
        last=
        for (( x=0; x<14; x++ )); do
            pair=${top:x:1}${bottom:x:1}
            if [[ $pair != "$last" ]]; then
                printf '\\e[38;2;%s;48;2;%sm' "${color[${pair:0:1}]}" "${color[${pair:1:1}]}"
                last=$pair
            fi
            printf '▀'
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

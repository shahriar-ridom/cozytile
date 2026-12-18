#!/bin/sh
# screenshot.sh region|window|screen: grim + slurp capture, then satty to annotate.
# In satty: Enter copies and saves to ~/Pictures/Screenshots, Ctrl+C copies, Ctrl+S saves, Escape discards.
# Satty's config is rendered from the theme (dotfiles/templates/satty.toml.tpl); satty sends the notifications.
need() { command -v "$1" >/dev/null 2>&1 || { notify-send -a Screenshot "Screenshot needs $1" "Install it to take screenshots."; exit 1; }; }
need grim; need satty; need wl-copy
dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$dir"
file="$dir/Screenshot_$(date +%Y-%m-%d_%H-%M-%S).png"
conf="${XDG_CONFIG_HOME:-$HOME/.config}/cozytile/generated/satty/config.toml"
sleep 0.3   # let the dock's panel fade out of the picture
case "$1" in
    region) need slurp; geo=$(slurp) || exit 0 ;;
    window)
        need slurp; need jq
        geo=$(hyprctl clients -j | jq -r --argjson ws "$(hyprctl monitors -j | jq '[.[].activeWorkspace.id]')" \
            '.[] | select(.mapped and (.hidden | not) and (.workspace.id as $w | $ws | index($w))) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' \
            | slurp -r) || exit 0 ;;
    # the focused monitor only (a single picture of every screen is rarely wanted)
    *) need jq; out=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name') ;;
esac
# --config replaces satty's own config lookup, so only pass it once the theme has rendered it
set --
[ -f "$conf" ] && set -- --config "$conf"
if [ -n "${geo:-}" ]; then grim -g "$geo" -; elif [ -n "${out:-}" ]; then grim -o "$out" -; else grim -; fi \
    | satty "$@" --filename - --output-filename "$file"

#!/bin/sh
# Remove only files installed by install.sh. Saves use a separate directory.
set -eu
id=io.redline.MidnightRush
data=${XDG_DATA_HOME:-"$HOME/.local/share"}
app=$data/$id
link=$HOME/.local/bin/redline
case $data in
    /*) ;;
    *) echo 'XDG_DATA_HOME must be an absolute path.' >&2; exit 1 ;;
esac
if [ -L "$app" ] || [ ! -f "$app/.installed" ]; then
    echo 'No per-user installation found.'
    exit 0
fi
if [ "$(readlink "$link" || true)" = "$app/redline" ]; then
    rm -f -- "$link"
fi
rm -f -- "$data/applications/$id.desktop" "$data/icons/hicolor/scalable/apps/$id.svg"
rm -f -- "$app/redline" "$app/copyright" "$app/README.txt" "$app/uninstall.sh" "$app/.installed"
rmdir --ignore-fail-on-non-empty -- "$app"
printf 'Removed REDLINE: Midnight Rush. Saves retained in %s/redline-midnight-rush/\n' "$data"

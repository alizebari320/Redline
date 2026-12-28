#!/bin/sh
# Install the files from the extracted portable archive for this user only.
set -eu
umask 022
cd -P -- "$(dirname -- "$0")"
id=io.redline.MidnightRush
data=${XDG_DATA_HOME:-"$HOME/.local/share"}
case $data in
    /*) ;;
    *) echo 'XDG_DATA_HOME must be an absolute path.' >&2; exit 1 ;;
esac
app=$data/$id
desktop=$data/applications/$id.desktop
icon=$data/icons/hicolor/scalable/apps/$id.svg
link=$HOME/.local/bin/redline
for file in redline uninstall.sh copyright README.txt "$id.desktop" "$id.svg"; do
    test -f "$file" || { echo "Missing $file. Extract the full archive first." >&2; exit 1; }
done
if [ -L "$app" ] || [ ! -f "$app/.installed" ]; then
    for path in "$app" "$desktop" "$icon"; do
        if [ -e "$path" ] || [ -L "$path" ]; then
            echo "Existing file or directory: $path. Installation cancelled." >&2
            exit 1
        fi
    done
fi
mkdir -p "$app" "$(dirname "$desktop")" "$(dirname "$icon")" "$(dirname "$link")"
touch "$app/.installed"
# Replace the executable by rename, so an update can coexist with a running game.
tmp=$(mktemp -d "$app/.install.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
install -m 755 redline uninstall.sh "$tmp/"
install -m 644 copyright README.txt "$tmp/"
mv -f "$tmp/"* "$app/"
install -m 644 "$id.svg" "$icon"
# Desktop Entry strings and the Exec field have separate escaping rules.
quoted=$(printf '%s\n' "$app/redline" | sed 's/\\/\\\\\\\\/g; s/["`$]/\\\\&/g; s/%/%%/g')
while IFS= read -r line; do
    case $line in
        Exec=*) printf 'Exec="%s"\n' "$quoted" ;;
        *) printf '%s\n' "$line" ;;
    esac
done < "$id.desktop" > "$tmp/launcher"
install -m 644 "$tmp/launcher" "$desktop"
if [ ! -e "$link" ] && [ ! -L "$link" ]; then
    ln -s "$app/redline" "$link"
fi
printf 'Installed REDLINE: Midnight Rush. Open it from the Games menu or run:\n  "%s/redline"\nUninstall:\n  "%s/uninstall.sh"\n' "$app" "$app"

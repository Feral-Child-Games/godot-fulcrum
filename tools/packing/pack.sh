#!/bin/bash
# Exports one game and plays the export before handing it over.
#   tools/packing/pack.sh <game> <linux|windows|mac> <work folder> <out folder> [options of the game's own tools/pack.sh]
# It works on a clean copy of the last commit, without the other games. The Linux export is always made and played, from a
# folder outside that copy, and the file is copied to <out folder> only if every run passed. A Windows export must hold the
# same files as the Linux one.
# It plays the game's play.json. A game can have a tools/pack.sh of its own, which is read here and may set
#   KEEPS      more folders to include
#   FILE       name of the exported file
#   BUNDLE     bundle identifier for macOS
#   prepare()  adds files to the copy before the export
#   check()    runs: play <name> <script> [game options]
# Set GODOT to use another Godot than the one on the PATH.
cd "$(dirname "$0")/../.." || exit 1
usage() { sed -n '3p' "$0" | cut -c3-; exit 2; }
GAME=$1; FOR=$2; [ -f "games/$GAME/game.json" ] && [ -n "$4" ] || usage
case $FOR in linux|windows|mac) ;; *) usage;; esac
REV=$(git rev-parse --short HEAD); mkdir -p "$3" "$4"; W=$(realpath "$3")/pack-$GAME-$FOR-$REV; OUT=$(realpath "$4"); shift 4
GODOT=${GODOT:-godot}
KEEPS=(); FILE=$GAME; BUNDLE=org.fulcrum.${GAME//_/-}
prepare() { :; }
check() { play fight "$W/games/$GAME/play.json"; }
[ -f "games/$GAME/tools/pack.sh" ] && . "games/$GAME/tools/pack.sh"
rm -rf "$W"; mkdir -p "$W"/build/{macos,linux,windows}
git archive HEAD -- . ':!games' ':!campaigns' ':!docs' | tar -x -C "$W"
git archive HEAD -- "games/$GAME" "${KEEPS[@]}" | tar -x -C "$W"
cd "$W" || exit 1
NAME=$(sed -n 's/^[[:space:]]*"name": "\(.*\)",\?$/\1/p' "games/$GAME/game.json" | head -1)
sed -i "s#^config/name=.*#config/name=\"$NAME\"#; s#^game=.*#game=\"res://games/$GAME\"#" project.godot
sed -i "s#^application/bundle_identifier=.*#application/bundle_identifier=\"$BUNDLE\"#" export_presets.cfg
timeout 600 godot --headless --path . --import --quit-after 4000 > import.log 2>&1
prepare
timeout 900 "$GODOT" --headless --path . --export-release Linux "build/linux/$FILE.x86_64" > linux.log 2>&1 &
[ "$FOR" = windows ] && { timeout 900 "$GODOT" --headless --path . --export-release Windows "build/windows/$FILE.exe" > windows.log 2>&1 & }
[ "$FOR" = mac ] && { timeout 900 "$GODOT" --headless --path . --export-release macOS "build/macos/$NAME.app" > mac.log 2>&1 & }
wait
PACKED=build/linux/$FILE.x86_64; TO=$OUT/$FILE-linux-$REV.x86_64
[ "$FOR" = windows ] && { PACKED=build/windows/$FILE.exe; TO=$OUT/$FILE-windows-$REV.exe
	stored() { grep -o 'Storing File: .*' "$1" | cut -d' ' -f3 | sort; }
	cmp <(stored linux.log) <(stored windows.log) || { echo "windows holds other files than linux, see $W"; exit 1; }; }
# Not Godot's own .zip: it writes the old form, which holds nothing over 4 GB, and a game may be more.
[ "$FOR" = mac ] && { PACKED=build/macos/$FILE.zip; TO=$OUT/$FILE-mac-$REV.zip; (cd build/macos && zip -qry "$FILE.zip" "$NAME.app"); }
[ -s "$PACKED" ] && [ -s "build/linux/$FILE.x86_64" ] || { echo "packing failed, see $W"; exit 1; }

play() {	# <name> <script> [game options]
	N=$1; S=$2; shift 2; mkdir -p "$W/run/$N"
	(cd "$W/run/$N" && timeout 600 "$W/build/linux/$FILE.x86_64" --headless --fixed-fps 60 --quit-after 400000 -- \
		--script "$S" --out "$W/run/$N" "$@" > log 2>&1)
	echo "packed $N: $(grep -oaE '^(PASS|FAIL) +steps.*' "$W/run/$N/log" | cut -c1-110), script errors $(grep -ca 'SCRIPT ERROR' "$W/run/$N/log")"
}
check
for log in run/*/log; do grep -qa '^PASS  steps' "$log" && ! grep -qa 'SCRIPT ERROR\|^FAIL' "$log" || { echo "NOT PASSED: $W/$log"; exit 1; }; done
cp "$PACKED" "$TO" && cmp "$PACKED" "$TO" && ls -la "$TO"

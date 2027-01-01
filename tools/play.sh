#!/bin/sh
# Plays a script in the real game and exits with 0 only if it passed.
#   tools/play.sh games/<game>/play.json --game res://games/<game>
#   tools/play.sh --show script.json --out /tmp/pictures     drawn off screen, with pictures
#   tools/play.sh script.json --campaign "/path/to/a player's own game"
# Godot exits with 0 even when the main script fails to load, so a run counts as
# passed only when the game itself says so.
cd "$(dirname "$0")/.." || exit 1
SHOW=
if [ "$1" = "--show" ]; then SHOW=1; shift; fi
[ -n "$1" ] || { echo "usage: tools/play.sh [--show] <script.json> [game options]"; exit 2; }
SCRIPT=$1; shift
# A fresh clone knows no class names until it has been imported once.
[ -f .godot/global_script_class_cache.cfg ] || godot --headless --path . --import --quit-after 4000 >/dev/null 2>&1
LOG=$(mktemp /tmp/fulcrum-play.XXXXXX)
if [ -n "$SHOW" ]; then
	xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver vulkan --resolution 1600x900 \
		--fixed-fps 60 --quit-after 400000 -- --script "$SCRIPT" "$@" 2>&1 | tee "$LOG"
else
	godot --headless --path . --fixed-fps 60 --quit-after 400000 -- --script "$SCRIPT" "$@" 2>&1 | tee "$LOG"
fi
if grep -q '^PASS  steps' "$LOG" && ! grep -Eq '^(FAIL|SCRIPT ERROR)' "$LOG"; then rm "$LOG"; exit 0; fi
echo "NOT PASSED. The full log is in $LOG"
exit 1

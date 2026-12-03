#!/usr/bin/env bash
# Plays a headless match of bots only, faster than real time, and writes a
# JSON report to build/bot-reports/.
#
#   tools/bot-match.sh                          8 bots a team, seed 1, 5 minutes, Ochre Fold
#   tools/bot-match.sh --bots 4 --seed 7 --minutes 2
#   tools/bot-match.sh --map test               on the test map
#   tools/bot-match.sh --summary [DIR]          every map in CTF and Haul
#   tools/bot-match.sh --classic-flag           with no cargo weight
#
# --summary plays 8v8 matches on every map but the test one, in CTF and in
# Haul, over seeds 1 to 8, up to 8 at a time, and writes each report and log
# to DIR (build/bot-reports/summary) and a table of them to DIR/summary.md.
# SEEDS, MINUTES, MODES and JOBS change the seeds ("1 2 3 4 5 6 7 8"), the
# match length (10), the modes ("ctf haul") and how many run at once (8).
set -euo pipefail

cd "$(dirname "$0")/.."
# Our own adb port (see ~/.claude/resources.md), in case Godot runs adb: it
# must never start the shared server on 5037.
export ANDROID_ADB_SERVER_PORT=5052
GODOT="tools/godot/Godot_v4.7.2-stable_linux.x86_64"
"$GODOT" --headless --path . --import > /dev/null 2>&1 || true
if [ "${1:-}" = "--summary" ]; then
	dir=${2:-build/bot-reports/summary}
	mkdir -p "$dir"
	maps=$(sed -n '/^const NAMES/,/^]/p' scripts/world/game_map.gd | grep -o '"[a-z_]*"' | tr -d '"' | grep -vx test)
	for map in $maps; do
		for mode in ${MODES:-ctf haul}; do
			for seed in ${SEEDS:-1 2 3 4 5 6 7 8}; do
				echo "$map $mode $seed"
			done
		done
	done | xargs -P "${JOBS:-8}" -L 1 sh -c '
		godot=$0 minutes=$1 dir=$2 map=$3 mode=$4 seed=$5
		flag=""; [ "$mode" = haul ] && flag=--haul
		"$godot" --headless --fixed-fps 60 --path . res://tools/bot_match/bot_match.tscn -- \
			--map "$map" $flag --bots 8 --seed "$seed" --minutes "$minutes" \
			--out "$dir/$map-$mode-seed$seed.json" > "$dir/$map-$mode-seed$seed.log" 2>&1
		echo "$map $mode seed $seed done, exit $?"' "$GODOT" "${MINUTES:-10}" "$(realpath "$dir")" || true
	python3 tools/bot_match/summary.py "$dir" | tee "$dir/summary.md"
	rm -f core.[0-9]*
	exit 0
fi
# --fixed-fps steps physics 1/60 s each frame with no waiting, so it runs as
# fast as it can.
"$GODOT" --headless --fixed-fps 60 --path . res://tools/bot_match/bot_match.tscn -- "$@" 2>&1 | grep -v "^Godot Engine"
rm -f core.[0-9]*

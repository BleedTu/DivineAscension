#!/usr/bin/env bash
# Whole games between AI players, one Godot process per game on all processor cores, compared with the saved
# results of main (tools/ai_games_baseline.txt). For changes to the AI, the economy or the battle rules, or
# when tools/balance.gd flags a unit. Prints one line per game, the totals, and the games that ended
# differently from main.
#
#   tools/ai_games.sh            20 seeds (about 2 min)
#   tools/ai_games.sh 10         10 seeds
#   tools/ai_games.sh --save     also save the results as the new baseline: run this on main after a merge
#                                that changes results, and commit the file
#   --months=200                 month limit of a game
#
# Set GODOT to the Godot executable (default: the one on the desktop).
set -uo pipefail

GODOT="${GODOT:-/c/Users/Anwender/Desktop/Godot_v4.7.2-stable_win64.exe}"
cd "$(dirname "$0")/.."
seeds=20
months=200
save=0
for argument in "$@"; do
	case "$argument" in
		--save) save=1 ;;
		--months=*) months="${argument#*=}" ;;
		*) seeds="$argument" ;;
	esac
done
baseline=tools/ai_games_baseline.txt
cores=$(nproc 2>/dev/null || echo 4)
work=$(mktemp -d)
started=$(date +%s)

for game_seed in $(seq 1 "$seeds"); do
	while [ "$(jobs -rp | wc -l)" -ge "$cores" ]; do
		wait -n
	done
	"$GODOT" --headless --path . -s res://tools/match_sim.gd -- --seeds=1 --first="$game_seed" --months="$months" \
		>"$work/$game_seed.log" 2>&1 &
done
wait

# One line per game: "seed N: first faction vs second faction: result".
for game_seed in $(seq 1 "$seeds"); do
	line=$(grep -E "seed +$game_seed:" "$work/$game_seed.log" | head -1)
	if [ -z "$line" ]; then
		echo "seed $game_seed: CRASHED: $(grep -m1 'SCRIPT ERROR' "$work/$game_seed.log")"
	else
		echo "$line" | sed -E 's/^ +//; s/  \(battles.*$//; s/^(.*), seed +([0-9]+): /seed \2: \1: /'
	fi
done >"$work/games.txt"
cat "$work/games.txt"

summarize() {
	awk -F': ' '
		{ games++ }
		$3 ~ / by .* in month / { finished++; split($3, words, " "); wins[words[1]]++; month = $3; sub(/.* in month /, "", month); months += month }
		$3 ~ /^CRASHED/ { crashed++ }
		END {
			line = sprintf("%d games, %d finished", games, finished)
			if (finished > 0) line = line sprintf(", average %.1f months", months / finished)
			if (crashed > 0) line = line sprintf(", %d CRASHED", crashed)
			for (faction in wins) line = line sprintf("; %s won %d", faction, wins[faction])
			print line
		}' "$1"
}

echo ""
echo "now:  $(summarize "$work/games.txt") (${seeds} seeds in $(( $(date +%s) - started ))s)"
if [ -f "$baseline" ]; then
	# Git may have given the file Windows line endings.
	head -n "$seeds" "$baseline" | tr -d '\r' >"$work/base.txt"
	echo "main: $(summarize "$work/base.txt")"
	changed=$(diff "$work/base.txt" "$work/games.txt" | grep -c "^>" || true)
	if [ "$changed" -gt 0 ]; then
		echo "$changed games ended differently from main:"
		diff "$work/base.txt" "$work/games.txt" | grep "^[<>]" | sed 's/^</  main:/; s/^>/  now: /'
	else
		echo "every game ended as on main"
	fi
else
	echo "no baseline yet: run tools/ai_games.sh --save on main"
fi
if [ "$save" = 1 ]; then
	cp "$work/games.txt" "$baseline"
	echo "saved as $baseline"
fi
crashed=$(grep -c "CRASHED" "$work/games.txt" || true)
rm -rf "$work"
[ "$crashed" = 0 ]

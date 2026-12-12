#!/usr/bin/env bash
# Every check in one go (the verify skill, .claude/skills/verify/SKILL.md).
#   tools/verify.sh          smoke + scripts + bots (bots take a few minutes)
#   tools/verify.sh --quick  smoke + scripts only
# Prints one summary line. Exit 0 = everything passed.
cd "$(dirname "$0")/.." || exit 2
G="${GODOT:-/opt/godot/godot}"
if [ ! -x "$G" ]; then
	echo "FAIL: no Godot at $G (set GODOT, or start a session on the long-reach environment)"
	exit 2
fi
OUT="$(mktemp -d)"
"$G" --headless --path . --import > "$OUT/import.log" 2>&1

# 1. smoke: start the game for 120 frames, count errors
"$G" --headless --path . --quit-after 120 > "$OUT/smoke.log" 2>&1
SMOKE=$(grep -cE "SCRIPT ERROR|Parse Error" "$OUT/smoke.log")

# 2. scripts: every v2 script must compile
SP=0; SF=0; FAILED=""
for f in $(find v2 tests -name "*.gd" | sort); do
	if timeout 60 "$G" --headless --path . --check-only --script "$f" 2>&1 | grep -qE "SCRIPT ERROR|Parse Error"; then
		SF=$((SF + 1)); FAILED="$FAILED $f"
	else
		SP=$((SP + 1))
	fi
done

# 3. bots: gameplay checks, four at a time
BP=0; BF=0
if [ "$1" != "--quick" ]; then
	BOTS=("bot_kessel_line.gd" "bot_building.gd gen:office:123" "bot_building.gd gen:bar:77" "bot_sabotage.gd site:mast:5 night gate" "bot_sabotage.gd site:transformer:9 shift back"
  "bot_sabotage.gd site:mast:5 night gate light1" "bot_sabotage_town.gd" "bot_army.gd" "bot_army_fight.gd" "bot_kit.gd" "bot_propaganda.gd" "bot_rescue.gd" "bot_windows.gd")
	i=0
	for b in "${BOTS[@]}"; do
		set -- $b
		timeout 900 "$G" --headless --fixed-fps 60 --path . --script "tests/$1" -- "${@:2}" > "$OUT/bot_$i.log" 2>&1 &
		i=$((i + 1))
	done
	wait
	for log in "$OUT"/bot_*.log; do
		line=$(grep -E "^(PASS|FAIL) " "$log" | tail -1)
		if [[ "$line" == PASS* ]]; then
			BP=$((BP + 1))
		else
			BF=$((BF + 1)); FAILED="$FAILED [${line:-no result: $(basename "$log")}]"
		fi
		echo "  ${line:-NO RESULT in $(basename "$log")}"
	done
fi

echo "VERIFY: smoke $SMOKE errors, scripts $SP/$((SP + SF)), bots $BP/$((BP + BF))"
[ -n "$FAILED" ] && echo "FAILED:$FAILED"
echo "logs: $OUT"
if [ "$SMOKE" -eq 0 ] && [ "$SF" -eq 0 ] && [ "$BF" -eq 0 ]; then exit 0; fi
exit 1

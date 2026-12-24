#!/usr/bin/env bash
# Runs Godot test suites one at a time and prints one line per suite, so a full regression run costs a few lines of context.
#
#   tools/test.sh quest guild           # named suites (tests/<name>test.gd, or tests/<name>.gd)
#   tools/test.sh --quick               # the quick regression set
#   tools/test.sh --all                 # the full regression set (QA runs this before approving)
#   tools/test.sh --godot               # print the resolved Godot path and exit: G="$(bash tools/test.sh --godot)"
#
# Logs and screenshots go to godot/build/testlogs/<suite>/ (git-ignored). On a failure, read only the FAIL lines:
#   grep -n "FAIL\|SCRIPT ERROR\|Parse Error" godot/build/testlogs/<suite>.log
# Safety (owner rule after a lost save, 2026-12-10): one Godot at a time, in the foreground, never force-killed.
# Every run has --quit-after so a script error cannot hang forever. Tests use user://test/, never the real save.
# Engine: one default path below, overridden by the GODOT env var (GODOT=/path/to/godot.exe). Frame cap: QUIT_AFTER=N.

set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G="${GODOT:-/c/Users/romeo/OneDrive/Desktop/AI TRY/avatar/godot/Godot_v4.3-stable_win64_console.exe}"
QA="${QUIT_AFTER:-36000}"
OUT="$ROOT/godot/build/testlogs"
QUICK="class hud menu guild quest bag"
ALL="class hud menu guild quest bag map shop church smith equip armour interior tamer whip roll roll2 bugfixes bully contract escort stuck save debug opening cheat arrival statuspage skill apply friend"

case "${1:-}" in
	--godot) echo "$G"; exit 0 ;;
	--quick) set -- $QUICK ;;
	--all) set -- $ALL ;;
	""|-h|--help) sed -n 2,13p "$0"; exit 2 ;;
esac

if tasklist 2>/dev/null | grep -qi "godot"; then
	echo "A Godot is already running: wait for it to finish (never run two, never kill one)."; exit 3
fi
mkdir -p "$OUT"
bad=0
for s in "$@"; do
	f="godot/tests/${s}test.gd"; [ -f "$ROOT/$f" ] || f="godot/tests/${s}.gd"
	if [ ! -f "$ROOT/$f" ]; then echo "?     $s: no such test"; bad=1; continue; fi
	name="$(basename "$f" .gd)"; log="$OUT/$name.log"; dir="$OUT/$name"; mkdir -p "$dir"
	extra=()
	sed -n 2p "$ROOT/$f" | grep -q "^# Headless" && extra+=(--headless)
	[ "$name" = movetest ] && extra+=(--fixed-fps 60)
	[ "$name" = stucktest ] && extra+=(--fixed-fps 60)     # headless: as fast as it can, game time unchanged
	t0=$(date +%s)
	"$G" "${extra[@]}" --path "$ROOT/godot" --quit-after "$QA" -s "res://tests/$name.gd" -- "$dir" > "$log" 2>&1
	code=$?
	secs=$(( $(date +%s) - t0 ))
	errs=$(grep -c "SCRIPT ERROR\|Parse Error" "$log")
	fails=$(grep -c "^ *FAIL" "$log")
	summary=$(tr -d "\r" < "$log" | grep -iE "failed|failures|fails[:=]|ALL PASS|: PASS$" | grep -v "^ *FAIL" | tail -1 | tr -d '\r' | cut -c1-80)
	nonzero=$(printf '%s' "$summary" | grep -Eio '([1-9][0-9]* (failed|failures)|fails[:=] *[1-9])' | head -1)
	if [ $code -ne 0 ] || [ "$errs" -gt 0 ] || [ "$fails" -gt 0 ] || [ -n "$nonzero" ]; then
		st=FAIL; bad=1
	elif [ -z "$summary" ]; then
		st=OK?   # exit 0, no summary line: read the log tail once to confirm
	else
		st=PASS
	fi
	printf '%-5s %-12s %4ss  exit=%s errors=%s fails=%s  %s\n' "$st" "$name" "$secs" "$code" "$errs" "$fails" "$summary"
done
exit $bad

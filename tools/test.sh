#!/usr/bin/env bash
# Runs Godot test suites one at a time and prints one line per suite, so a full regression run costs a few lines of context.
#
#   tools/test.sh quest guild           # named suites (tests/<name>test.gd, or tests/<name>.gd)
#   tools/test.sh --quick               # the quick regression set
#   tools/test.sh --all                 # the full regression set (QA runs this before approving)
#   tools/test.sh --window <script> [args...]   # one screenshot or probe script (tests/<script>.gd) in a window; no args: it gets its log folder
#   tools/test.sh --godot               # print the resolved Godot path and exit: G="$(bash tools/test.sh --godot)"
#
# Logs and screenshots go to godot/build/testlogs/<suite>/ (git-ignored). On a failure, read only the FAIL lines:
#   grep -n "FAIL\|SCRIPT ERROR\|Parse Error" godot/build/testlogs/<suite>.log
# Safety (owner rule after a lost save, 2026-12-10): one Godot at a time, in the foreground, never force-killed.
# Every run has --quit-after so a script error cannot hang forever. Tests use user://test/, never the real save.
# Suites run --headless unless their second line is exactly "# Needs a window". A window starts as one borderless pixel with no_focus
# (temporary godot/override.cfg, removed when the script ends) and tests/offscreen.gd then moves it off screen.
# TEST_BACKGROUND=1 is set for them: scripts/pointer.gd then never captures or moves the mouse (the game and the tests read
# the intended mode from it). Scripts must use Pointer.set_mode/mode, never Input.mouse_mode.
# Engine: one default path below, overridden by the GODOT env var (GODOT=/path/to/godot.exe). Frame cap: QUIT_AFTER=N.

set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G="${GODOT:-/c/Users/romeo/OneDrive/Desktop/AI TRY/avatar/godot/Godot_v4.3-stable_win64_console.exe}"
QA="${QUIT_AFTER:-36000}"
# runs use the plain exe: the _console one is a console program and Windows may give it a console window of its own
RUN="${G%_console.exe}.exe"; [ -f "$RUN" ] || RUN="$G"
OUT="$ROOT/godot/build/testlogs"
QUICK="class hud menu guild quest bag"
ALL="class hud menu guild quest bag map shop church smith equip armour interior tamer whip roll roll2 bugfixes bully contract escort stuck save debug opening cheat arrival statuspage skill apply friend tutend overlap side well classquest classquest2 bow archer aerial world classbalance rangedstart beast camp"

case "${1:-}" in
	--godot) echo "$G"; exit 0 ;;
	--quick) set -- $QUICK ;;
	--all) set -- $ALL ;;
	""|-h|--help) sed -n 2,17p "$0"; exit 2 ;;
esac

if tasklist 2>/dev/null | grep -qi "godot"; then
	echo "A Godot is already running: wait for it to finish (never run two, never kill one)."; exit 3
fi
mkdir -p "$OUT"
bad=0

# windowed runs: an inactive window, off screen
OVR="$ROOT/godot/override.cfg"
MARK="; written by tools/test.sh for one windowed run, safe to delete"
WIN=(--position -4000,-4000 --resolution 1x1)
ours() { [ -f "$OVR" ] && grep -qxF "$MARK" "$OVR"; }
no_focus_off() { unset TEST_BACKGROUND; if ours; then rm -f "$OVR"; fi; }
no_focus_on() {
	if [ -f "$OVR" ] && ! ours; then echo "godot/override.cfg is not from this script: move it away first"; exit 4; fi
	export TEST_BACKGROUND=1                 # scripts/pointer.gd: never capture or move the mouse
	printf '%s\n[display]\nwindow/size/no_focus=true\nwindow/size/borderless=true\n[autoload]\nTestOffscreen="*res://tests/offscreen.gd"\n' "$MARK" > "$OVR"
}
no_focus_off                              # left over from a run that was cut off (no Godot is running here)
trap no_focus_off EXIT

if [ "$1" = "--window" ]; then
	name="${2:-}"; shift; [ $# -gt 0 ] && shift
	name="${name#res://tests/}"; name="${name%.gd}"
	[ "${1:-}" = "--" ] && shift
	if [ $# -gt 0 ]; then
		case "$1" in godot/*) mkdir -p "$ROOT/$1"; set -- "$ROOT/$1" "${@:2}" ;; esac
	fi
	if [ ! -f "$ROOT/godot/tests/$name.gd" ]; then echo "?     $name: no such script"; exit 1; fi
	log="$OUT/$name.log"; [ $# -gt 0 ] || { mkdir -p "$OUT/$name"; set -- "$OUT/$name"; }
	cap=(--max-fps 60); case "$name" in perf*) cap=() ;; esac       # a probe measures frame time: no cap
	no_focus_on
	t0=$(date +%s)
	"$RUN" "${WIN[@]}" "${cap[@]}" --path "$ROOT/godot" --quit-after "$QA" -s "res://tests/$name.gd" -- "$@" > "$log" 2>&1
	code=$?
	echo "ran   $name $(( $(date +%s) - t0 ))s exit=$code errors=$(grep -c "SCRIPT ERROR\|Parse Error" "$log")  log: $log"
	exit $code
fi
for s in "$@"; do
	f="godot/tests/${s}test.gd"; [ -f "$ROOT/$f" ] || f="godot/tests/${s}.gd"
	if [ ! -f "$ROOT/$f" ]; then echo "?     $s: no such test"; bad=1; continue; fi
	name="$(basename "$f" .gd)"; log="$OUT/$name.log"; dir="$OUT/$name"; mkdir -p "$dir"
	if sed -n 2p "$ROOT/$f" | tr -d '\r' | grep -qx "# Needs a window"; then
		no_focus_on
		extra=("${WIN[@]}")
	else
		no_focus_off
		extra=(--headless)
	fi
	case "$name" in
		movetest|stucktest|classbalancetest|rangedstarttest|beasttest|beastfighttest|beastorctest|beastgianttest|camptest|oldfighttest) extra+=(--fixed-fps 60) ;;     # as fast as it can, game time unchanged
		classtest|combattest) ;;                           # pure data
		*) extra+=(--max-fps 60) ;;                        # nothing else paces a headless run: tests count frames and wait on timers
	esac
	q="$QA"
	case "$name" in classbalancetest|rangedstarttest|beasttest|beastfighttest|beastorctest|beastgianttest|camptest|oldfighttest) q="${QUIT_AFTER:-200000}" ;; esac    # many game seconds: more frames
	t0=$(date +%s)
	"$RUN" "${extra[@]}" --path "$ROOT/godot" --quit-after "$q" -s "res://tests/$name.gd" -- "$dir" > "$log" 2>&1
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

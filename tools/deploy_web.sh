#!/usr/bin/env bash
# Exports the web build and puts it in docs/ for GitHub Pages. Run only after Opus QA has approved the milestone (CLAUDE.md).
#
#   tools/deploy_web.sh            # pack named after the current commit (commit the code first)
#
# Engine: GODOT env var, else the same default path as tools/test.sh.
# Steps: export "Web" to godot/build/, copy index.* (page, js, wasm, worklet, png) to docs/, name the pack index-<commit>.pck,
# point "mainPack" and "fileSizes" in docs/index.html at it, keep the previous pack (cached pages still ask for it for up to
# 10 minutes) and delete any older one. The page must be copied too: it carries the WebGL patch from export_presets.cfg.
# Then: git add -A docs && git commit -m "Deploy ... web build (index-<commit>.pck)" && git push newgame test2:main
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G="${GODOT:-/c/Users/romeo/OneDrive/Desktop/AI TRY/avatar/godot/Godot_v4.3-stable_win64_console.exe}"
cd "$ROOT"
# The pack is named after HEAD, so everything outside docs/ must be committed first.
if [ -n "$(git status --porcelain | grep -v ' docs/')" ]; then echo "Uncommitted changes outside docs/: commit first (the pack is named after HEAD)."; exit 1; fi
if tasklist 2>/dev/null | grep -qi "godot"; then echo "A Godot is already running: wait for it."; exit 3; fi
sha="$(git rev-parse --short HEAD)"
pack="index-$sha.pck"
old="$(grep -o 'index-[0-9a-f]*\.pck' docs/index.html | head -1)"
[ "$old" = "$pack" ] && { echo "docs already serves $pack"; exit 0; }

"$G" --headless --path godot --export-release "Web" build/index.html > godot/build/export.log 2>&1 || { echo "export failed: see godot/build/export.log"; exit 1; }
grep -q "SCRIPT ERROR\|Parse Error" godot/build/export.log && { echo "script errors in the export: see godot/build/export.log"; exit 1; }

for f in index.html index.js index.wasm index.audio.worklet.js index.png; do cp "godot/build/$f" "docs/$f"; done
cp godot/build/index.pck "docs/$pack"
size=$(stat -c %s "docs/$pack")
# Godot's page has no "mainPack" (it loads <executable>.pck): add it after "executable", and rename the size key
sed -i "s/\"executable\":\"index\",/\"executable\":\"index\",\"mainPack\":\"$pack\",/; s/\"index\.pck\":[0-9]*/\"$pack\":$size/" docs/index.html
grep -q "\"mainPack\":\"$pack\"" docs/index.html && grep -q "\"$pack\":$size" docs/index.html || { echo "could not point docs/index.html at $pack"; exit 1; }

for p in docs/index-*.pck; do                       # keep the new pack and the one it replaces
	b="$(basename "$p")"
	[ "$b" = "$pack" ] || [ "$b" = "$old" ] || git rm -q --cached "$p" 2>/dev/null || true
	[ "$b" = "$pack" ] || [ "$b" = "$old" ] || rm -f "$p"
done
echo "docs/ now serves $pack ($size bytes); kept $old. Commit docs/ and push."

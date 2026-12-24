#!/usr/bin/env bash
# Lints every GDScript file. Needs Godot 4.8 stable and gdtoolkit 4.5 (`pip install "gdtoolkit==4.5.*"`)
# on PATH. Run from anywhere:
#   tools/lint.sh          check formatting, gdlint rules, generated files and Godot's warnings
#   tools/lint.sh --fix    reformat with gdformat first
set -uo pipefail
cd "$(dirname "$0")/.."

status=0
if [[ "${1:-}" == "--fix" ]]; then
	gdformat scripts tests tools
fi

echo "== gdformat"
gdformat --check scripts tests tools || status=1

echo "== gdlint"
gdlint scripts tests tools || status=1

# An import writes a .uid beside each script and shader, and rewrites .import files
# when Godot adds options. Both are tracked, so a clean checkout must stay clean.
echo "== godot generated files"
stale=$(
	git ls-files --others --exclude-standard -- '*.uid' '*.import'
	git diff --name-only -- '*.uid' '*.import'
)
if [[ -n "$stale" ]]; then
	echo "$stale"
	echo "commit the files the import wrote"
	status=1
fi

# Godot only reports warnings in the editor, so promote every one to an error
# for this run (override.cfg is read on top of project.godot) and parse each
# script. Warnings switched off in project.godot stay off.
echo "== godot warnings"
trap 'rm -f override.cfg' EXIT
{
	echo "[debug]"
	godot --headless --path . --script res://tools/list_warnings.gd 2>/dev/null \
		| sed -n 's/^WARN //p' \
		| while read -r key; do echo "gdscript/warnings/$key=2"; done
} > override.cfg
if ! grep -q '=2' override.cfg; then
	echo "could not read the warning list from Godot"
	exit 1
fi
out=$(for f in $(git ls-files '*.gd'); do
	godot --headless --path . --check-only --script "res://$f" 2>&1
done | awk '
	/SCRIPT ERROR: (Parse|Compile) Error:/ { sub(/.*Error: /, ""); sub(/ \(Warning treated as error\.\)/, ""); msg = $0; next }
	/at: GDScript::reload \(res:/ && msg != "" { match($0, /res:[^)]*/); print substr($0, RSTART, RLENGTH) ": " msg; msg = "" }
' | grep -v 'Failed to compile depended scripts' | sort -u)
if [[ -n "$out" ]]; then
	echo "$out"
	echo "$(echo "$out" | wc -l | tr -d ' ') problem(s)"
	status=1
fi
exit $status

#!/usr/bin/env bash
# Runs every GUT test headless and exits non-zero if any test fails.
# Usage (Git Bash, from anywhere): GODOT=/path/to/Godot_v4.7.2-stable_win64.exe tools/run_tests.sh
set -euo pipefail

GODOT="${GODOT:-/c/Users/Anwender/Desktop/Godot_v4.7.2-stable_win64.exe}"
cd "$(dirname "$0")/.."

# Refresh the import cache and class names so new scripts are found.
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -s res://addons/gut/gut_cmdln.gd

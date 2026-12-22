#!/usr/bin/env bash
# Fails when any project script (outside addons/) has a GDScript warning or error.
# Godot prints no warnings in headless runs, so this raises them to errors in a temporary override.cfg,
# loads every script, fails on any "SCRIPT ERROR" line, and removes override.cfg again.
# Usage (Git Bash, from anywhere): GODOT=/path/to/Godot_v4.7.2-stable_win64.exe tools/lint.sh
set -euo pipefail

GODOT="${GODOT:-/c/Users/Anwender/Desktop/Godot_v4.7.2-stable_win64.exe}"
cd "$(dirname "$0")/.."

trap 'rm -f override.cfg' EXIT
{
	echo "[debug]"
	for warning in unassigned_variable unassigned_variable_op_assign unused_variable unused_local_constant \
		unused_private_class_variable unused_parameter unused_signal shadowed_variable shadowed_variable_base_class \
		shadowed_global_identifier unreachable_code unreachable_pattern standalone_expression standalone_ternary \
		incompatible_ternary untyped_declaration unsafe_property_access unsafe_method_access unsafe_cast \
		unsafe_call_argument unsafe_void_return static_called_on_instance redundant_await assert_always_true \
		assert_always_false integer_division narrowing_conversion int_as_enum_without_cast int_as_enum_without_match \
		enum_variable_without_default empty_file deprecated_keyword confusable_identifier \
		confusable_local_declaration confusable_local_usage confusable_capture_reassignment inference_on_variant \
		native_method_override get_node_default_without_onready onready_with_export missing_await; do
		echo "gdscript/warnings/${warning}=2"
	done
} > override.cfg

# --quit-after: if lint.gd itself fails to load, Godot would otherwise start the game and never exit.
output=$("$GODOT" --headless --path . --quit-after 2 -s res://tools/lint.gd 2>&1 || true)
errors=$(echo "$output" | grep -A1 "SCRIPT ERROR" | grep -v "^--$" || true)
echo "$output" | grep "Linted" || true
if [ -n "$errors" ]; then
	echo "$errors"
	echo "Lint failed: $(echo "$errors" | grep -c "SCRIPT ERROR") problem(s)."
	exit 1
fi
# Without its closing line nothing was checked (Godot not found, or it stopped early).
if ! echo "$output" | grep -q "Linted"; then
	echo "Lint failed: Godot did not check the scripts ($GODOT)."
	echo "$output" | tail -5
	exit 1
fi
echo "Lint passed: no warnings."

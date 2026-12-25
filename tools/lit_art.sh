#!/usr/bin/env bash
# Makes the lit map art (ruins, vents, corals, Naga halls, kelp, paving...): how it works and how to add a picture stands in
# tools/lit_art/README.md. Needs python with numpy and scipy, and a graphics card.
#
#   tools/lit_art.sh coral_reef            the pictures whose names begin so (several may be given)
#   tools/lit_art.sh kelp_forest           kelp is painted, not modelled (a minute or so)
#   tools/lit_art.sh ground                the ground pictures (paving, vent crust, ford)
#   tools/lit_art.sh coral_reef --install  also puts them into assets/ and imports them
#
# Look at build/lit_art/sheet.png before installing. Set GODOT and PYTHON to other programs if needed.
set -uo pipefail

GODOT="${GODOT:-/c/Users/Anwender/Desktop/Godot_v4.7.2-stable_win64.exe}"
PYTHON="${PYTHON:-python}"
cd "$(dirname "$0")/.."
names=()
install=0
for argument in "$@"; do
	case "$argument" in
		--install) install=1 ;;
		*) names+=("$argument") ;;
	esac
done
if [ ${#names[@]} -eq 0 ]; then
	grep "^#   " "$0"
	exit 1
fi
build=build/lit_art
rm -rf "$build/raw" "$build/out" "$build/ground"
mkdir -p "$build/raw" "$build/out" "$build/ground"
modelled=()
for name in "${names[@]}"; do
	case "$name" in
		ground) "$PYTHON" tools/lit_art/ground.py tools/lit_art/base "$build/ground" || exit 1 ;;
		kelp_forest*)
			for picture in 1 2 3 4 5 6; do "$PYTHON" tools/lit_art/kelp.py "$build/out" $picture >/dev/null & done
			wait ;;
		*) modelled+=("$name") ;;
	esac
done
if [ ${#modelled[@]} -gt 0 ]; then
	"$PYTHON" tools/lit_art/pictures.py "$build" || exit 1
	"$GODOT" --path . -s res://tools/lit_art/render.gd --resolution 200x200 -- "$build/pictures.json" "$build/raw" "${modelled[@]}" 2>&1 | grep -i "error\|rendered\|more than" -A3
fi
"$PYTHON" tools/lit_art/finish.py "$build/raw" "$build/out" "$build/sheet.png" || exit 1
if [ $install -eq 1 ]; then
	cp "$build"/out/*.png assets/decor/ 2>/dev/null
	cp "$build"/ground/*.png assets/terrain/ 2>/dev/null
	# The mouths the steam rises from belong to the vents' pictures.
	if compgen -G "$build/out/vent_field_*.png" >/dev/null; then cp "$build/vent_field_steam.json" assets/decor/; fi
	"$GODOT" --headless --path . --import >/dev/null 2>&1
	echo "installed; look at the map: --world=7 --map-zoom=1.5 --map-focus=X,Y --screenshot=file.png"
fi

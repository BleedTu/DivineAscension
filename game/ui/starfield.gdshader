// The universe drawn behind windows (Starfield).
shader_type canvas_item;
#include "res://game/ui/universe.gdshaderinc"

void fragment() {
	COLOR = vec4(universe(FRAGCOORD.xy / max(1.0 / SCREEN_PIXEL_SIZE.y / 900.0, 0.8), vec2(0.0)), 1.0);
}

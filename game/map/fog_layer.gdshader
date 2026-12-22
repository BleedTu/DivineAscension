shader_type canvas_item;
render_mode unshaded;
// The fog of war over a world's map ([FogLayer]): the universe over land never explored and beyond the map's edge,
// a shadow over land explored but out of sight, nothing over what is seen. The masks have one pixel a tile.
#include "res://game/ui/universe.gdshaderinc"

uniform sampler2D explored : filter_linear;
uniform sampler2D seen : filter_linear;
// The masks before the last change, and how far the change has come (0: before, 1: now).
uniform sampler2D explored_before : filter_linear;
uniform sampler2D seen_before : filter_linear;
uniform float change = 1.0;
uniform vec2 map_size = vec2(8192.0);
uniform float tile = 64.0;
uniform float shade = 0.5;
// How far the view has moved, in pixels: the nebulae follow the map a little, the far stars do not.
uniform vec2 moved = vec2(0.0);
uniform vec3 mist : source_color = vec3(0.36, 0.33, 0.52);

varying vec2 spot;

void vertex() {
	spot = VERTEX;
}

void fragment() {
	// The edges wander with the noise, so they never follow the tiles.
	vec2 wobble = vec2(textureLod(noise, spot / (tile * 7.0), 0.0).r, textureLod(noise, spot.yx / (tile * 6.0) + 0.4, 0.0).r) - 0.5;
	vec2 px = spot + wobble * tile * 0.9;
	vec2 uv = px / map_size;
	float known = mix(textureLod(explored_before, uv, 0.0).r, textureLod(explored, uv, 0.0).r, change);
	vec2 inside = min(px, map_size - px) / tile;
	known *= smoothstep(-0.05, 0.4, min(inside.x, inside.y));
	float dark = 1.0 - smoothstep(0.12, 0.55, known);
	float dim = (1.0 - smoothstep(0.25, 0.75, mix(textureLod(seen_before, uv, 0.0).r, textureLod(seen, uv, 0.0).r, change))) * shade;
	if (dark < 0.004) {
		// Most of the screen in a long game: no stars to work out.
		COLOR = vec4(0.0, 0.0, 0.0, dim);
	} else {
		vec3 sky = universe(FRAGCOORD.xy / max(1.0 / SCREEN_PIXEL_SIZE.y / 900.0, 0.8), moved);
		// A pale mist where the known land ends.
		sky += mist * dark * (1.0 - dark) * 1.1;
		float cover = dark + dim * (1.0 - dark);
		COLOR = vec4(sky * dark / cover, cover);
	}
}

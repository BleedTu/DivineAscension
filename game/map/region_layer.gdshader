shader_type canvas_item;
render_mode unshaded;
// The regions of the world shown ([RegionLayer]): thin borders between them on land and, in the control view, each
// region in the colour of whoever controls it most, striped with the next one's.

// One pixel a tile: the region's number (red + 256 * green) and whether it is land (blue).
uniform sampler2D regions : filter_nearest;
// One pixel a region: the colour of the strongest (row 0) and the next (row 1), as strong as their alpha.
uniform sampler2D colors : filter_nearest;
uniform float tile = 64.0;
uniform bool show_control = false;

varying vec2 spot;

void vertex() {
	spot = VERTEX;
}

ivec2 look_up(ivec2 cell) {
	cell = clamp(cell, ivec2(0), textureSize(regions, 0) - 1);
	vec4 found = texelFetch(regions, cell, 0) * 255.0;
	return ivec2(int(found.r + 0.5) + 256 * int(found.g + 0.5), found.b > 128.0 ? 1 : 0);
}

void fragment() {
	ivec2 cell = ivec2(floor(spot / tile));
	vec2 inside = spot - vec2(cell) * tile;
	ivec2 here = look_up(cell);
	float pixel = max(fwidth(spot.x), 0.0001);
	COLOR = vec4(0.0);
	if (here.y == 1) {
		if (show_control) {
			vec4 first = texelFetch(colors, ivec2(here.x, 0), 0);
			vec4 second = texelFetch(colors, ivec2(here.x, 1), 0);
			float stripe = step(0.62, fract((spot.x + spot.y) / (tile * 0.9)));
			COLOR = second.a > 0.0 ? mix(first, second, stripe) : first;
		}
		// How far the nearest border is.
		float away = 1e6;
		ivec2 side = look_up(cell + ivec2(-1, 0));
		away = side.y == 1 && side.x != here.x ? min(away, inside.x) : away;
		side = look_up(cell + ivec2(1, 0));
		away = side.y == 1 && side.x != here.x ? min(away, tile - inside.x) : away;
		side = look_up(cell + ivec2(0, -1));
		away = side.y == 1 && side.x != here.x ? min(away, inside.y) : away;
		side = look_up(cell + ivec2(0, 1));
		away = side.y == 1 && side.x != here.x ? min(away, tile - inside.y) : away;
		// As wide on the screen at any zoom: a pale line with a dark edge.
		float line = max(0.9 * pixel, 1.4);
		float pale = 1.0 - smoothstep(line, line + pixel, away);
		float dark = 1.0 - smoothstep(line * 2.4, line * 2.4 + pixel, away);
		COLOR = mix(COLOR, vec4(0.1, 0.06, 0.03, 1.0), dark * 0.5);
		COLOR = mix(COLOR, vec4(0.98, 0.92, 0.74, 1.0), pale * 0.72);
	}
}

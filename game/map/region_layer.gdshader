shader_type canvas_item;
render_mode unshaded;
// The regions of the world shown ([RegionLayer]): each outlined in the colour of whoever controls it most, over land
// and water alike, and the colours of the map view chosen ([MapVision]).

// One pixel a tile: the region's number (red + 256 * green).
uniform sampler2D regions : filter_nearest;
// One pixel a region: its outline's colour; see-through: nobody controls it.
uniform sampler2D outlines : filter_nearest;
// One pixel a tile: the map view's colours, as strong as their alpha, over land darkened by dim.
uniform sampler2D picture : filter_nearest;
uniform float dim = 0.45;
uniform float picture_shown = 0.0;
uniform float tile = 64.0;

varying vec2 spot;

void vertex() {
	spot = VERTEX;
}

int region_at(ivec2 cell) {
	cell = clamp(cell, ivec2(0), textureSize(regions, 0) - 1);
	vec4 found = texelFetch(regions, cell, 0) * 255.0;
	return int(found.r + 0.5) + 256 * int(found.g + 0.5);
}

void fragment() {
	ivec2 cell = ivec2(floor(spot / tile));
	vec2 inside = spot - vec2(cell) * tile;
	int here = region_at(cell);
	float pixel = max(fwidth(spot.x), 0.0001);
	COLOR = vec4(0.0);
	if (picture_shown > 0.0) {
		vec4 heat = texelFetch(picture, clamp(cell, ivec2(0), textureSize(picture, 0) - 1), 0);
		// A thin gap between the tiles, so each is a field of its own.
		vec2 edge = min(inside, tile - inside);
		heat.a *= mix(0.55, 1.0, smoothstep(0.5 * pixel, 1.5 * pixel, min(edge.x, edge.y)));
		float cover = heat.a + dim * (1.0 - heat.a);
		COLOR = vec4((heat.rgb * heat.a + vec3(0.05, 0.05, 0.08) * dim * (1.0 - heat.a)) / cover, cover);
	}
	// How far the nearest border is: the sides, and the corners where only the tile across differs.
	float away = 1e6;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			if ((x != 0 || y != 0) && region_at(cell + ivec2(x, y)) != here) {
				float side = x == 0 ? 0.0 : (x < 0 ? inside.x : tile - inside.x);
				float level = y == 0 ? 0.0 : (y < 0 ? inside.y : tile - inside.y);
				away = min(away, max(side, level));
			}
		}
	}
	// As wide on the screen at any zoom: a dark line on the border itself, the region's own colour inside it.
	float seam = max(0.7 * pixel, 0.8);
	float band = seam + max(2.4 * pixel, 3.0);
	vec4 owner = texelFetch(outlines, ivec2(here, 0), 0);
	vec4 colour = owner.a > 0.0 ? vec4(owner.rgb, 0.92) : vec4(0.86, 0.8, 0.66, 0.42);
	float in_band = 1.0 - smoothstep(band, band + pixel, away);
	float in_seam = 1.0 - smoothstep(seam, seam + pixel, away);
	vec4 line = mix(colour, vec4(0.08, 0.05, 0.03, 0.85), in_seam);
	line.a *= in_band;
	float alpha = line.a + COLOR.a * (1.0 - line.a);
	COLOR = alpha > 0.0 ? vec4((line.rgb * line.a + COLOR.rgb * COLOR.a * (1.0 - line.a)) / alpha, alpha) : vec4(0.0);
}

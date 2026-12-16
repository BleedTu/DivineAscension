shader_type canvas_item;
// Soft terrain edges (BlendLayer): a neighbour's ground drawn into a tile, fading out from the shared edge. The
// side it comes from is the draw colour's red (x) and green (y): 0 from the left or above, 1 from the right or
// below, 0.5 neither; the fade (1 at the edge, 0 at depth tiles in) follows from where the pixel lies in its
// tile, multiplied for a corner. A noise pattern makes the line where it ends ragged, so terrains meet in an
// irregular, natural border instead of a straight gradient.

uniform sampler2D noise : repeat_enable, filter_linear;
// How large the ragged shapes are (map pixels per repeat of the noise) and how ragged (0: a plain gradient).
uniform float noise_size = 150.0;
uniform float ragged = 0.65;
// A tile's size in map pixels and how far the fade reaches into it (in tiles); set by BlendLayer.
uniform float tile = 64.0;
uniform float depth = 0.5;

varying vec2 world;
// The side the fade comes from (read in vertex(): in fragment() COLOR already has the picture in it).
varying vec2 side;

void vertex() {
	world = VERTEX;
	side = COLOR.rg;
}

void fragment() {
	vec4 colour = texture(TEXTURE, UV);
	float n = texture(noise, world / noise_size).r;
	vec2 local = fract(world / tile);
	float x = side.x < 0.25 ? 1.0 - local.x / depth : (side.x > 0.75 ? 1.0 - (1.0 - local.x) / depth : 1.0);
	float y = side.y < 0.25 ? 1.0 - local.y / depth : (side.y > 0.75 ? 1.0 - (1.0 - local.y) / depth : 1.0);
	float edge = clamp(x, 0.0, 1.0) * clamp(y, 0.0, 1.0);
	float fade = smoothstep(n * ragged, n * ragged + (1.0 - ragged), edge);
	COLOR = vec4(colour.rgb, colour.a * fade);
}

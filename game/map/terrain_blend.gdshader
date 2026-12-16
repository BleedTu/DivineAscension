shader_type canvas_item;
// Soft terrain edges (BlendLayer): a neighbour's ground drawn into a tile, fading out from the shared edge. The
// fade comes as the draw colour's alpha (1 at the edge, 0 inside); a noise pattern makes the line where it ends
// ragged, so terrains meet in an irregular, natural border instead of a straight gradient.

uniform sampler2D noise : repeat_enable, filter_linear;
// How large the ragged shapes are (map pixels per repeat of the noise) and how ragged (0: a plain gradient).
uniform float noise_size = 150.0;
uniform float ragged = 0.65;

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	vec4 colour = texture(TEXTURE, UV);
	float n = texture(noise, world / noise_size).r;
	float fade = smoothstep(n * ragged, n * ragged + (1.0 - ragged), COLOR.a);
	COLOR = vec4(colour.rgb, colour.a * fade);
}

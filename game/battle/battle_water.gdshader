shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The water over a battlefield beneath the sea ([BattleWater]), drawn twice: under the units with all it has (murk, dancing sunlight, shafts
// of light, dark miasma), and over them only a breath of it, so that they stay easy to read. It needs no picture of what is below it: the
// colour it lays over everything, and the light it adds.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec2 rect_size = vec2(1280.0, 720.0);
// Where the field begins on the screen, how big a square is there, and how many there are.
uniform vec2 origin = vec2(0.0);
uniform float cell = 48.0;
uniform vec2 squares = vec2(44.0, 20.0);
// 0: under the units, 1: over them.
uniform float over = 0.0;
uniform vec3 murk : source_color = vec3(0.1, 0.3, 0.4);
uniform vec3 glimmer : source_color = vec3(1.0);
uniform float haze = 0.2;
uniform float ripple = 0.0;
uniform float shafts = 0.0;
uniform float speck = 0.0;
uniform float pulse = 0.0;
uniform float miasma = 0.0;
uniform vec3 miasma_colour : source_color = vec3(0.05, 0.065, 0.115);

// Sunlight gathered by waves (as in underwater.gdshader).
float ripples(vec2 at, float time) {
	vec2 p = mod(at * TAU, TAU) - 250.0;
	vec2 i = p;
	float c = 1.0;
	for (int n = 0; n < 4; n++) {
		float t = time * (1.0 - 3.5 / float(n + 1));
		i = p + vec2(cos(t - i.x) + sin(t + i.y), sin(t - i.y) + cos(t + i.x));
		c += 1.0 / length(vec2(p.x / (sin(i.x + t) / 0.005), p.y / (cos(i.y + t) / 0.005)));
	}
	c = 1.17 - pow(c / 4.0, 1.4);
	return clamp(pow(abs(c), 6.0), 0.0, 1.0);
}

float hash(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float specks(vec2 px, float size, float sink, float amount) {
	vec2 p = px / size + vec2(sin(TIME * 0.21 + px.y / size * 0.4) * 0.35, -TIME * sink);
	vec2 at = floor(p);
	float own = hash(at);
	if (own > amount) {
		return 0.0;
	}
	vec2 middle = vec2(0.25) + 0.5 * vec2(hash(at + 3.1), hash(at + 7.7));
	float off = length((p - at - middle) * size);
	float radius = 0.9 + 1.6 * hash(at + 11.3);
	return smoothstep(radius + 1.2, radius * 0.4, off) * (0.55 + 0.45 * sin(TIME * (0.6 + own * 2.0) + own * 40.0));
}

void fragment() {
	vec2 px = UV * rect_size;
	vec2 on_field = (px - origin) / cell;
	float inside = step(0.0, on_field.x) * step(on_field.x, squares.x) * step(0.0, on_field.y) * step(on_field.y, squares.y);
	// Two squares are as wide as a tile of the map: 64 of its pixels.
	vec2 world = on_field * 32.0;
	float drift = texture(noise, world / 900.0 + vec2(TIME * 0.008, -TIME * 0.005)).r * 0.6 + texture(noise, world / 340.0 - vec2(TIME * 0.012, 0.0)).r * 0.4;
	// The water's own colour: thicker toward the edges of the view, as sight ends there.
	float edge = smoothstep(0.35, 0.95, length((UV - 0.5) * vec2(1.0, 0.85)) * 1.45);
	// In clear water it lies in slow patches, with the ground's own colours between them; murky water is thick everywhere.
	float patches = mix(smoothstep(0.44, 0.72, drift) * 2.4, 0.6 + 0.8 * drift, smoothstep(0.12, 0.3, haze));
	float thick = (0.02 + haze * 1.35) * patches + edge * (0.2 + haze * 0.4);
	thick *= mix(1.0, 0.24, over);
	float cover = clamp(thick, 0.0, 0.8);
	vec3 col = murk * cover;
	// Dancing sunlight on the ground.
	if (ripple > 0.01 && over < 0.5) {
		float net = ripples(world / 260.0, TIME * 0.55) * 0.8 + ripples(world / 407.0 + 0.37, TIME * 0.4) * 0.55;
		col += mix(glimmer, murk, 0.55) * net * ripple * 0.34;
	}
	// Shafts of light, slanting down from the surface.
	if (shafts > 0.01) {
		float across = (world.x + world.y * 0.42) / 760.0;
		float shaft = texture(noise, vec2(across * 0.55, TIME * 0.0032)).r * 0.6 + texture(noise, vec2(across * 1.7, 0.4 + TIME * 0.0045)).r * 0.4;
		col += glimmer * smoothstep(0.5, 0.78, shaft) * shafts * mix(0.3, 0.07, over);
	}
	// Miasma creeps over the ground, never over the units.
	if (miasma > 0.02 && over < 0.5) {
		vec2 there = world / 1100.0;
		vec2 turn = vec2(texture(noise, there * 0.8 + vec2(TIME * 0.0045, TIME * 0.003)).r, texture(noise, there * 0.8 + vec2(0.37 - TIME * 0.004, 0.61)).r) - 0.5;
		float dense = texture(noise, there + turn * 0.42 + vec2(-TIME * 0.0065, TIME * 0.004)).r * 0.62 + texture(noise, there * 2.9 + turn * 0.9 + vec2(TIME * 0.011, -TIME * 0.007)).r * 0.38;
		float cloud = smoothstep(0.66 - 0.30 * miasma, 0.90 - 0.34 * miasma, dense) * min(miasma, 0.72);
		col = mix(col, miasma_colour * (0.45 + 0.8 * dense), cloud);
		cover = cover + (1.0 - cover) * cloud;
	}
	if (pulse > 0.01) {
		col += glimmer * pulse * (0.5 + 0.5 * sin(TIME * 0.7 + drift * 5.0)) * smoothstep(0.42, 0.75, drift) * mix(0.16, 0.04, over);
	}
	// Specks drift past, in front of everyone.
	if (speck > 0.01 && over > 0.5) {
		vec2 anchored = px - origin;
		col += glimmer * (specks(anchored, 38.0, 0.10, speck * 0.5) * 0.35 + specks(anchored * 0.8 + 400.0, 83.0, 0.07, speck * 0.6) * 0.6);
	}
	COLOR = vec4(col, cover) * inside;
}

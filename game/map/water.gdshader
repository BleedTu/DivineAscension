shader_type canvas_item;
// Moving water on the world map (WaterLayer), drawn over the water tiles, under the soft edges of the land.
// Everything is placed by map position, not by tile, so the water moves seamlessly across the whole sea:
// - ripples: the water picture twice over itself, drifting slowly in two directions, so the ripples change shape
//   instead of sliding along (deep water slower and larger);
// - swell: a slow wobble that bends the picture a little;
// - deep and shallow: a map of which tiles are deep (mask.g) mixes the two pictures, along a ragged line;
// - the shore: a map of how near land is (mask.r) makes the water a little lighter there, with a faint surf
//   lapping in towards the land;
// - glints: rare, soft flecks of sunlight on the shallow water.

uniform sampler2D shallow : repeat_enable, filter_linear_mipmap;
uniform sampler2D deep : repeat_enable, filter_linear_mipmap;
// r: how near land is (1 on land, 0 far out), g: deep water (1) or shallow (0); covers the whole map.
uniform sampler2D mask : filter_linear;
uniform sampler2D noise : repeat_enable, filter_linear;
// The map's size in map pixels, and how many map pixels one repeat of the water picture covers (4 tiles).
uniform vec2 map_size = vec2(2560.0, 1792.0);
uniform float art_size = 256.0;
// How fast the ripples drift (map pixels per second) and how far the swell bends them (map pixels).
uniform float drift = 5.0;
uniform float swell = 1.2;
// How much the two drifting copies' ripples are strengthened again after mixing (1: as mixed, softer).
uniform float contrast = 1.45;
// How much lighter the water is near land, how strong the surf is, and how many glints (0 for none).
uniform float shore_light = 0.10;
uniform float surf = 0.22;
uniform float glints = 0.5;
// How bright the water is drawn overall (1: as painted).
uniform float light = 0.92;

varying vec2 world;

void vertex() {
	world = VERTEX;
}

// The water picture [tex] at map position [p], two copies drifting at [speed], the second [spread] times larger.
vec3 moving(sampler2D tex, vec2 p, float speed, float spread, float time) {
	vec2 first = (p + vec2(time * speed, time * speed * 0.35)) / art_size;
	vec2 second = (p + vec2(-time * speed * 0.6, time * speed * 0.5)) / (art_size * spread) + vec2(0.37, 0.61);
	vec3 mean = textureLod(tex, vec2(0.5), 10.0).rgb;
	vec3 mixed = (texture(tex, first).rgb + texture(tex, second).rgb) * 0.5;
	return mean + (mixed - mean) * contrast;
}

void fragment() {
	float time = TIME;
	vec2 p = world + vec2(sin(world.y * 0.045 + time * 0.9), cos(world.x * 0.04 + time * 0.7)) * swell;
	vec2 near = texture(mask, world / map_size).rg;
	float ragged = texture(noise, world / 190.0).r;
	float deepness = smoothstep(0.35, 0.65, near.g + (ragged - 0.5) * 0.4);
	vec3 colour = mix(moving(shallow, p, drift, 1.37, time), moving(deep, p * 0.85, drift * 0.55, 1.6, time), deepness);
	float shore = near.r * (1.0 - deepness);
	colour += shore_light * smoothstep(0.0, 0.5, shore);
	// Surf: soft bands running in towards the land, broken up by the noise.
	float wave = sin(shore * 38.0 - time * 1.5 + ragged * 7.0);
	float band = smoothstep(0.1, 0.42, shore) * smoothstep(0.6, 1.0, wave) * smoothstep(0.25, 0.75, ragged + 0.2);
	colour = mix(colour, vec3(0.82, 0.9, 0.95), band * surf);
	// Glints: where two drifting noise patterns both peak, fading in and out as they pass each other.
	float g1 = texture(noise, world / 61.0 + vec2(time * 0.021, time * 0.013)).r;
	float g2 = texture(noise, world / 47.0 - vec2(time * 0.017, -time * 0.011)).r;
	float glint = smoothstep(0.76, 0.86, g1 * g2 * 1.25) * (1.0 - deepness * 0.7);
	colour += vec3(0.9, 0.95, 1.0) * glint * glints * 0.5;
	COLOR = vec4(colour * light, 1.0);
}

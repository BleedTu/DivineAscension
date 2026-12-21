// A black universe full of stars, drawn behind windows (Starfield). Stars come from a hash of grid cells in
// screen pixels, three layers from countless faint ones to a few bright ones with a glow, each twinkling at its
// own pace; a faint coloured haze of nebulae drifts behind them.
shader_type canvas_item;

uniform float twinkle = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// One layer: a star in some cells of [cell] pixels, [share] of them, [radius] pixels across, [glow] around it.
vec3 stars(vec2 pixel, float cell, float share, float radius, float glow, float seed) {
	vec2 id = floor(pixel / cell) + seed;
	float h = hash(id);
	if (h > share) {
		return vec3(0.0);
	}
	vec2 centre = (floor(pixel / cell) + 0.15 + hash2(id) * 0.7) * cell;
	float d = length(pixel - centre);
	float lit = 0.55 + 0.45 * sin(TIME * twinkle * (0.6 + h * 2.4) + h * 60.0);
	float core = smoothstep(radius, 0.0, d);
	float halo = glow * exp(-d / (radius * 2.5));
	// Most stars white, some bluish, some golden.
	float hue = hash(id + 7.3);
	vec3 tint = hue < 0.25 ? vec3(0.75, 0.85, 1.0) : (hue > 0.85 ? vec3(1.0, 0.9, 0.7) : vec3(1.0));
	return tint * (core + halo) * mix(0.35, 1.0, lit) * (0.5 + h / share * 0.5);
}

void fragment() {
	vec2 pixel = FRAGCOORD.xy;
	vec2 drift = vec2(TIME * 0.004, TIME * 0.002);
	float cloud = noise(pixel / 260.0 + drift) * 0.6 + noise(pixel / 110.0 - drift) * 0.4;
	vec3 sky = vec3(0.004, 0.004, 0.012);
	sky += vec3(0.07, 0.03, 0.11) * smoothstep(0.5, 1.0, cloud);
	sky += vec3(0.02, 0.05, 0.09) * smoothstep(0.55, 1.0, noise(pixel / 180.0 + 13.0));
	vec3 light = stars(pixel, 7.0, 0.10, 0.9, 0.0, 0.0);
	light += stars(pixel, 19.0, 0.22, 1.2, 0.15, 31.0);
	light += stars(pixel, 57.0, 0.20, 1.8, 0.5, 77.0);
	light += stars(pixel, 160.0, 0.18, 2.6, 0.9, 113.0);
	COLOR = vec4(sky + light, 1.0);
}

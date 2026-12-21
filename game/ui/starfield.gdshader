// A black universe full of stars, drawn behind windows (Starfield). Stars come from a hash of grid cells in
// steps of a 900-pixel-high screen (so they are as large on any screen), in layers from countless faint ones to a few bright ones. No two shine alike: each has its own
// slow rhythm, swells faster or slower than it fades, and shines more or less strongly every time; some hardly
// change, some go dark for a while. The brightest have uneven, tilted rays. The stars crowd along a ragged slanted
// band and thin out elsewhere, and a faint coloured haze of nebulae drifts and breathes behind them.
shader_type canvas_item;

// How fast everything shines (1 = a star takes shortest to longest seconds from one blink to the next).
uniform float pace = 1.0;
uniform float shortest = 6.0;
uniform float longest = 22.0;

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

// Soft, torn shapes: noise over finer, turned noise, so the grid beneath never shows.
float wisps(vec2 p) {
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float sum = 0.0;
	float part = 0.5;
	p += vec2(noise(p * 1.3 + 4.0), noise(p * 1.3 + 9.0)) * 1.2;
	for (int i = 0; i < 4; i++) {
		sum += noise(p) * part;
		p = turn * p * 2.1 + 17.0;
		part *= 0.5;
	}
	return sum / 0.9375;
}

// How brightly star [id] shines now, 0 to 1.
float shine(vec2 id) {
	float period = mix(shortest, longest, hash(id + 3.7));
	float beat = TIME * pace / period + hash(id + 11.9) * 50.0;
	float at = fract(beat);
	// The swell takes 15 to 60 percent of the time, the fading the rest.
	float peak = mix(0.15, 0.6, hash(id + 23.1));
	float wave = at < peak ? smoothstep(0.0, peak, at) : 1.0 - smoothstep(peak, 1.0, at);
	// Each blink has a strength of its own; both ends of the wave are 0, so the change is never seen.
	float strength = mix(0.25, 1.0, hash(id + floor(beat) * 0.37));
	// What is left between blinks: nearly nothing for some stars, almost all of the light for others.
	float rest = mix(0.04, 0.75, pow(hash(id + 41.3), 1.6));
	return rest + (1.0 - rest) * wave * strength;
}

// One layer: a star in some cells of [cell] pixels, [share] of them, [radius] pixels across, [glow] around it,
// rays up to [ray] pixels long.
vec3 stars(vec2 pixel, float cell, float share, float radius, float glow, float ray, float seed) {
	vec2 corner = floor(pixel / cell);
	vec2 id = corner + seed;
	float h = hash(id);
	if (h > share) {
		return vec3(0.0);
	}
	float rank = h / share;
	vec2 offset = pixel - (corner + 0.25 + hash2(id) * 0.5) * cell;
	float d = length(offset);
	float lit = shine(id);
	float size = radius * mix(0.6, 1.25, rank);
	float light = smoothstep(size, 0.0, d) + glow * lit * exp(-d / (size * 2.2));
	if (ray > 0.0) {
		// Two crossed rays, tilted, each arm of its own length, reaching out as the star swells.
		float tilt = (hash(id + 57.7) - 0.5) * 1.4;
		vec2 turned = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * offset;
		vec2 arms = mix(vec2(0.15), vec2(1.0), hash2(id + sign(turned) * 5.3)) * ray * lit;
		light += 0.55 * lit * exp(-abs(turned.y) * 1.6) * smoothstep(arms.x, 0.0, abs(turned.x));
		light += 0.55 * lit * exp(-abs(turned.x) * 1.6) * smoothstep(arms.y, 0.0, abs(turned.y));
	}
	// Nothing reaches the edge of the cell, where it would be cut.
	light *= smoothstep(cell * 0.25, cell * 0.12, d) * step(0.0, cell - 20.0) + step(cell, 19.99);
	// Most stars white, some blue, some golden, a few red; they cool a little as they fade.
	float hue = hash(id + 7.3);
	vec3 tint = hue < 0.3 ? vec3(0.65, 0.8, 1.0) : (hue > 0.94 ? vec3(1.0, 0.6, 0.5) : (hue > 0.8 ? vec3(1.0, 0.86, 0.6) : vec3(1.0)));
	tint = mix(tint * vec3(0.8, 0.85, 1.0), tint, lit);
	return tint * light * lit * mix(0.45, 1.0, rank);
}

void fragment() {
	vec2 pixel = FRAGCOORD.xy / max(1.0 / SCREEN_PIXEL_SIZE.y / 900.0, 0.8);
	vec2 drift = vec2(TIME * 0.006, TIME * 0.0025) * pace;
	// The slanted band, bent and torn by noise, so no side of the screen mirrors another.
	float across = (pixel.y - 420.0 + pixel.x * 0.38 - 260.0) / 330.0 + (noise(pixel / 300.0) - 0.5) * 1.8;
	float band = exp(-across * across) * mix(0.4, 1.0, noise(pixel / 90.0 + 5.0));
	float cloud = wisps(pixel / 330.0 + drift);
	float veil = wisps(pixel / 270.0 + 13.0 - drift * 0.7);
	float breath = 0.75 + 0.25 * sin(TIME * pace * 0.13 + noise(pixel / 400.0) * 6.0);
	vec3 sky = vec3(0.003, 0.003, 0.010);
	sky += vec3(0.15, 0.05, 0.23) * smoothstep(0.42, 0.95, cloud) * breath * (0.5 + band);
	sky += vec3(0.02, 0.08, 0.14) * smoothstep(0.45, 0.95, veil) * (1.5 - breath);
	sky += vec3(0.035, 0.028, 0.045) * band;
	vec3 light = stars(pixel, 5.0, 0.03 + 0.2 * band, 1.1, 0.0, 0.0, 0.0);
	light += stars(pixel, 11.0, 0.06 + 0.16 * band, 1.4, 0.0, 0.0, 31.0);
	light += stars(pixel, 47.0, 0.22, 1.7, 0.35, 0.0, 77.0);
	light += stars(pixel + vec2(37.0, 61.0), 173.0, 0.3, 2.3, 0.6, 20.0, 113.0);
	light += stars(pixel + vec2(210.0, 95.0), 419.0, 0.4, 3.0, 0.8, 46.0, 211.0);
	COLOR = vec4(sky + light, 1.0);
}

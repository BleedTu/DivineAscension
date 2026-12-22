// The universe behind the windows (starfield.gdshader) and in the fog of war (fog_layer.gdshader): twinkling stars
// with drifting nebulae. Stars come from a hash of grid cells in steps of a 900-pixel-high screen (so they are as
// large on any screen), in layers from countless faint ones to a few bright ones. No two shine alike: each has its own
// slow rhythm, swells faster or slower than it fades, and shines more or less strongly every time; some hardly
// change, some go dark for a while. The brightest have uneven, tilted rays. The stars crowd along a ragged slanted
// band and thin out elsewhere. The nebulae are a small seamless noise picture read a few times, each reading bending
// the next, so they flow and change shape at little cost, and veil the stars behind them where they are thick.

// BlendLayer.noise_texture.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
// How fast everything shines (1 = a star takes shortest to longest seconds from one blink to the next).
uniform float pace = 1.0;
uniform float shortest = 6.0;
uniform float longest = 22.0;
// The nebulae: how fast they flow, how strongly they glow, and their two colours.
uniform float flow = 1.6;
uniform float nebula = 1.0;
uniform vec3 nebula_a : source_color = vec3(0.50, 0.22, 0.66);
uniform vec3 nebula_b : source_color = vec3(0.10, 0.40, 0.58);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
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

// The universe at [pixel] (steps of a 900-pixel-high screen); [shift] moves the nebulae against the stars.
vec3 universe(vec2 pixel, vec2 shift) {
	// The slanted band, bent and torn by noise, so no side of the screen mirrors another.
	float across = (pixel.y - 420.0 + pixel.x * 0.38 - 260.0) / 330.0 + (textureLod(noise, pixel / 2600.0, 0.0).r - 0.5) * 2.2;
	float band = exp(-across * across) * mix(0.4, 1.0, textureLod(noise, pixel / 900.0 + 0.3, 0.0).r);
	// The nebulae: two slow, smooth currents (blurred readings) bend a cloud, finer ones fray it.
	vec2 at = (pixel + shift) / 1500.0;
	float t = TIME * flow * 0.0045;
	vec2 bend = vec2(textureLod(noise, at * 0.8 + vec2(t, -t * 0.6), 4.0).r, textureLod(noise, at.yx * 0.8 + vec2(-t * 0.7, t) + 0.37, 4.0).r) - 0.5;
	vec2 bent = at + bend * 0.42;
	float broad = textureLod(noise, bent * 0.55 + vec2(-t * 0.5, t * 0.3), 2.0).r;
	float torn = textureLod(noise, bent * 1.3 + bend * 0.2 + vec2(t * 0.9, t * 0.5), 1.0).r;
	float fine = textureLod(noise, bent * 3.4 - vec2(t * 1.3, -t), 0.0).r;
	float cloud = broad * 0.56 + torn * 0.30 + fine * 0.14;
	float veil = (1.0 - broad) * 0.5 + torn * 0.32 + (1.0 - fine) * 0.18;
	float thick = smoothstep(0.40, 0.78, cloud);
	float haze = smoothstep(0.44, 0.78, veil);
	vec3 sky = vec3(0.003, 0.003, 0.010) + vec3(0.035, 0.028, 0.045) * band;
	sky += (nebula_a * thick * (0.35 + 0.65 * thick) + nebula_b * haze * 0.55) * 0.42 * nebula;
	vec3 light = stars(pixel, 5.0, 0.03 + 0.2 * band, 1.1, 0.0, 0.0, 0.0);
	light += stars(pixel, 11.0, 0.06 + 0.16 * band, 1.4, 0.0, 0.0, 31.0);
	light += stars(pixel, 47.0, 0.22, 1.7, 0.35, 0.0, 77.0);
	light += stars(pixel + vec2(37.0, 61.0), 173.0, 0.3, 2.3, 0.6, 20.0, 113.0);
	light += stars(pixel + vec2(210.0, 95.0), 419.0, 0.4, 3.0, 0.8, 46.0, 211.0);
	return sky + light * (1.0 - 0.6 * max(thick, haze * 0.7));
}

shader_type canvas_item;
// The signs on the sea of what lies beneath it ([SeaSigns]). The colour each square is drawn in says what it is: r times 8 the kind
// (1 bubbles, 2 glimmer, 3 birds, 4 glow, 5 boats), g a number of its own. All is painted in tiles around the middle of the square.
varying flat vec2 told;

float hash(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float segment(vec2 at, vec2 a, vec2 b) {
	vec2 along = b - a;
	return length(at - a - along * clamp(dot(at - a, along) / dot(along, along), 0.0, 1.0));
}

// Paints [param ink] with strength [param much] over what is there.
vec4 over(vec4 below, vec3 ink, float much) {
	float all = much + below.a * (1.0 - much);
	return vec4(all > 0.0 ? (ink * much + below.rgb * below.a * (1.0 - much)) / all : ink, all);
}

vec4 bubbles(vec2 at, float own) {
	vec4 found = vec4(0.0);
	float foam = 0.0;
	for (int i = 0; i < 7; i++) {
		float n = float(i);
		float life = TIME * (0.45 + 0.35 * hash(vec2(n, own))) + hash(vec2(own, n + 3.0));
		float turn = floor(life);
		float age = fract(life);
		vec2 spot = (vec2(hash(vec2(n + turn, own + 1.7)), hash(vec2(own + 5.1, n + turn))) - 0.5) * 0.72;
		float away = length((at - spot) * vec2(1.0, 1.35));
		float size = 0.03 + 0.10 * age;
		float ring = smoothstep(0.028, 0.008, abs(away - size)) * (1.0 - age);
		float drop = smoothstep(0.055, 0.03, away) * step(age, 0.35);
		foam = max(foam, max(ring * 0.9, drop));
	}
	found = over(found, vec3(0.62, 0.90, 0.94), smoothstep(0.5, 0.1, length(at)) * 0.20);
	return over(found, vec3(0.94, 1.0, 1.0), foam * 0.85);
}

vec4 glimmer(vec2 at, float own) {
	vec4 found = over(vec4(0.0), vec3(0.97, 0.90, 0.86), smoothstep(0.62, 0.05, length(at * vec2(1.0, 1.25))) * 0.30);
	for (int i = 0; i < 8; i++) {
		float n = float(i);
		float angle = (n + own) * 2.4;
		vec2 spot = vec2(cos(angle), sin(angle) * 0.75) * (0.12 + 0.42 * hash(vec2(n, own)));
		float shine = pow(max(sin(TIME * (0.9 + 0.8 * hash(vec2(own, n))) + n * 2.1 + own * 9.0), 0.0), 3.0);
		vec2 off = abs(at - spot);
		float star = smoothstep(0.13, 0.0, off.x + off.y * 7.0) + smoothstep(0.13, 0.0, off.y + off.x * 7.0);
		float pearl = smoothstep(0.045, 0.025, length(at - spot));
		found = over(found, vec3(1.0, 0.97, 0.92), clamp(pearl * 0.75 + star * shine, 0.0, 1.0));
	}
	return found;
}

vec4 birds(vec2 at, float own) {
	// Ripples where the shoal stirs the water.
	float away = length(at * vec2(1.0, 1.4));
	float rings = smoothstep(0.05, 0.0, abs(fract(away * 3.2 - TIME * 0.35 + own) - 0.5)) * smoothstep(0.55, 0.15, away);
	vec4 found = over(vec4(0.0), vec3(0.86, 0.97, 1.0), rings * 0.35);
	for (int i = 0; i < 5; i++) {
		float n = float(i);
		float way = hash(vec2(n, own)) > 0.3 ? 1.0 : -1.0;
		float angle = way * TIME * (0.45 + 0.25 * hash(vec2(own, n))) + n * 1.9 + own * 6.3;
		vec2 spot = vec2(cos(angle), sin(angle) * 0.72) * (0.30 + 0.32 * hash(vec2(n + 4.0, own)));
		vec2 ahead = normalize(vec2(-sin(angle), cos(angle) * 0.72) * way);
		vec2 off = at - spot;
		vec2 turned = vec2(dot(off, vec2(-ahead.y, ahead.x)), dot(off, ahead));
		float beat = sin(TIME * (7.0 + 3.0 * hash(vec2(n, n))) + n) * step(0.35, fract(TIME * 0.23 + n * 0.37));
		vec2 wing = vec2(abs(turned.x), turned.y);
		vec2 elbow = vec2(0.065, 0.028);
		vec2 tip = vec2(0.135 - 0.02 * abs(beat), -0.015 + 0.045 * beat);
		// The wings grow thinner toward their tips.
		float line = min(min(segment(wing, vec2(0.0), elbow), segment(wing, elbow, tip) + 0.006 * smoothstep(0.06, 0.13, wing.x)), segment(wing, vec2(0.0, 0.03), vec2(0.0, -0.05)) - 0.004);
		found = over(found, vec3(0.02, 0.08, 0.14), smoothstep(0.032, 0.012, line) * 0.55);
		found = over(found, mix(vec3(0.98, 0.99, 1.0), vec3(0.45, 0.50, 0.55), smoothstep(0.09, 0.125, wing.x)), smoothstep(0.015, 0.007, line));
	}
	return found;
}

vec4 glow(vec2 at, float own) {
	float away = length(at);
	float breath = 0.75 + 0.25 * sin(TIME * 0.9 + own * 6.3);
	// Uneven, like light through moving water.
	float wave = 0.5 + 0.25 * sin(at.x * 2.3 + TIME * 0.42 + sin(at.y * 1.9 - TIME * 0.31) * 1.7 + own * 6.3)
		+ 0.25 * sin(at.y * 2.9 - TIME * 0.37 + sin(at.x * 1.5 + TIME * 0.27) * 2.1);
	float light = smoothstep(2.45, 0.0, away) * breath;
	float shafts = wave * smoothstep(2.3, 0.4, away) * smoothstep(0.1, 0.9, away) * 0.25;
	return vec4(mix(vec3(0.16, 0.78, 0.46), vec3(0.66, 1.0, 0.72), light * light), clamp(light * 0.52 + shafts * breath, 0.0, 0.85));
}

vec4 boats(vec2 at, float own) {
	vec4 found = vec4(0.0);
	for (int i = 0; i < 2; i++) {
		float n = float(i);
		float side = n * 2.0 - 1.0;
		float drift = TIME * 0.22 + own * 6.3 + n * 2.6;
		vec2 off = at - vec2(side * 0.44 + 0.08 * sin(drift), side * 0.26 + 0.05 * cos(drift * 1.3));
		off = mat2(vec2(cos(0.07 * sin(TIME * 1.3 + n)), sin(0.07 * sin(TIME * 1.3 + n))), vec2(-sin(0.07 * sin(TIME * 1.3 + n)), cos(0.07 * sin(TIME * 1.3 + n)))) * off;
		off.x *= side;
		// The hull, the mast and a small sail; the wake under it all.
		float wake = smoothstep(0.24, 0.1, length((off - vec2(0.0, 0.09)) * vec2(1.0, 3.2)));
		found = over(found, vec3(0.88, 0.97, 1.0), wake * 0.45);
		float half_long = 0.19 - 0.9 * max(off.y - 0.0, 0.0) * 0.9;
		float hull = smoothstep(0.012, -0.004, max(abs(off.x) - half_long, abs(off.y - 0.045) - 0.045 - 0.12 * off.x * off.x));
		float rim = smoothstep(0.03, 0.014, max(abs(off.x) - half_long, abs(off.y - 0.045) - 0.045 - 0.12 * off.x * off.x));
		float mast = smoothstep(0.016, 0.008, segment(off, vec2(0.0, 0.0), vec2(0.0, -0.28)));
		float sail = step(0.015, off.x) * smoothstep(0.008, -0.004, off.x / 0.17 + (-off.y - 0.03) / 0.24 - 1.0) * step(0.03, -off.y);
		found = over(found, vec3(0.10, 0.06, 0.04), rim);
		found = over(found, vec3(0.52, 0.33, 0.19), hull);
		found = over(found, vec3(0.16, 0.10, 0.07), mast);
		found = over(found, vec3(0.95, 0.90, 0.78), sail);
	}
	return found;
}

void vertex() {
	told = COLOR.rg;
}

void fragment() {
	int kind = int(round(told.r * 8.0));
	float own = told.g;
	vec2 at = UV - 0.5;
	if (kind == 1) {
		COLOR = bubbles(at, own);
	} else if (kind == 2) {
		COLOR = glimmer(at * 1.9, own);
	} else if (kind == 3) {
		COLOR = birds(at * 1.9, own);
	} else if (kind == 4) {
		COLOR = glow(at * 5.0, own);
	} else {
		COLOR = boats(at * 1.9, own);
	}
}

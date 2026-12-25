shader_type canvas_item;
// A current beneath the sea ([CurrentLayer]): a stream of paler water with fine threads winding along it, brighter wisps shooting through
// and small bubbles carried with them. TEXTURE tells where each spot lies on the current: r how far along it (tiles), g how far from its
// middle (1 at its edge), b half its breadth (tiles), a 0 at its ends to 1.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec4 deep : source_color = vec4(0.30, 0.70, 0.80, 1.0);
uniform vec4 pale : source_color = vec4(0.86, 0.99, 1.0, 1.0);

float hash(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

float ridge(vec2 at) {
	return 1.0 - abs(texture(noise, at).r * 2.0 - 1.0);
}

// Wisps with a bright head and a long tail fading behind it, in lanes [param lane] tiles broad.
float wisps(float along, float side, float lane, float speed, float often, float seed) {
	float row = floor(side / lane);
	float own = hash(vec2(row, seed));
	float cell = along / (3.5 + own * 3.0) - TIME * speed * (0.75 + own * 0.5) + own * 17.0;
	float here = hash(vec2(row + seed, floor(cell)));
	float at = fract(cell);
	float middle = fract(side / lane) - 0.5 + (here - 0.5) * 0.4;
	float thin = mix(0.05, 0.22, at);
	return step(1.0 - often, here) * smoothstep(0.0, 0.85, at) * smoothstep(1.0, 0.93, at) * (1.0 - smoothstep(0.0, thin, abs(middle)));
}

void fragment() {
	vec4 flow = texture(TEXTURE, UV);
	float along = flow.r;
	float side = flow.g * flow.b;
	// The stream swells and bends as it goes.
	float swell = texture(noise, vec2(along / 17.0 - TIME * 0.035, side / 9.0 + 0.3)).r - 0.5;
	float bend = texture(noise, vec2(along / 9.0 - TIME * 0.055, 0.71)).r - 0.5;
	float winding = side + bend * 0.55 * (1.0 - flow.g * flow.g * 0.6);
	float edge = abs(flow.g) + swell * 0.55;
	float body = (1.0 - smoothstep(0.30, 1.0, edge)) * flow.a;
	if (body <= 0.002) {
		discard;
	}
	float veil = texture(noise, vec2(along / 12.0 - TIME * 0.060, winding / 4.2)).r;
	float fine = pow(ridge(vec2(along / 15.0 - TIME * 0.085, winding / 3.4 + 0.21 + swell * 0.10)), 7.0);
	float finer = pow(ridge(vec2(along / 10.0 - TIME * 0.120, winding / 2.0 + 0.57 - swell * 0.12)), 9.0);
	float quick = wisps(along, winding, 0.36, 0.34, 0.40, 3.0) + wisps(along + 1.7, winding + 0.17, 0.30, 0.26, 0.30, 11.0) * 0.7;
	// Bubbles.
	vec2 bubble = vec2(along - TIME * 1.35, winding) * 2.6;
	vec2 cell = floor(bubble);
	float round_one = length(fract(bubble) - 0.5 - 0.28 * (vec2(hash(cell + 2.3), hash(cell + 8.1)) - 0.5));
	float size = 0.05 + 0.08 * hash(cell + 4.4);
	float bubbles = step(0.84, hash(cell)) * smoothstep(size, size * 0.55, round_one);
	float light = fine * 0.55 + finer * 0.45 + quick * 0.75 + bubbles * 0.8;
	float shown = 0.10 + 0.26 * smoothstep(0.32, 0.75, veil) + light * 0.62;
	COLOR = vec4(mix(deep.rgb, pale.rgb, clamp(0.25 + light, 0.0, 1.0)), clamp(shown, 0.0, 0.9) * body);
}

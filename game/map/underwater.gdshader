shader_type canvas_item;
render_mode unshaded;
// The light on a world beneath the sea ([WorldLight] uses it there instead of world_light.gdshader, with the same settings and four
// pictures more, a pixel a tile, that say how the water of each tile's biome looks: [DepthsLook]). Everything sways a little as seen
// through water, fades into the water's colour, and lives: sunlight dances on shallow ground, shafts of light fall between the kelp,
// specks drift, and in the deep only what glows by itself is bright.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D light_map : filter_linear;
uniform vec2 rect_size = vec2(1280.0, 720.0);
uniform vec2 view_origin = vec2(0.0);
uniform float view_scale = 1.0;
uniform vec4 map_rect = vec4(0.0, 0.0, 2560.0, 1792.0);
uniform float glow = 0.0;
uniform float night_brightness = 0.55;
uniform float night_glow = 1.0;
uniform float night = 0.0;
// 0 in a map view, whose colours the water would change.
uniform float shadows_shown = 1.0;
uniform sampler2D explored : filter_linear;
uniform float fogged = 0.0;
// tint (a: haze), murk (a: ripples), life (shafts, specks, sway, pulse) and glimmer of the water.
uniform sampler2D water_tint : filter_linear;
uniform sampler2D water_murk : filter_linear;
uniform sampler2D water_life : filter_linear;
uniform sampler2D water_glimmer : filter_linear;
// How thick dark clouds hang there (red).
uniform sampler2D water_miasma : filter_linear;
uniform vec3 miasma_colour : source_color = vec3(0.05, 0.065, 0.115);

// Sunlight gathered by waves: bright nets that never repeat to the eye.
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

// Drifting specks: at most one in each cell of a grid that sinks slowly. x: how bright, y: a random number of its own.
vec2 specks(vec2 px, float size, float sink, float time, float amount) {
	vec2 p = px / size + vec2(sin(time * 0.21 + px.y / size * 0.4) * 0.35, -time * sink);
	vec2 cell = floor(p);
	float own = hash(cell);
	if (own > amount) {
		return vec2(0.0);
	}
	vec2 middle = vec2(0.25) + 0.5 * vec2(hash(cell + 3.1), hash(cell + 7.7));
	float off = length((p - cell - middle) * size);
	float radius = 0.9 + 1.7 * hash(cell + 11.3);
	float twinkle = 0.55 + 0.45 * sin(time * (0.6 + own * 2.0) + own * 40.0);
	return vec2(smoothstep(radius + 1.2, radius * 0.4, off) * twinkle, hash(cell + 5.9));
}

void fragment() {
	vec2 px = UV * rect_size;
	vec2 world = view_origin + px / view_scale;
	vec2 m = (world - map_rect.xy) / map_rect.zw;
	float inside = step(0.0, m.x) * step(m.x, 1.0) * step(0.0, m.y) * step(m.y, 1.0);
	vec2 at = clamp(m, 0.0, 1.0);
	float calm = shadows_shown;
	vec4 life = texture(water_life, at) * calm;
	// Seen through water, everything sways.
	vec2 bend = vec2(sin(world.y * 0.034 + TIME * 1.15) + 0.5 * sin(world.y * 0.011 - TIME * 0.6), cos(world.x * 0.029 + TIME * 0.95));
	vec3 seen = texture(screen, SCREEN_UV).rgb;
	vec3 col = texture(screen, SCREEN_UV + bend * life.b * 1.5 * clamp(view_scale, 0.3, 1.3) * inside / rect_size).rgb;
	vec3 drawn = col;
	vec4 tint = texture(water_tint, at);
	vec4 murk = texture(water_murk, at);
	vec3 glimmer = texture(water_glimmer, at).rgb;
	float bright = mix(1.0, night_brightness, night);
	// The water: its light, and slow clouds of murk drifting through it.
	float drift = texture(noise, world / 900.0 + vec2(TIME * 0.008, -TIME * 0.005)).r * 0.6 + texture(noise, world / 340.0 - vec2(TIME * 0.012, 0.0)).r * 0.4;
	col = mix(col, col * tint.rgb, mix(0.35, 1.0, calm));
	float haze = tint.a * (0.55 + 0.9 * drift) * mix(0.25, 1.0, calm);
	col = mix(col, murk.rgb, clamp(haze, 0.0, 0.92));
	// Dancing sunlight, only close enough to make out the nets.
	float near_enough = smoothstep(0.22, 0.6, view_scale);
	if (murk.a * calm > 0.01 && near_enough > 0.0) {
		float net = ripples(world / 260.0, TIME * 0.55) * 0.8 + ripples(world / 407.0 + 0.37, TIME * 0.4) * 0.55;
		col += (0.22 + drawn * 0.95) * glimmer * net * murk.a * calm * near_enough * 0.62;
	}
	// Shafts of light, slanting down from the surface. Each stands at its place on the map and only swells and fades there.
	if (life.r > 0.01) {
		float across = (world.x + world.y * 0.42) / 1100.0;
		float shaft = texture(noise, vec2(across * 0.55, TIME * 0.0032)).r * 0.6 + texture(noise, vec2(across * 1.7, 0.4 + TIME * 0.0045)).r * 0.4;
		float reach = texture(noise, vec2(across * 0.4 + 0.63, (world.y - world.x * 0.42) / 3400.0)).r;
		col += glimmer * smoothstep(0.5, 0.78, shaft) * smoothstep(0.36, 0.6, reach) * life.r * 0.32;
	}
	// Miasma: dark clouds creeping over the ground in slow tongues, thin enough in places to see what stands there.
	float foul = texture(water_miasma, at).r * calm;
	if (foul > 0.02) {
		vec2 there = world / 1350.0;
		vec2 turn = vec2(texture(noise, there * 0.8 + vec2(TIME * 0.0045, TIME * 0.003)).r, texture(noise, there * 0.8 + vec2(0.37 - TIME * 0.004, 0.61)).r) - 0.5;
		float thick = texture(noise, there + turn * 0.42 + vec2(-TIME * 0.0065, TIME * 0.004)).r * 0.62
			+ texture(noise, there * 2.9 + turn * 0.9 + vec2(TIME * 0.011, -TIME * 0.007)).r * 0.38;
		float cloud = smoothstep(0.66 - 0.30 * foul, 0.90 - 0.34 * foul, thick);
		float rim = cloud * (1.0 - cloud) * 4.0;
		col = mix(col, miasma_colour * (0.45 + 0.8 * thick), cloud * min(foul * 1.35, 0.90));
		col += glimmer * rim * foul * 0.035;
	}
	col *= bright;
	// What glows by itself lights what is around it.
	vec3 light = texture(light_map, at).rgb * mix(glow, night_glow, night);
	col += drawn * light * 1.25 + light * 0.12;
	// Something breathes down there.
	if (life.a > 0.01) {
		float breath = 0.5 + 0.5 * sin(TIME * 0.7 + drift * 5.0);
		col += glimmer * life.a * breath * smoothstep(0.42, 0.75, drift) * 0.16;
	}
	if (life.g > 0.01) {
		vec2 anchored = px + view_origin * view_scale;
		vec2 fine = specks(anchored, 38.0, 0.10, TIME, life.g * 0.55);
		vec2 large = specks(anchored * 0.8 + 400.0, 83.0, 0.07, TIME + 30.0, life.g * 0.6);
		vec3 of_fine = mix(glimmer, glimmer.brg, step(0.72, fine.y) * life.a);
		vec3 of_large = mix(glimmer, glimmer.brg, step(0.6, large.y) * life.a);
		col += of_fine * fine.x * 0.4 + of_large * large.x * 0.75;
	}
	float known = smoothstep(0.12, 0.55, texture(explored, at).r) * inside;
	COLOR = vec4(mix(seen, clamp(col, 0.0, 1.0), max(known, (1.0 - fogged) * inside)), 1.0);
}

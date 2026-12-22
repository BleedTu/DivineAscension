shader_type canvas_item;
render_mode unshaded;
// The light on a world's map ([WorldLight]), drawn over everything below the interface: shadows of passing
// clouds on the map, the world's colour grading (tint, brightness, saturation, contrast), and glows from
// glowing terrain and lit sites (a light map with a pixel colour per quarter tile). night 0..1 blends from the
// world's day light to its night light.

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D light_map : filter_linear;
// The screen in pixels, the map pixel at the screen's top left, screen pixels per map pixel.
uniform vec2 rect_size = vec2(1280.0, 720.0);
uniform vec2 view_origin = vec2(0.0);
uniform float view_scale = 1.0;
// The map: x, y, width, height in map pixels.
uniform vec4 map_rect = vec4(0.0, 0.0, 2560.0, 1792.0);

uniform vec4 tint : source_color = vec4(1.0);
uniform float brightness = 1.0;
uniform float saturation = 1.0;
uniform float contrast = 1.0;
uniform float shadows = 0.0;
// How much of the cloud shadows shows: none in a map view, whose colours they would change.
uniform float shadows_shown = 1.0;
uniform float glow = 0.0;
uniform vec4 night_tint : source_color = vec4(0.62, 0.7, 0.95, 1.0);
uniform float night_brightness = 0.55;
uniform float night_saturation = 0.6;
uniform float night_contrast = 1.05;
uniform float night_shadows = 0.0;
uniform float night_glow = 1.0;
uniform float night = 0.0;
// The explored tiles, a pixel each, while the fog of war is on: the light falls only on land the player knows.
uniform sampler2D explored : filter_linear;
uniform float fogged = 0.0;

void fragment() {
	vec3 col = texture(screen, SCREEN_UV).rgb;
	vec3 seen = col;
	vec2 world = view_origin + UV * rect_size / view_scale;
	vec2 m = (world - map_rect.xy) / map_rect.zw;
	float inside = step(0.0, m.x) * step(m.x, 1.0) * step(0.0, m.y) * step(m.y, 1.0);
	// Shadows of clouds drifting over the land, the same way the sky's clouds drift.
	vec2 uv = world / 1400.0 + vec2(TIME * 0.006, TIME * 0.0025);
	float c = texture(noise, uv).r * 0.65 + texture(noise, uv * 2.7 + vec2(0.31, 0.17)).r * 0.35;
	col *= 1.0 - smoothstep(0.52, 0.68, c) * mix(shadows, night_shadows, night) * shadows_shown * inside;
	// Colour grading.
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, mix(saturation, night_saturation, night));
	col = (col - 0.5) * mix(contrast, night_contrast, night) + 0.5;
	col *= mix(tint.rgb, night_tint.rgb, night) * mix(brightness, night_brightness, night);
	// Glows light what is around them in their colour, however dark the world (the colour as it was before
	// the grading), and add a little colour of their own.
	vec3 light = texture(light_map, clamp(m, 0.0, 1.0)).rgb * inside * mix(glow, night_glow, night);
	col += seen * light * 1.2 + light * 0.1;
	float known = smoothstep(0.12, 0.55, texture(explored, clamp(m, 0.0, 1.0)).r) * inside;
	COLOR = vec4(mix(seen, max(col, 0.0), max(known, 1.0 - fogged)), 1.0);
}

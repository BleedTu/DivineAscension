shader_type canvas_item;
render_mode unshaded;
// The sky behind a world's map ([WorldLight]): a gradient down the screen, clouds drifting far below the map
// (they pan and zoom less than the map, so they look deep), rising sparks (embers, dust) and the map's own
// shadow falling on the sky. Positions: px = screen pixels, world = the map's pixels.

uniform vec4 top_color : source_color = vec4(0.36, 0.55, 0.78, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.68, 0.8, 0.92, 1.0);
uniform vec4 cloud_color : source_color = vec4(1.0);
uniform float cloud_amount = 0.4;
uniform float sparks = 0.0;
uniform vec4 spark_color : source_color = vec4(1.0, 0.6, 0.25, 1.0);
// A seamless noise picture the clouds are made of.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
// The screen in pixels, the map pixel at the screen's top left, and screen pixels per map pixel.
uniform vec2 rect_size = vec2(1280.0, 720.0);
uniform vec2 view_origin = vec2(0.0);
uniform float view_scale = 1.0;
// The map: x, y, width, height in map pixels; one tile's size.
uniform vec4 map_rect = vec4(0.0, 0.0, 2560.0, 1792.0);
uniform float tile = 64.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Clouds at screen pixel px, [depth] 0..1 (deeper ones pan less and drift slower).
float cloud_layer(vec2 px, float depth, float size) {
	vec2 centre = view_origin + rect_size * 0.5 / view_scale;
	float zoom = mix(view_scale, 1.0, depth);
	vec2 p = centre * (1.0 - depth) + (px - rect_size * 0.5) / zoom;
	vec2 uv = p / size + vec2(TIME * 0.006, TIME * 0.0025) * (1.0 - depth * 0.5);
	float c = texture(noise, uv).r * 0.65 + texture(noise, uv * 2.7 + vec2(0.31, 0.17)).r * 0.35;
	float threshold = 0.72 - 0.42 * cloud_amount;
	return smoothstep(threshold, threshold + 0.16, c) * clamp(cloud_amount * 4.0, 0.0, 1.0);
}

void fragment() {
	vec2 px = UV * rect_size;
	vec3 col = mix(top_color.rgb, bottom_color.rgb, UV.y);
	// Two cloud layers: a far, slow one and a nearer one over it.
	float far = cloud_layer(px, 0.8, 900.0);
	col = mix(col, mix(cloud_color.rgb, col, 0.35), far * 0.8);
	float near = cloud_layer(px + vec2(400.0, 250.0), 0.6, 640.0);
	col = mix(col, cloud_color.rgb, near * 0.75);
	// Sparks rising: in some cells of a grid that moves up the screen, a flickering point.
	if (sparks > 0.0) {
		for (int layer = 0; layer < 2; layer++) {
			float size = layer == 0 ? 26.0 : 41.0;
			vec2 sp = (px + vec2(sin(TIME * 0.4 + float(layer)) * 12.0, TIME * (layer == 0 ? 22.0 : 14.0))) / size;
			vec2 cell = floor(sp);
			vec2 at = vec2(hash(cell + 3.1), hash(cell + 7.7));
			float chosen = step(1.0 - sparks * 0.3, hash(cell + float(layer) * 13.0));
			float flicker = 0.55 + 0.45 * sin(TIME * 3.0 + hash(cell) * 40.0);
			col += spark_color.rgb * chosen * flicker * smoothstep(0.11, 0.0, length(fract(sp) - at));
		}
	}
	// The map's shadow on the sky below it, falling down and to the right.
	vec2 world = view_origin + px / view_scale - vec2(0.3, 0.55) * tile;
	vec2 outside = max(map_rect.xy - world, world - (map_rect.xy + map_rect.zw));
	float dist = length(max(outside, 0.0)) + min(max(outside.x, outside.y), 0.0);
	col *= 1.0 - 0.5 * (1.0 - smoothstep(-tile * 0.3, tile * 1.8, dist));
	COLOR = vec4(col, 1.0);
}

shader_type canvas_item;
// A current on the sea floor ([CurrentLayer]): pale streaks and soft arrows running along it. UV.x: how far along it, in map pixels; UV.y:
// from -1 to 1 across it; the colour's alpha fades its ends.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec4 pale : source_color = vec4(0.75, 0.96, 1.0, 1.0);

void fragment() {
	float across = abs(UV.y);
	float body = 1.0 - smoothstep(0.35, 1.0, across);
	float streak = texture(noise, vec2(UV.x / 620.0 - TIME * 0.11, UV.y * 0.23)).r;
	float arrow = fract(UV.x / 96.0 - TIME * 0.62 + across * 0.30);
	float head = smoothstep(0.62, 0.86, arrow) * (1.0 - smoothstep(0.86, 0.96, arrow));
	float shown = body * (0.09 + 0.55 * smoothstep(0.5, 0.75, streak) * 0.6) + head * (1.0 - smoothstep(0.45, 0.8, across)) * 0.5;
	COLOR = vec4(pale.rgb, shown * COLOR.a);
}

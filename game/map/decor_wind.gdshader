shader_type canvas_item;
// Wind in the world map's trees (DecorLayer). Each picture covers one tile; its pixels move sideways, more
// towards the top of the tile than at its foot, so the crowns sway while the trunks stand. Gusts swell and
// fade and run across the map; the sway's phase also changes along the picture, so trees in one grove do not
// move in step. With shadow on, a soft dark copy is drawn instead (blurred by sampling a smaller mipmap).

// How far the top of a tile moves at full gust, in the picture's own pixels (4 of them make a map pixel for
// 256 px pictures on 64 px tiles).
uniform float sway = 5.0;
uniform float speed = 1.7;
// Gusts: how often they come (per second) and how much the sway drops between them (0 to 1).
uniform float gust_rate = 0.3;
uniform float calm = 0.45;
// How fast the phase changes across the map (per map pixel) and along a picture (per picture pixel).
uniform float wave = 0.02;
uniform float ripple = 0.035;
uniform bool shadow = false;
uniform float shadow_strength = 0.65;
uniform float shadow_blur = 1.6;

varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float height = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.5);
	float gust = 1.0 - calm * (0.5 + 0.5 * sin(TIME * gust_rate * 6.2832 - world.x * 0.004 - world.y * 0.002));
	float along = UV.x / TEXTURE_PIXEL_SIZE.x;
	float phase = TIME * speed - world.x * wave - world.y * wave * 0.5;
	float shift = sway * height * gust * (0.75 * sin(phase + along * ripple) + 0.25 * sin(phase * 2.3 + along * ripple * 2.0));
	// A mirrored picture runs right to left: move it the same way on screen.
	float facing = dFdx(UV.x) < 0.0 ? -1.0 : 1.0;
	vec2 uv = UV - vec2(facing * shift * TEXTURE_PIXEL_SIZE.x, 0.0);
	if (shadow) {
		COLOR = vec4(0.0, 0.0, 0.0, texture(TEXTURE, uv, shadow_blur).a * shadow_strength);
	} else {
		COLOR = texture(TEXTURE, uv);
	}
}

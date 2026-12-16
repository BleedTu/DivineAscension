shader_type canvas_item;
// Wind in the world map's trees (DecorLayer; hills and other still decorations are drawn as they are). Each
// picture's pixels move sideways, more towards its top than at its foot, so the crowns sway while the trunks
// and shadows stand. Gusts swell and fade and run across the
// map; the sway's phase also changes along the picture, so trees in one grove do not move in step. The trees
// also take on a little of the grass's warm light (light), so they sit in the same sun as their ground.

// How far the top of a picture moves at full gust, in the picture's own pixels (about 3 make a map pixel for
// groves, 4 for dense forest).
uniform float sway = 4.0;
uniform float speed = 1.7;
// Gusts: how often they come (per second) and how much the sway drops between them (0 to 1).
uniform float gust_rate = 0.3;
uniform float calm = 0.45;
// How fast the phase changes across the map (per map pixel) and along a picture (per picture pixel).
uniform float wave = 0.02;
uniform float ripple = 0.035;
// Multiplies the trees' colours: a little warmer and yellower, like the grass. vec3(1.0) leaves them as drawn.
uniform vec3 light = vec3(1.05, 1.03, 0.9);

varying vec2 world;
// 1 for decorations that sway and take on the warm light (trees), 0 for those drawn as they are (hills): the
// draw colour's red channel (DecorLayer), which does not tint the picture.
varying float windy;
// How bright the picture is drawn (data/terrain.json "decor_light": mountains a little darker): the draw
// colour's green channel.
varying float brightness;
// A terrain's pictures are packed into one atlas (columns, rows: the draw colour's blue and alpha times 8), so
// they batch into few draw calls; the sway is reckoned from where a pixel lies in its own picture.
varying vec2 grid;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	windy = COLOR.r;
	brightness = COLOR.g;
	grid = max(round(COLOR.ba * 8.0), vec2(1.0));
}

void fragment() {
	vec2 local = fract(UV * grid);
	float height = pow(clamp(1.0 - local.y, 0.0, 1.0), 1.5);
	float gust = 1.0 - calm * (0.5 + 0.5 * sin(TIME * gust_rate * 6.2832 - world.x * 0.004 - world.y * 0.002));
	float along = UV.x / TEXTURE_PIXEL_SIZE.x;
	float phase = TIME * speed - world.x * wave - world.y * wave * 0.5;
	float shift = windy * sway * height * gust * (0.75 * sin(phase + along * ripple) + 0.25 * sin(phase * 2.3 + along * ripple * 2.0));
	// A mirrored picture runs right to left: move it the same way on screen.
	float facing = dFdx(UV.x) < 0.0 ? -1.0 : 1.0;
	vec2 uv = UV - vec2(facing * shift * TEXTURE_PIXEL_SIZE.x, 0.0);
	vec4 colour = texture(TEXTURE, uv);
	COLOR = vec4(colour.rgb * mix(vec3(1.0), light, windy) * brightness, colour.a);
}

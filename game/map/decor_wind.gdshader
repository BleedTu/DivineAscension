shader_type canvas_item;
// Wind in the world map's trees (DecorLayer; hills and other still decorations are drawn as they are). Each
// picture's pixels move sideways, more towards its top than at its foot, so the crowns sway while the trunks
// and shadows stand. Gusts swell and fade and run across the
// map; the sway's phase also changes along the picture, so trees in one grove do not move in step. The trees
// also take on a little of the grass's warm light (light), so they sit in the same sun as their ground.
// Beneath the sea long plants swing in the water instead (surge): slow and far, the bend running up from their foot. And steam rises
// from the mouths of vents (steam), which stand still themselves.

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
// How far the water swings the top of a plant, in the picture's own pixels, and how fast.
uniform float surge = 17.0;
uniform float surge_speed = 1.05;
// Where steam rises from each picture of the atlas, 5 for each: x, y and breadth, as shares of the picture (breadth 0: none).
uniform vec4 mouths[80];
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
// Nothing is drawn beyond this part of the map (left, top, right, bottom).
uniform vec4 shown = vec4(-1e6, -1e6, 1e6, 1e6);

varying vec2 world;
// How the picture moves, the draw colour's red channel (DecorLayer), which does not tint the picture: 1 for decorations that sway in
// the wind and take on the warm light (trees), 0.5 for plants the water swings, 0.25 for vents with steam, 0 for those drawn as they are
// (hills).
varying float moves;
// How bright the picture is drawn (data/terrain.json "decor_light": mountains a little darker): the draw
// colour's green channel.
varying float brightness;
// A terrain's pictures are packed into one atlas (columns, rows: the draw colour's blue and alpha times 8), so
// they batch into few draw calls; the sway is reckoned from where a pixel lies in its own picture.
varying vec2 grid;
// Which picture on the map this is (its corner), the same all over it.
varying flat vec2 stands;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	moves = COLOR.r;
	brightness = COLOR.g;
	grid = max(round(COLOR.ba * 8.0), vec2(1.0));
	stands = floor(world / 64.0);
}

// The steam over one spot of a picture ([param local], its shares) with the mouths from [param first] on: colour and how thick it is.
vec4 steam(vec2 local, int first, vec2 spot) {
	vec4 all = vec4(0.0);
	for (int index = 0; index < 5; index++) {
		vec4 mouth = mouths[first + index];
		vec2 off = vec2(local.x - mouth.x, mouth.y - local.y);
		if (mouth.z <= 0.0 || off.y < -0.03 || off.y > 0.5) {
			continue;
		}
		float own = fract(sin(dot(vec2(float(first + index), spot.x + spot.y * 57.0), vec2(12.9898, 78.233))) * 43758.5);
		float rise = off.y / (0.26 + mouth.z * 4.5);
		// It leans with the water, and wavers more the higher it is.
		float lean = rise * rise * 0.05 + sin(off.y * 13.0 - TIME * 1.1 + own * 6.3) * 0.016 * smoothstep(0.0, 0.6, rise);
		float side = (off.x - lean) / (mouth.z * 1.25 + off.y * 0.20);
		vec2 at = vec2(off.x * 1.5 + own * 5.0, off.y * 1.15 - TIME * 0.085);
		float swirl = texture(noise, at * 0.6 + vec2(0.3, -TIME * 0.02)).r - 0.5;
		float puffs = texture(noise, at + swirl * 0.16).r * 0.62 + texture(noise, at * 2.4 + swirl * 0.3 + 0.41).r * 0.38;
		float thick = smoothstep(1.05, 0.15, abs(side) + (puffs - 0.5) * -1.9) * smoothstep(1.0, 0.15, rise - (puffs - 0.5) * 0.9) * smoothstep(-0.03, 0.02, off.y);
		float lit = clamp(0.5 + (puffs - texture(noise, at + swirl * 0.16 + vec2(0.05, -0.05)).r) * 1.8 - side * 0.18, 0.0, 1.0);
		vec3 colour = mix(vec3(0.30, 0.28, 0.36), vec3(0.88, 0.86, 0.94), lit) + vec3(1.0, 0.42, 0.12) * exp(-off.y * 26.0) * 0.8;
		float cover = thick * 0.66;
		all = vec4(mix(all.rgb, colour, all.a > 0.0 ? cover / max(cover + all.a * (1.0 - cover), 0.001) : 1.0), cover + all.a * (1.0 - cover));
	}
	return all;
}

void fragment() {
	vec2 local = fract(UV * grid);
	float windy = step(0.75, moves);
	float swung = step(0.4, moves) * step(moves, 0.6);
	float within = step(shown.x, world.x) * step(shown.y, world.y) * step(world.x, shown.z) * step(world.y, shown.w);
	float height = pow(clamp(1.0 - local.y, 0.0, 1.0), 1.5);
	float gust = 1.0 - calm * (0.5 + 0.5 * sin(TIME * gust_rate * 6.2832 - world.x * 0.004 - world.y * 0.002));
	float along = UV.x / TEXTURE_PIXEL_SIZE.x;
	float phase = TIME * speed - world.x * wave - world.y * wave * 0.5;
	float shift = windy * sway * height * gust * (0.75 * sin(phase + along * ripple) + 0.25 * sin(phase * 2.3 + along * ripple * 2.0));
	if (swung > 0.5) {
		float tall = clamp(1.0 - local.y / 0.87, 0.0, 1.0);
		float beat = TIME * surge_speed - world.x * 0.011 - world.y * 0.017;
		float bend = 0.62 * sin(beat - tall * 2.6) + 0.26 * sin(beat * 1.73 + 1.1 - tall * 4.1) + 0.16 * sin(beat * 0.41 + 2.0);
		shift = surge * pow(tall, 1.25) * bend;
	}
	// A mirrored picture runs right to left: move it the same way on screen.
	float facing = dFdx(UV.x) < 0.0 ? -1.0 : 1.0;
	vec2 uv = UV - vec2(facing * shift * TEXTURE_PIXEL_SIZE.x, 0.0);
	// Never into the picture beside it in the atlas.
	float swayed = local.x - facing * shift * TEXTURE_PIXEL_SIZE.x * grid.x;
	vec4 colour = texture(TEXTURE, uv);
	colour.a *= within * step(0.0, swayed) * step(swayed, 1.0);
	colour.rgb *= mix(vec3(1.0), light, windy) * brightness;
	if (moves > 0.15 && moves < 0.35) {
		vec2 cell = floor(UV * grid);
		vec4 rising = steam(local, int(cell.y * grid.x + cell.x + 0.5) * 5, stands);
		rising.a *= within;
		float cover = rising.a + colour.a * (1.0 - rising.a);
		colour = vec4(mix(colour.rgb, rising.rgb, cover > 0.0 ? rising.a / cover : 0.0), cover);
	}
	COLOR = colour;
}

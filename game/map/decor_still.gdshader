shader_type canvas_item;
// Map decorations without wind (DecorLayer.set_wind(false)): drawn as they are, at their terrain's brightness
// (the draw colour's green, as in decor_wind.gdshader); the colour does not tint the picture.

uniform vec4 shown = vec4(-1e6, -1e6, 1e6, 1e6);
varying float brightness;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	brightness = COLOR.g;
}

void fragment() {
	vec4 colour = texture(TEXTURE, UV);
	float within = step(shown.x, world.x) * step(shown.y, world.y) * step(world.x, shown.z) * step(world.y, shown.w);
	COLOR = vec4(colour.rgb * brightness, colour.a * within);
}

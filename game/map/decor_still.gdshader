shader_type canvas_item;
// Map decorations without wind (DecorLayer.set_wind(false)): drawn as they are, at their terrain's brightness
// (the draw colour's green, as in decor_wind.gdshader); the colour does not tint the picture.

varying float brightness;

void vertex() {
	brightness = COLOR.g;
}

void fragment() {
	vec4 colour = texture(TEXTURE, UV);
	COLOR = vec4(colour.rgb * brightness, colour.a);
}

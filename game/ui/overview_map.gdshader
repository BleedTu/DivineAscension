shader_type canvas_item;
// The land of a world in one small picture ([OverviewMap]): the colour of each tile's terrain where the player has been, night elsewhere.

// The number of each tile's terrain, one texel a tile, and the colour of each number.
uniform sampler2D tiles : filter_nearest;
uniform sampler2D colors : filter_nearest;
// 1 where the player has been; used only while there is a fog.
uniform sampler2D known : filter_nearest;
uniform bool fogged = false;
uniform vec4 night : source_color = vec4(0.05, 0.05, 0.07, 1.0);

vec3 tile_color(vec2 at) {
	int index = int(round(texture(tiles, at).r * 255.0));
	vec3 land = texelFetch(colors, ivec2(index, 0), 0).rgb;
	return fogged ? mix(night.rgb, land, step(0.5, texture(known, at).r)) : land;
}

void fragment() {
	// Four looks a pixel: a big map has more tiles than the picture has pixels.
	vec2 off = 0.25 * fwidth(UV);
	COLOR = vec4((tile_color(UV + off) + tile_color(UV - off) + tile_color(UV + vec2(off.x, -off.y)) + tile_color(UV + vec2(-off.x, off.y))) * 0.25, 1.0);
}

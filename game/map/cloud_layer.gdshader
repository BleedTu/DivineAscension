shader_type canvas_item;
// The clouds of a cloud world, drawn soft-edged and billowing over the world far below ([CloudLayer]). The mask
// holds the cloud on each tile (red: lasting cloud, green: drifting cloud); between the clouds the sky's haze
// veils the world below, and every cloud casts a shadow down onto it.

uniform sampler2D mask : filter_linear;
// The mask before the clouds last drifted, and how far the change has come (0: before, 1: now).
uniform sampler2D mask_before : filter_linear;
uniform float change = 1.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec2 map_size = vec2(2560.0, 1792.0);
uniform float tile = 64.0;
uniform vec4 haze_color : source_color = vec4(0.74, 0.85, 0.95, 0.38);
uniform vec4 cloud_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 shade_color : source_color = vec4(0.6, 0.68, 0.82, 1.0);

varying vec2 spot;

void vertex() {
	spot = VERTEX;
}

// Lasting and drifting cloud at map pixel px.
vec2 cover(vec2 px) {
	vec2 uv = px / map_size;
	return mix(texture(mask_before, uv).rg, texture(mask, uv).rg, change);
}

float thickness(vec2 px) {
	vec2 c = cover(px);
	return max(c.r, c.g * 0.92);
}

void fragment() {
	float slow = TIME * 0.005;
	float broad = texture(noise, spot / (tile * 4.0) + vec2(slow, slow * 0.4)).r;
	float other = texture(noise, spot.yx / (tile * 3.3) - vec2(slow * 0.8, -slow * 0.5)).r;
	float puffs = texture(noise, spot / (tile * 1.4) - vec2(slow * 1.6, -slow * 0.6)).r;
	// The edge wanders with the noise, so clouds are rounded and lumpy and never follow the tiles.
	vec2 wobble = (vec2(broad, other) - 0.5) * tile * 0.6;
	vec2 c = cover(spot + wobble);
	float thick = max(c.r, c.g * 0.92);
	// A little below one half, so each cloud covers its tiles and reaches a little past them.
	float edge = 0.38 + (puffs - 0.5) * 0.16;
	float alpha = smoothstep(edge - 0.1, edge + 0.12, thick);
	// Lit from above: bright tops, soft blue-grey undersides where the cloud ends just below, and gentle
	// shading in the puffs.
	float under = 1.0 - smoothstep(0.2, 0.9, thickness(spot + wobble + vec2(tile * 0.12, tile * 0.5)));
	float rim = 1.0 - smoothstep(0.45, 0.95, thick);
	vec3 cloud = mix(cloud_color.rgb, shade_color.rgb, clamp(under * 0.7 + rim * 0.2 + (0.55 - puffs) * 0.3 + (0.5 - broad) * 0.2, 0.0, 1.0));
	// Drifting cloud is thinner and a little greyer.
	float drifting = c.g / max(c.r + c.g, 0.001);
	cloud = mix(cloud, cloud * vec3(0.93, 0.95, 0.98), drifting);
	alpha *= mix(1.0, 0.9, drifting);
	// Below the clouds: the haze, darker where a cloud's shadow falls (down and to the right).
	float shadow = smoothstep(0.25, 0.85, thickness(spot + wobble - vec2(0.4, 0.7) * tile)) * 0.6;
	vec3 below = haze_color.rgb * (1.0 - shadow * 0.75);
	float below_alpha = haze_color.a + shadow * (1.0 - haze_color.a) * 0.6;
	COLOR = vec4(mix(below, cloud, alpha), mix(below_alpha, 1.0, alpha));
}

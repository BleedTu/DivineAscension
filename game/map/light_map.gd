class_name LightMap
extends RefCounted
## The light falling on a world's map from glowing terrain (lava) and lit sites (towns, gates), as a small
## picture [constant DETAIL] pixels a tile that [WorldLight]'s light pass reads smoothly scaled.

## Pixels per tile.
const DETAIL: int = 4
## How far a lit site's light reaches, in tiles from its middle.
const REACH: float = 2.6


## The light map of world [param world]: [constant DETAIL] pixels a tile, each the light falling there
## (premultiplied by strength). Glowing terrain lights its tiles and a little around them; a lit site lights a
## circle [constant REACH] tiles wide that fades out.
static func of(content: ContentDB, state: GameState, world: int) -> Image:
	var map: WorldMap = state.worlds[world]
	var light: Image = Image.create_empty(map.width * DETAIL, map.height * DETAIL, false, Image.FORMAT_RGBAH)
	light.fill(Color(0, 0, 0, 1))
	var lit: bool = false
	for y: int in map.height:
		for x: int in map.width:
			var terrain: TerrainDef = content.get_terrain(map.terrain_at(Vector2i(x, y)))
			if terrain == null or terrain.glow.a <= 0.0:
				continue
			lit = true
			light.fill_rect(Rect2i(x * DETAIL, y * DETAIL, DETAIL, DETAIL),
				Color(terrain.glow.r * terrain.glow.a, terrain.glow.g * terrain.glow.a, terrain.glow.b * terrain.glow.a))
	if lit:
		# Spread the terrain's light a little past its tiles.
		var spread: Image = light.duplicate()
		spread.resize(map.width, map.height, Image.INTERPOLATE_BILINEAR)
		spread.resize(light.get_width(), light.get_height(), Image.INTERPOLATE_BILINEAR)
		for y: int in light.get_height():
			for x: int in light.get_width():
				light.set_pixel(x, y, light.get_pixel(x, y).lerp(spread.get_pixel(x, y), 0.5) + spread.get_pixel(x, y) * 0.3)
	var reach: float = REACH * DETAIL
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		var site_def: SiteDef = content.get_site(site.def_id)
		if site.pos.world != world or site_def == null or site_def.glow.a <= 0.0:
			continue
		var centre: Vector2 = (Vector2(site.pos.cell) + Vector2(0.5, 0.5)) * DETAIL
		for y: int in range(maxi(floori(centre.y - reach), 0), mini(ceili(centre.y + reach), light.get_height())):
			for x: int in range(maxi(floori(centre.x - reach), 0), mini(ceili(centre.x + reach), light.get_width())):
				var share: float = 1.0 - Vector2(x + 0.5, y + 0.5).distance_to(centre) / reach
				if share <= 0.0:
					continue
				var strength: float = pow(share, 1.6) * site_def.glow.a
				var add: Color = Color(site_def.glow.r * strength, site_def.glow.g * strength, site_def.glow.b * strength, 0.0)
				# Alpha stays 1: only the colour carries light.
				light.set_pixel(x, y, light.get_pixel(x, y) + add)
	return light

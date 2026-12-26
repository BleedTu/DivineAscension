class_name LightMap
extends RefCounted
## The light falling on a world's map from glowing terrain (lava) and lit sites (towns, gates), as a small
## picture a few pixels a tile ([method detail_for]) that [WorldLight]'s light pass reads smoothly scaled.

## Pixels per tile ([method detail_for]: fewer on big maps).
const DETAIL: int = 4
## The widest a light map gets, in pixels: the glow spreads smoothly, so more would only cost memory.
const MAX_PIXELS: int = 512
## How far a lit site's light reaches, in tiles from its middle.
const REACH: float = 2.6


## Pixels per tile of a light map for a map [param width] tiles wide.
static func detail_for(width: int) -> int:
	return clampi(floori(float(MAX_PIXELS) / maxi(width, 1)), 1, DETAIL)


## The light map of world [param world] ([method build]).
static func of(content: ContentDB, state: GameState, world: int) -> Image:
	var map: WorldMap = state.worlds[world]
	return build(map.tiles, map.width, map.height, glows_of(content, map), glows_by_world(content, state)[world])


## Each of [param map]'s palette entries' glow, premultiplied by its strength (black: none), for [method build].
static func glows_of(content: ContentDB, map: WorldMap) -> PackedColorArray:
	var glows: PackedColorArray = PackedColorArray()
	for terrain_id: String in map.palette:
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		var glow: Color = terrain.glow if terrain != null else Color(0, 0, 0, 0)
		glows.append(Color(glow.r * glow.a, glow.g * glow.a, glow.b * glow.a, 0.0) if glow.a > 0.0 else Color(0, 0, 0, 0))
	return glows


## What [method glows_by_world] found last, and for which sites.
static var _glows_key: Array = []
static var _glows_known: Array[Array] = []


## The lit sites of each world, in id order: [tile, glow] each.
static func glows_by_world(content: ContentDB, state: GameState) -> Array[Array]:
	var key: Array = [state.get_instance_id(), content.get_instance_id(), SiteState.changes, state.sites.size()]
	if key == _glows_key:
		return _glows_known
	var found: Array[Array] = []
	for _world: int in state.worlds.size():
		var none: Array[Array] = []
		found.append(none)
	for site: SiteState in state.sites_of_kinds(content.sites_that(func(def: SiteDef) -> bool: return def.glow.a > 0.0)):
		if site.pos.world >= 0 and site.pos.world < found.size():
			found[site.pos.world].append([site.pos.cell, content.get_site(site.def_id).glow])
	_glows_key = key
	_glows_known = found
	return found


## The light map of a map of [param tiles] (palette indexes, row by row, [param width] x [param height]):
## [method detail_for] pixels a tile, each the light falling there (premultiplied by strength). Glowing terrain
## ([param glows], by palette index) lights its tiles and a little around them; a lit site ([param sites]: tile and
## glow) lights a circle [constant REACH] tiles wide that fades out. Touches nothing else, so it can be made on
## another thread.
static func build(tiles: PackedByteArray, width: int, height: int, glows: PackedColorArray, sites: Array[Array]) -> Image:
	var detail: int = detail_for(width)
	var light: Image = Image.create_empty(width * detail, height * detail, false, Image.FORMAT_RGBAH)
	light.fill(Color(0, 0, 0, 1))
	var lit: bool = false
	for index: int in width * height:
		var glow: Color = glows[tiles[index]]
		if glow.r <= 0.0 and glow.g <= 0.0 and glow.b <= 0.0:
			continue
		lit = true
		light.fill_rect(Rect2i((index % width) * detail, floori(float(index) / width) * detail, detail, detail),
			Color(glow.r, glow.g, glow.b))
	if lit:
		# Spread the terrain's light a little past its tiles.
		var spread: Image = light.duplicate()
		spread.resize(width, height, Image.INTERPOLATE_BILINEAR)
		spread.resize(light.get_width(), light.get_height(), Image.INTERPOLATE_BILINEAR)
		for y: int in light.get_height():
			for x: int in light.get_width():
				light.set_pixel(x, y, light.get_pixel(x, y).lerp(spread.get_pixel(x, y), 0.5) + spread.get_pixel(x, y) * 0.3)
	var reach: float = REACH * detail
	for lit_site: Array in sites:
		var cell: Vector2i = lit_site[0]
		var site_glow: Color = lit_site[1]
		var centre: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * detail
		for y: int in range(maxi(floori(centre.y - reach), 0), mini(ceili(centre.y + reach), light.get_height())):
			for x: int in range(maxi(floori(centre.x - reach), 0), mini(ceili(centre.x + reach), light.get_width())):
				var share: float = 1.0 - Vector2(x + 0.5, y + 0.5).distance_to(centre) / reach
				if share <= 0.0:
					continue
				var strength: float = pow(share, 1.6) * site_glow.a
				var add: Color = Color(site_glow.r * strength, site_glow.g * strength, site_glow.b * strength, 0.0)
				# Alpha stays 1: only the colour carries light.
				light.set_pixel(x, y, light.get_pixel(x, y) + add)
	return light

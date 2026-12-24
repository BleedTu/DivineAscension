class_name Yields
extends RefCounted
## How much a building with workers makes because of the ground around it (data/rules.json "ground"): the more of the 8 tiles
## around it are ground of its kind ([member SiteDef.ground]), the more. A tile with a site on it does not count, so buildings
## side by side take ground from each other. Only where people live in regions ([Population]); everything else makes 100%.


## Whether the ground around a building of kind [param def] matters.
static func matters(def: SiteDef) -> bool:
	return def != null and not def.ground.is_empty()


## How many of the 8 tiles around [param pos] are good ground for [param def]; with [param viewer], only those that player
## has explored.
static func around(state: GameState, pos: WorldPos, def: SiteDef, viewer: int = GameState.NOBODY) -> int:
	var map: WorldMap = state.worlds[pos.world]
	var count: int = 0
	for y: int in range(maxi(pos.cell.y - 1, 0), mini(pos.cell.y + 2, map.height)):
		for x: int in range(maxi(pos.cell.x - 1, 0), mini(pos.cell.x + 2, map.width)):
			var cell: Vector2i = Vector2i(x, y)
			if cell == pos.cell or not def.ground.has(map.terrain_at(cell)):
				continue
			var there: WorldPos = WorldPos.at(pos.world, cell)
			if state.site_at(there) == null and (viewer < 0 or Sight.explored(state, viewer, there)):
				count += 1
	return count


## How many percent a building of kind [param def] makes at [param pos] ([param viewer]: as far as that player knows).
static func percent(content: ContentDB, state: GameState, pos: WorldPos, def: SiteDef, viewer: int = GameState.NOBODY) -> int:
	if not matters(def) or Population.region_at(state, pos) == null:
		return 100
	return content.ground_least + content.ground_each * around(state, pos, def, viewer)


## The sites around [param pos] that make less once something is built there, since they lose that tile's ground.
static func losers(content: ContentDB, state: GameState, pos: WorldPos) -> Array[SiteState]:
	var found: Array[SiteState] = []
	if Population.region_at(state, pos) == null or state.site_at(pos) != null:
		return found
	var terrain: String = state.worlds[pos.world].terrain_at(pos.cell)
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			var site: SiteState = state.site_at(WorldPos.at(pos.world, pos.cell + Vector2i(x, y)))
			if site != null and content.get_site(site.def_id) != null and content.get_site(site.def_id).ground.has(terrain):
				found.append(site)
	return found

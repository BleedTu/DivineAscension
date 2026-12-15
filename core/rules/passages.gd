class_name Passages
extends RefCounted
## Passages opened by rituals (data/rituals.json "open_way"): a linked pair of sites, like the gates made with
## the map, from the caster's tile to a random spot on another world. Anyone may walk through them afterwards.

## How far from the caster (tiles) the near end may be put when the caster's own tile already has a site.
const NEAR_RANGE: int = 3
## The far end keeps at least this many tiles from every site on its world, when there is room.
const FAR_GAP: int = 3


## Where the near end of a passage opened from [param from] goes: that tile when it has no site, otherwise
## the closest free passable tile within [constant NEAR_RANGE]; null when there is none.
static func near_end(content: ContentDB, state: GameState, from: WorldPos) -> WorldPos:
	for ring: int in NEAR_RANGE + 1:
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var pos: WorldPos = WorldPos.at(from.world, from.cell + Vector2i(dx, dy))
				if _free(content, state, pos, ring == 0):
					return pos
	return null


## Opens [param ritual]'s passage from [param from]. Returns the two new sites (near end, far end), or an
## empty list when there is no room at either end.
static func open(content: ContentDB, state: GameState, ritual: RitualDef, from: WorldPos) -> Array[SiteState]:
	var made: Array[SiteState] = []
	var near: WorldPos = near_end(content, state, from)
	var world: int = state.world_index_of(ritual.world)
	var far: WorldPos = _far_end(content, state, world)
	var def: SiteDef = content.get_site(ritual.site)
	if near == null or far == null or def == null:
		return made
	var a: SiteState = SiteState.create(state.new_id(), def, near)
	var b: SiteState = SiteState.create(state.new_id(), def, far)
	a.link = b.pos.duplicate_pos()
	b.link = a.pos.duplicate_pos()
	state.sites[a.id] = a
	state.sites[b.id] = b
	made.append(a)
	made.append(b)
	return made


## A random free tile on [param world]: away from every site when possible, otherwise any free tile.
static func _far_end(content: ContentDB, state: GameState, world: int) -> WorldPos:
	if world < 0:
		return null
	var map: WorldMap = state.worlds[world]
	var spaced: Array[Vector2i] = []
	var any: Array[Vector2i] = []
	for y: int in map.height:
		for x: int in map.width:
			var pos: WorldPos = WorldPos.at(world, Vector2i(x, y))
			if not _free(content, state, pos, false):
				continue
			any.append(pos.cell)
			if _clear_of_sites(state, pos):
				spaced.append(pos.cell)
	var cells: Array[Vector2i] = spaced if not spaced.is_empty() else any
	if cells.is_empty():
		return null
	return WorldPos.at(world, cells[state.rng.range_int(0, cells.size() - 1)])


## Passable, inside the map, no site, and no army (unless [param armies_allowed]).
static func _free(content: ContentDB, state: GameState, pos: WorldPos, armies_allowed: bool) -> bool:
	var map: WorldMap = state.worlds[pos.world]
	if not map.in_bounds(pos.cell) or state.site_at(pos) != null:
		return false
	var terrain: TerrainDef = content.get_terrain(map.terrain_at(pos.cell))
	if terrain == null or not terrain.passable:
		return false
	return armies_allowed or state.armies_at(pos).is_empty()


static func _clear_of_sites(state: GameState, pos: WorldPos) -> bool:
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.pos.world != pos.world:
			continue
		var gap: Vector2i = (site.pos.cell - pos.cell).abs()
		if maxi(gap.x, gap.y) < FAR_GAP:
			return false
	return true

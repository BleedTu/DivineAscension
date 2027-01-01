class_name Bearings
extends RefCounted
## Where to look on a world, so that nobody loses their bearings when they change to another one ([method landing]), and where the player has
## somebody or something ([method own_places]).

## Land counts as known near a tile when some within so many tiles of it is explored.
const NEAR: int = 5
const NOWHERE: Vector2i = Vector2i(-1, -1)


## Where the current player has armies and sites on world [param world]: the armies with a commander first.
static func own_places(state: GameState, world: int) -> Array[WorldPos]:
	var me: int = state.current().id
	var found: Array[WorldPos] = []
	for army: ArmyState in state.armies_of(me):
		if army.pos.world == world:
			found.append(army.pos)
	for site: SiteState in state.sites_of(me):
		if site.pos.world == world:
			found.append(site.pos)
	for army: ArmyState in state.armies_of(me, true):
		if army.pos.world == world and army.leaderless():
			found.append(army.pos)
	return found


## The one of [param places] nearest to [param cell]; null for none.
static func nearest(places: Array[WorldPos], cell: Vector2i) -> WorldPos:
	var best: WorldPos = null
	for place: WorldPos in places:
		if best == null or gap(place.cell, cell) < gap(best.cell, cell):
			best = place
	return best


## Whether worlds [param a] and [param b] lie above one another, so that a tile of one is over the same tile of the other.
static func stacked(content: ContentDB, state: GameState, a: int, b: int) -> bool:
	if a == b or a < 0 or b < 0 or a >= state.worlds.size() or b >= state.worlds.size() \
			or state.worlds[a].width != state.worlds[b].width or state.worlds[a].height != state.worlds[b].height:
		return false
	return _root(content, state, a) == _root(content, state, b)


## The world that [param world] lies above or beneath, or [param world] itself.
static func _root(content: ContentDB, state: GameState, world: int) -> int:
	if state.worlds[world].above >= 0:
		return _root(content, state, state.worlds[world].above)
	var def: WorldDef = content.get_world(state.worlds[world].def_id)
	var parent: int = state.world_index_of(def.subworld_of) if def != null and not def.subworld_of.is_empty() else -1
	return parent if parent >= 0 and parent != world else world


## The tile to look at on world [param world] when the player comes from tile [param cell] of world [param from]; [param last]: where they looked there
## before ([constant NOWHERE]: never). In this order:
## - straight above or beneath, when the worlds lie above one another and the land there is known;
## - where they looked last;
## - the nearest of their armies and sites;
## - the nearest land they know;
## - the middle of a world nobody of theirs has ever seen.
static func landing(content: ContentDB, state: GameState, world: int, from: int, cell: Vector2i, last: Vector2i) -> Vector2i:
	var map: WorldMap = state.worlds[world]
	var mask: PackedByteArray = Sight.explored_mask(state, state.current().id, world) if Sight.fogged(state, state.current().id) else PackedByteArray()
	if stacked(content, state, world, from) and _known_near(map, mask, cell):
		return cell
	if last != NOWHERE and _known_near(map, mask, last):
		return last
	# Where they come from tells which end of the other world is meant, whatever its size.
	var origin: WorldMap = state.worlds[from] if from >= 0 and from < state.worlds.size() else map
	var meant: Vector2i = Vector2i(Vector2(cell) * Vector2(map.width, map.height) / Vector2(origin.width, origin.height)) if cell != NOWHERE \
		else Vector2i(map.width >> 1, map.height >> 1)
	var own: WorldPos = nearest(own_places(state, world), meant)
	if own != null:
		return own.cell
	if mask.is_empty():
		return meant
	var best: Vector2i = NOWHERE
	for tile: int in mask.size():
		if mask[tile] != 0:
			var known: Vector2i = Vector2i(tile % map.width, floori(tile / float(map.width)))
			if best == NOWHERE or gap(known, meant) < gap(best, meant):
				best = known
	return best if best != NOWHERE else Vector2i(map.width >> 1, map.height >> 1)


## Whether any tile within [constant NEAR] of [param cell] is explored; an empty [param mask]: all are.
static func _known_near(map: WorldMap, mask: PackedByteArray, cell: Vector2i) -> bool:
	if not map.in_bounds(cell):
		return false
	if mask.is_empty():
		return true
	for y: int in range(maxi(cell.y - NEAR, 0), mini(cell.y + NEAR + 1, map.height)):
		for x: int in range(maxi(cell.x - NEAR, 0), mini(cell.x + NEAR + 1, map.width)):
			if mask[y * map.width + x] != 0:
				return true
	return false


static func gap(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

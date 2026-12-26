class_name SeaLife
extends RefCounted
## Keeps the seas full of life: the [Director] brings new groups of the animals that live there ([member BandDef.animals]), never where a
## player would notice it. Only while [member GameState.roaming] is on.
##
## - Limit: [member ContentDB.wildlife_sea] groups on a map of the world's base size, and each kind has its own. Nests, burrows and NPC
##   factions do not count.
## - Chance: [member ContentDB.sea_chance] percent a month in an empty sea, less the fuller it is, none in a full one.
## - Place: rather in the biomes rich in life ([member ContentDB.sea_life]), on the ground the animal lives on, out of every human player's sight and at least [member ContentDB.sea_away] tiles from their
##   armies and sites.
## - Quiet grounds: where a player killed something beneath the sea nothing new appears within [member ContentDB.sea_quiet_tiles] tiles for
##   [member ContentDB.sea_quiet_months] months, so clearing a place is worth it ([method remember]).
## - The Director: a player with something beneath the sea who was left in peace too long more likely gets a hunter
##   [member ContentDB.sea_hunter_near] tiles away; while any player is under pressure only peaceful animals come.

## Tiles looked at for a place where a group appears.
const TRIES: int = 120


## A new group may appear in each sea.
static func month_passed(content: ContentDB, state: GameState, world: int) -> void:
	var most: int = Bands._most(content, state, world, content.wildlife_sea)
	var living: int = living_in(content, state, world)
	if living >= most or state.rng.range_int(1, 1000) > chance_of(content, living, most):
		return
	var peaceful: bool = false
	var bored: Array[PlayerState] = []
	for player: PlayerState in state.players:
		var memory: DirectorState = Director.memory_of(state, player.id)
		if memory == null:
			continue
		peaceful = peaceful or memory.breather > 0 or memory.pressure * 2 >= content.director.peak
		if Director.too_calm(content, state, player.id):
			bored.append(player)
	if not peaceful:
		for player: PlayerState in bored:
			if state.rng.range_int(1, 100) <= content.sea_hunter_chance and _send_hunter(content, state, world, player):
				return
	appear(content, state, world, peaceful)


## The groups that live in the sea when a game begins.
static func populate(content: ContentDB, state: GameState, world: int) -> void:
	for _group: int in Bands._most(content, state, world, content.wildlife_sea_first):
		appear(content, state, world)


## How likely a new group is this month with [param living] of [param most] there, in tenths of a percent.
static func chance_of(content: ContentDB, living: int, most: int) -> int:
	return maxi(roundi(content.sea_chance * 10.0 * (most - living) / maxi(most, 1)), 0)


## How many groups of animals roam [param world].
static func living_in(content: ContentDB, state: GameState, world: int) -> int:
	var count: int = 0
	for army: ArmyState in state.roaming_armies():
		count += 1 if army.pos.world == world and Bands.is_animals(content, army) else 0
	return count


## A group on some free tile of [param world] where nobody notices it; with [param peaceful] only of those that hunt nobody. Null when no such
## tile was found.
static func appear(content: ContentDB, state: GameState, world: int, peaceful: bool = false) -> ArmyState:
	var map: WorldMap = state.worlds[world]
	return _place(content, state, world, Rect2i(0, 0, map.width, map.height), WorldPos.at(world, Vector2i.ZERO), 0,
		func(def: BandDef) -> bool: return def.animals.weight > 0 and (not peaceful or def.hunts == null))


## A hunter not far from something [param player] has in [param world]. False when they have nothing there, or no place was found.
static func _send_hunter(content: ContentDB, state: GameState, world: int, player: PlayerState) -> bool:
	var spots: Array[WorldPos] = _held(state, world, player)
	if spots.is_empty():
		return false
	var around: WorldPos = spots[state.rng.range_int(0, spots.size() - 1)]
	var far: int = content.sea_hunter_near.y
	return _place(content, state, world, Rect2i(around.cell - Vector2i(far, far), Vector2i.ONE * (far * 2 + 1)), around, content.sea_hunter_near.x,
		func(def: BandDef) -> bool: return def.animals.weight > 0 and def.hunts != null and def.stray > 0) != null


## A group of one of the kinds [param band_ids] comes for the dead giant at [param pos] ([Abyss]). False when there are enough of them
## already, or no place was found.
static func drawn_to(content: ContentDB, state: GameState, pos: WorldPos, band_ids: PackedStringArray) -> bool:
	var far: int = content.abyss.draw_from.y
	return _place(content, state, pos.world, Rect2i(pos.cell - Vector2i(far, far), Vector2i.ONE * (far * 2 + 1)), pos, content.abyss.draw_from.x,
		func(def: BandDef) -> bool: return band_ids.has(def.id)) != null


## A group of a kind that [param suits] (BandDef -> bool) on a tile within [param area], at least [param least] tiles from [param from].
static func _place(content: ContentDB, state: GameState, world: int, area: Rect2i, from: WorldPos, least: int, suits: Callable) -> ArmyState:
	var map: WorldMap = state.worlds[world]
	var watching: Array[Eyes] = []
	var held: Array[WorldPos] = []
	for player: PlayerState in state.players:
		if not player.is_ai and not player.npc and not player.eliminated:
			watching.append(Eyes.of_player(content, state, player))
			held.append_array(_held(state, world, player))
	var kinds: Array[BandDef] = []
	for def: BandDef in content.bands.values():
		if def.animals != null and suits.call(def) \
				and (def.animals.most == 0 or Bands.living_of(state, world, def.id) < Bands._most(content, state, world, def.animals.most)):
			kinds.append(def)
	for _try: int in TRIES:
		var pos: WorldPos = WorldPos.at(world, Vector2i(state.rng.range_int(area.position.x, area.end.x - 1), state.rng.range_int(area.position.y, area.end.y - 1)))
		if not map.in_bounds(pos.cell) or gap(pos.cell, from.cell) < least or state.site_at(pos) != null or not state.armies_at(pos).is_empty() \
				or is_quiet(content, state, pos) \
				or held.any(func(own: WorldPos) -> bool: return gap(own.cell, pos.cell) < content.sea_away) \
				or watching.any(func(eyes: Eyes) -> bool: return eyes.sees(pos)):
			continue
		var living: Array[BandDef] = kinds.filter(func(def: BandDef) -> bool: return def.animals.terrain.has(map.terrain_at(pos.cell)))
		var total: int = 0
		for def: BandDef in living:
			total += maxi(def.animals.weight, 1)
		if total <= 0 or state.rng.range_int(1, 100) > _richness(content, map, pos.cell):
			continue
		var roll: int = state.rng.range_int(1, total)
		for def: BandDef in living:
			roll -= maxi(def.animals.weight, 1)
			if roll <= 0:
				return Bands.spawn_animals(content, state, def, pos)
	return null


## How likely the biome at [param cell] keeps a group that could live there ([member ContentDB.sea_life]).
static func _richness(content: ContentDB, map: WorldMap, cell: Vector2i) -> int:
	var sea: SeaDef = content.get_world(map.def_id).sea
	var biome: SeaDef.Biome = sea.biome_of(map.terrain_at(cell)) if sea != null else null
	return content.sea_life[biome.id] if biome != null and content.sea_life.has(biome.id) else 100


## Where [param player] has armies and sites on [param world].
static func _held(state: GameState, world: int, player: PlayerState) -> Array[WorldPos]:
	var found: Array[WorldPos] = []
	for army: ArmyState in state.armies_of(player.id, true):
		if army.pos.world == world:
			found.append(army.pos)
	for site: SiteState in state.sites_of(player.id):
		if site.pos.world == world:
			found.append(site.pos)
	return found


## Notes where players killed independents beneath the sea this month ([param events]), and forgets what is long ago.
static func remember(content: ContentDB, state: GameState, events: Array[GameEvent]) -> void:
	for at: Vector3i in state.quiet_grounds.keys():
		if state.quiet_grounds[at] <= state.turn:
			state.quiet_grounds.erase(at)
	for event: GameEvent in events:
		if event.type != GameEvent.BATTLE:
			continue
		var pos: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
		if state.worlds[pos.world].above < 0:
			continue
		var owners: Array[int] = [Director._owner_on(event.data, Battle.ATTACKER), Director._owner_on(event.data, Battle.DEFENDER)]
		var wild: int = owners.find(GameState.NEUTRAL)
		if wild < 0 or owners[1 - wild] < 0 or state.players[owners[1 - wild]].npc:
			continue
		var dead: Dictionary[int, bool] = {}
		for unit_id: Variant in DictRead.get_array(event.data, "dead"):
			dead[roundi(DictRead.to_float(unit_id))] = true
		for unit: Dictionary in DictRead.get_dict_array(event.data, "units"):
			if DictRead.get_int(unit, "side") == wild and dead.has(DictRead.get_int(unit, "uid")):
				state.quiet_grounds[Pathfinder.node(pos)] = state.turn + content.sea_quiet_months
				break


## Whether something was killed near [param pos] not long ago.
static func is_quiet(content: ContentDB, state: GameState, pos: WorldPos) -> bool:
	for at: Vector3i in state.quiet_grounds:
		if at.z == pos.world and state.quiet_grounds[at] > state.turn and gap(Vector2i(at.x, at.y), pos.cell) <= content.sea_quiet_tiles:
			return true
	return false


static func gap(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

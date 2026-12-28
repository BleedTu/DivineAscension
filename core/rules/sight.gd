class_name Sight
extends RefCounted
## The fog of war ([member GameState.fog]): what each human player has explored and what they see now.
##
## - Their armies see [member ContentDB.sight_army] tiles around them, their sites [member ContentDB.sight_site].
##   An army also explores everything it passes on the way, and one standing on a gate sees through it: the other end
##   and the tiles beside it ([constant THROUGH_GATE]).
## - Tiles never seen are unexplored: nothing is known of them. Tiles seen before stay explored: their land and the
##   sites on them are remembered, each site with the owner it had when last seen, but armies there are not seen.
## - An army a player cannot see does not block the way shown to them ([Stealth]): walking into one stops the army.
## - A ritual shows a whole region for a while through the dreams of the people there ([method dream_of]).
## - AI players and NPC factions play without fog.
##
## What is explored is part of the game's state ([member PlayerState.explored]) and kept even while the fog is off;
## what is in sight is worked out when asked and kept until an army or a site changes.

## A site on explored land the player has never seen ([method known_owner]).
const UNKNOWN: int = -99
## How far an army standing on a gate sees around the other end.
const THROUGH_GATE: int = 1
## The value of an explored (or seen) tile in the masks, so they are pictures as they are ([FogLayer]).
const MARK: int = 255


## Whether the fog hides anything from player [param viewer].
static func fogged(state: GameState, viewer: int) -> bool:
	return state.fog and _explores(state, viewer)


static func _explores(state: GameState, viewer: int) -> bool:
	return viewer >= 0 and viewer < state.players.size() and not state.players[viewer].is_ai and not state.players[viewer].npc


## Whether player [param viewer] sees what is on [param pos] now.
static func sees(content: ContentDB, state: GameState, viewer: int, pos: WorldPos) -> bool:
	if not fogged(state, viewer):
		return true
	_look_around(content, state, state.players[viewer])
	return state.players[viewer].in_sight[pos.world][_index(state, pos)] != 0


## Whether player [param viewer] knows the land at [param pos].
static func explored(state: GameState, viewer: int, pos: WorldPos) -> bool:
	if not fogged(state, viewer):
		return true
	_fit(state, state.players[viewer].explored)
	return state.players[viewer].explored[pos.world][_index(state, pos)] != 0


## The owner player [param viewer] believes [param site] has: its owner while in sight, the one it had when last
## seen otherwise, [constant UNKNOWN] when they do not know of it.
static func known_owner(content: ContentDB, state: GameState, viewer: int, site: SiteState) -> int:
	if site.unseen_by(viewer):
		return UNKNOWN
	if sees(content, state, viewer, site.pos):
		return site.owner
	var known: Dictionary[int, int] = state.players[viewer].known_sites
	return known[site.id] if known.has(site.id) else UNKNOWN


## The tiles of world [param world] in sight of player [param viewer], row by row ([constant MARK] or 0).
static func seen_mask(content: ContentDB, state: GameState, viewer: int, world: int) -> PackedByteArray:
	_look_around(content, state, state.players[viewer])
	return state.players[viewer].in_sight[world]


## The explored tiles of world [param world], row by row ([constant MARK] or 0).
static func explored_mask(state: GameState, viewer: int, world: int) -> PackedByteArray:
	_fit(state, state.players[viewer].explored)
	return state.players[viewer].explored[world]


## Every human player explores what they see now, and what their armies passed in [param events].
static func explore_all(content: ContentDB, state: GameState, events: Array[GameEvent] = []) -> void:
	for player: PlayerState in state.players:
		explore(content, state, player.id, events)


## Player [param viewer] explores what they see now, and what their armies passed in [param events].
static func explore(content: ContentDB, state: GameState, viewer: int, events: Array[GameEvent] = []) -> void:
	if not _explores(state, viewer):
		return
	var player: PlayerState = state.players[viewer]
	var spots: Array[Vector4i] = _spots(content, state, player)
	for event: GameEvent in events:
		if event.type != GameEvent.ARMY_MOVED:
			continue
		var army: ArmyState = state.get_army(DictRead.get_int(event.data, "army", -1))
		if army == null or army.owner != viewer:
			continue
		for step: Variant in DictRead.get_array(event.data, "path"):
			var place: Array = step if step is Array else []
			if place.size() >= 3:
				spots.append(Vector4i(roundi(DictRead.to_float(place[0])), roundi(DictRead.to_float(place[1])),
					roundi(DictRead.to_float(place[2])), Depths.sight_of(content, state, army) if roundi(DictRead.to_float(place[2])) == army.pos.world else content.sight_army))
	_fit(state, player.explored)
	_mark(state, player.explored, spots)
	_mark_dreams(state, player, player.explored)
	for dream: Vector3i in player.dreams:
		for site: SiteState in state.sites_on(dream.x):
			if state.worlds[dream.x].regions.region_at(site.pos.cell) == dream.y and not site.unseen_by(viewer):
				player.known_sites[site.id] = site.owner
	for spot: Vector4i in spots:
		for y: int in range(spot.y - spot.w, spot.y + spot.w + 1):
			var half: int = _half_width(spot.w, y - spot.y)
			for x: int in range(spot.x - half, spot.x + half + 1):
				var site: SiteState = state.site_at(WorldPos.at(spot.z, Vector2i(x, y)))
				if site != null and not site.unseen_by(viewer):
					player.known_sites[site.id] = site.owner


## [param player] learns what lies up to [param far] tiles around [param pos], and who holds it, as it is now.
static func reveal(state: GameState, player: PlayerState, pos: WorldPos, far: int) -> void:
	_fit(state, player.explored)
	_mark(state, player.explored, [Vector4i(pos.cell.x, pos.cell.y, pos.world, far)] as Array[Vector4i])
	for y: int in range(pos.cell.y - far, pos.cell.y + far + 1):
		var half: int = _half_width(far, y - pos.cell.y)
		for x: int in range(pos.cell.x - half, pos.cell.x + half + 1):
			var site: SiteState = state.site_at(WorldPos.at(pos.world, Vector2i(x, y)))
			if site != null and not site.unseen_by(player.id):
				player.known_sites[site.id] = site.owner


# --- Dreams ---

## Why player [param viewer] cannot see the region around [param pos] in a dream; "" when they can.
static func dream_refusal(content: ContentDB, state: GameState, viewer: int, pos: WorldPos) -> String:
	if pos == null or pos.world < 0 or pos.world >= state.worlds.size() or not state.worlds[pos.world].in_bounds(pos.cell):
		return Lang.t("Choose a region.")
	var region: RegionMap.Region = Population.region_at(state, pos)
	if region == null:
		return Lang.t("Nobody sleeps there.")
	var number: int = state.worlds[pos.world].regions.region_at(pos.cell)
	if region.free_people() + Population.workers_in(content, state, pos.world, number) == 0:
		return Lang.t("Nobody sleeps there.")
	if state.players[viewer].dreams.any(func(dream: Vector3i) -> bool: return dream.x == pos.world and dream.y == number):
		return Lang.t("You see that region already.")
	return ""


## [param player] sees the whole region around [param pos] until the next month ends.
static func dream_of(state: GameState, player: PlayerState, pos: WorldPos) -> void:
	player.dreams.append(Vector3i(pos.world, state.worlds[pos.world].regions.region_at(pos.cell), state.turn + 1))
	ArmyState.moves += 1


## A new month: dreams that are over are forgotten.
static func wake(state: GameState) -> void:
	for player: PlayerState in state.players:
		if player.dreams.any(func(dream: Vector3i) -> bool: return dream.z < state.turn):
			player.dreams = player.dreams.filter(func(dream: Vector3i) -> bool: return dream.z >= state.turn)
			ArmyState.moves += 1


## Marks the regions [param player] dreams of in [param masks].
static func _mark_dreams(state: GameState, player: PlayerState, masks: Array[PackedByteArray]) -> void:
	for dream: Vector3i in player.dreams:
		var tiles: PackedInt32Array = state.worlds[dream.x].regions.tiles
		var mask: PackedByteArray = masks[dream.x]
		var from: int = tiles.find(dream.y)
		while from >= 0:
			mask[from] = MARK
			from = tiles.find(dream.y, from + 1)
		masks[dream.x] = mask


## Works out what [param player] sees, unless nothing changed since it was last asked.
static func _look_around(content: ContentDB, state: GameState, player: PlayerState) -> void:
	var key: Vector4i = Vector4i(ArmyState.moves, SiteState.changes, state.armies.size(), state.sites.size())
	if player.sight_key == key and player.in_sight.size() == state.worlds.size():
		return
	player.sight_key = key
	player.in_sight.clear()
	_fit(state, player.in_sight)
	_mark(state, player.in_sight, _spots(content, state, player))
	_mark_dreams(state, player, player.in_sight)


## Where [param player]'s armies and sites look from: x, y, world, and how far.
static func _spots(content: ContentDB, state: GameState, player: PlayerState) -> Array[Vector4i]:
	var spots: Array[Vector4i] = []
	for army: ArmyState in state.armies_of(player.id, true):
		spots.append(Vector4i(army.pos.cell.x, army.pos.cell.y, army.pos.world, Depths.sight_of(content, state, army)))
		var gate: SiteState = state.site_at(army.pos)
		if gate != null and gate.link != null:
			spots.append(Vector4i(gate.link.cell.x, gate.link.cell.y, gate.link.world, THROUGH_GATE))
	for site: SiteState in state.sites_of(player.id):
		var far: int = far_of(content, site.def_id) if Garrisons.mans(content, state, site) else content.sight_site
		# Beneath the sea nobody looks farther than the light reaches.
		var biome: SeaDef.Biome = Depths.biome_at(content, state, site.pos)
		far = mini(far, biome.sight) if biome != null else far
		spots.append(Vector4i(site.pos.cell.x, site.pos.cell.y, site.pos.world, far))
	return spots


## How many tiles around it a site of kind [param site_id] sees (one that needs soldiers: with them, [Garrisons]).
static func far_of(content: ContentDB, site_id: String) -> int:
	var far: int = content.sight_site
	for site_trait: SiteTraitDef in content.traits_of_site(site_id):
		far = maxi(far, site_trait.sight)
	return far


## Whether something that sees [param radius] tiles sees the one [param away] from it.
static func reaches(radius: int, away: Vector2i) -> bool:
	return absi(away.y) <= radius and absi(away.x) <= _half_width(radius, away.y)


## Marks the round patch of tiles around each of [param spots] in [param masks].
static func _mark(state: GameState, masks: Array[PackedByteArray], spots: Array[Vector4i]) -> void:
	for world: int in state.worlds.size():
		var map: WorldMap = state.worlds[world]
		var mask: PackedByteArray = masks[world]
		for spot: Vector4i in spots:
			if spot.z != world:
				continue
			for y: int in range(maxi(spot.y - spot.w, 0), mini(spot.y + spot.w + 1, map.height)):
				var half: int = _half_width(spot.w, y - spot.y)
				for x: int in range(maxi(spot.x - half, 0), mini(spot.x + half + 1, map.width)):
					mask[y * map.width + x] = MARK
		masks[world] = mask


## How far a round patch of radius [param radius] reaches left and right [param rows] rows from its middle.
static func _half_width(radius: int, rows: int) -> int:
	return floori(sqrt(float(radius * radius + radius - rows * rows)))


## One mask per world, each as big as its map (a mask of another size is no use: it starts empty again).
static func _fit(state: GameState, masks: Array[PackedByteArray]) -> void:
	if masks.size() != state.worlds.size():
		masks.resize(state.worlds.size())
	for world: int in state.worlds.size():
		var size: int = state.worlds[world].tiles.size()
		if masks[world].size() != size:
			var empty: PackedByteArray = PackedByteArray()
			empty.resize(size)
			masks[world] = empty


static func _index(state: GameState, pos: WorldPos) -> int:
	return pos.cell.y * state.worlds[pos.world].width + pos.cell.x

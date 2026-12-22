class_name RegionControl
extends RefCounted
## Each player's control of the regions of a world ([RegionMap]), 0 to 100, and what it brings: the share of its
## sites' income that reaches them ([method goods_of]). All numbers are in data/regions.json.
##
## Control has a goal ([method goal]), made up of [Parts]: the sites held, the centre, a seat or fort, how near the
## player's next seat or fort is, their troops there, and their enemies' troops against them. Every month it moves a
## step toward it ([method month_passed]), so land taken pays only after some months, and land left alone slips away.
##
## A trial: only while [member GameState.regions] is on. Off, or on a world without regions, everything reaches the
## owner as if there were none.

## What a player's goal for control in a region is made of.
class Parts:
	var sites: int = 0
	var centre: int = 0
	var seat: int = 0
	var near: int = 0
	var troops: int = 0
	var enemies: int = 0
	## Whether the player has a site or troops there at all; without, the goal is 0.
	var present: bool = false

	func total() -> int:
		return clampi(sites + centre + seat + near + troops - enemies, 0, 100) if present else 0


## Divides the worlds that have regions, if not done yet, and sets everyone's control to its goal.
static func start(content: ContentDB, state: GameState) -> void:
	for world: int in state.worlds.size():
		var map: WorldMap = state.worlds[world]
		if map.regions != null:
			continue
		map.regions = RegionMaker.make(content, state, world)
		if map.regions == null:
			continue
		map.regions.fit(state.players.size())
		var troops: Array[PackedInt32Array] = troops_on(state, world)
		for player: PlayerState in state.players:
			for region: int in map.regions.list.size():
				map.regions.control[player.id][region] = goal(content, state, player.id, world, region, troops).total()


## The regions of world [param world]; null while regions are off or when it has none.
static func on(state: GameState, world: int) -> RegionMap:
	return state.worlds[world].regions if state.regions and world >= 0 and world < state.worlds.size() else null


## How many percent of what [param site] pays reach [param player].
static func goods_of(content: ContentDB, state: GameState, player: int, site: SiteState) -> int:
	var map: RegionMap = on(state, site.pos.world)
	if map == null:
		return 100
	return content.regions.band_of(map.control_of(player, map.region_at(site.pos.cell))).goods


## Every player's control moves a step toward its goal. Returns an event for each region that enters another band for
## a human player.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for world: int in state.worlds.size():
		var map: RegionMap = on(state, world)
		if map == null:
			continue
		map.fit(state.players.size())
		var troops: Array[PackedInt32Array] = troops_on(state, world)
		for player: PlayerState in state.players:
			var levels: PackedInt32Array = map.control[player.id]
			for region: int in map.list.size():
				var before: int = levels[region]
				var wanted: int = goal(content, state, player.id, world, region, troops).total() if not player.eliminated else 0
				levels[region] = before + clampi(wanted - before, -content.regions.change, content.regions.change)
				var band: String = content.regions.band_of(levels[region]).id
				var old_band: String = content.regions.band_of(before).id
				if band != old_band and not player.is_ai and not player.npc:
					events.append(GameEvent.make(GameEvent.CONTROL_CHANGED, {"player": player.id, "world": world, "region": region,
						"from": old_band, "to": band, "up": levels[region] > before}))
			map.control[player.id] = levels
	return events


## What the control of [param player] in [param region] of world [param world] moves toward. [param troops]: from
## [method troops_on] (empty: troops do not count). [param with_site]: as if they held this site too.
static func goal(content: ContentDB, state: GameState, player: int, world: int, region: int, troops: Array[PackedInt32Array] = [],
		with_site: SiteState = null) -> Parts:
	var rules: RegionsDef = content.regions
	var map: RegionMap = state.worlds[world].regions
	_index(content, state, map, world)
	var parts: Parts = Parts.new()
	var held: int = map.held[player][region] if map.held.has(player) else 0
	var has_fort: bool = map.forts.has(player) and map.forts[player][region] > 0
	var has_centre: bool = map.centre_owner[region] == player
	var here: int = troops[player][region] if player < troops.size() else 0
	if with_site != null and with_site.owner != player:
		held += rules.weight_of(content.get_site(with_site.def_id))
		has_fort = has_fort or rules.forts.has(with_site.def_id)
		has_centre = has_centre or with_site.pos.cell == map.list[region].centre
	parts.present = held > 0 or has_fort or here > 0
	if not parts.present:
		return parts
	# Without a site at the centre its points count for the sites.
	var for_sites: int = rules.sites + (rules.centre if map.centre_owner[region] == RegionMap.NO_CENTRE else 0)
	parts.sites = roundi(float(for_sites * held) / maxi(map.weight[region], 1)) if held > 0 else 0
	parts.centre = rules.centre if has_centre else 0
	var home: SiteState = state.get_site(state.players[player].home_site)
	if home != null and home.owner == player and home.pos.world == world and map.region_at(home.pos.cell) == region:
		parts.seat = rules.seat
	elif has_fort:
		parts.seat = rules.fort
	var away: int = 0 if has_fort else _steps(map, player)[region]
	parts.near = maxi(rules.near - rules.per_step * away, rules.far) if away >= 0 else rules.far
	parts.troops = mini(roundi(here * rules.troop), rules.troops_most)
	var against: int = 0
	for other: int in troops.size():
		if troops[other][region] > 0 and Relations.at_war(content, state, player, other):
			against += troops[other][region]
	parts.enemies = mini(roundi(against * rules.enemy_troop), rules.enemy_troops_most)
	return parts


## Whether player [param viewer] knows who controls [param region]: in the fog of war ([Sight]) only where they have
## control themselves or see its centre.
static func known_to(content: ContentDB, state: GameState, viewer: int, world: int, region: int) -> bool:
	var map: RegionMap = state.worlds[world].regions
	return map.control_of(viewer, region) > 0 or Sight.sees(content, state, viewer, WorldPos.at(world, map.list[region].centre))


## The players with any control of [param region], as far as player [param viewer] knows, the strongest first.
static func strongest(content: ContentDB, state: GameState, viewer: int, world: int, region: int) -> Array[int]:
	var found: Array[int] = []
	if not known_to(content, state, viewer, world, region):
		return found
	var map: RegionMap = state.worlds[world].regions
	for player: int in map.control.size():
		if map.control[player][region] > 0:
			found.append(player)
	found.sort_custom(func(a: int, b: int) -> bool:
		return map.control[a][region] > map.control[b][region] or (map.control[a][region] == map.control[b][region] and a < b))
	return found


## How many units each player has in each region of world [param world], by player id, then region.
static func troops_on(state: GameState, world: int) -> Array[PackedInt32Array]:
	var map: RegionMap = state.worlds[world].regions
	var troops: Array[PackedInt32Array] = []
	for _player: PlayerState in state.players:
		var none: PackedInt32Array = PackedInt32Array()
		none.resize(map.list.size())
		troops.append(none)
	for army: ArmyState in state.armies_on(world):
		if army.owner >= 0 and army.owner < troops.size():
			troops[army.owner][map.region_at(army.pos.cell)] += army.units.size()
	return troops


## [param player]'s sites in [param region] of world [param world].
static func sites_of(content: ContentDB, state: GameState, player: int, world: int, region: int) -> Array[SiteState]:
	var map: RegionMap = state.worlds[world].regions
	_index(content, state, map, world)
	var found: Array[SiteState] = []
	for site: SiteState in map.sites_in[region]:
		if site.owner == player:
			found.append(site)
	return found


## Works out who holds what in each region, unless no site changed since.
static func _index(content: ContentDB, state: GameState, map: RegionMap, world: int) -> void:
	var key: Vector2i = Vector2i(SiteState.changes, state.sites.size())
	if key == map.index_key:
		return
	map.index_key = key
	var count: int = map.list.size()
	map.sites_in.clear()
	for _region: int in count:
		map.sites_in.append([])
	map.weight = _none(count)
	map.held.clear()
	map.forts.clear()
	map.steps.clear()
	map.centre_owner = _none(count)
	map.centre_owner.fill(RegionMap.NO_CENTRE)
	for site: SiteState in state.sites_on(world):
		var region: int = map.region_at(site.pos.cell)
		var weight: int = content.regions.weight_of(content.get_site(site.def_id))
		map.sites_in[region].append(site)
		map.weight[region] += weight
		if weight > 0 and site.pos.cell == map.list[region].centre:
			map.centre_owner[region] = site.owner
		if site.owner < 0:
			continue
		if not map.held.has(site.owner):
			map.held[site.owner] = _none(count)
			map.forts[site.owner] = _none(count)
		map.held[site.owner][region] += weight
		if content.regions.forts.has(site.def_id):
			map.forts[site.owner][region] += 1


## How many regions away the nearest fort of [param player] is from each region (-1: they have none).
static func _steps(map: RegionMap, player: int) -> PackedInt32Array:
	if map.steps.has(player):
		return map.steps[player]
	if map.neighbours.is_empty():
		_find_neighbours(map)
	var steps: PackedInt32Array = _none(map.list.size())
	steps.fill(-1)
	var queue: PackedInt32Array = PackedInt32Array()
	if map.forts.has(player):
		for region: int in map.list.size():
			if map.forts[player][region] > 0:
				steps[region] = 0
				queue.append(region)
	var at: int = 0
	while at < queue.size():
		for next: int in map.neighbours[queue[at]]:
			if steps[next] < 0:
				steps[next] = steps[queue[at]] + 1
				queue.append(next)
		at += 1
	map.steps[player] = steps
	return steps


static func _find_neighbours(map: RegionMap) -> void:
	for _region: int in map.list.size():
		map.neighbours.append(PackedInt32Array())
	for tile: int in map.tiles.size():
		var here: int = map.tiles[tile]
		if tile % map.width < map.width - 1:
			_join(map, here, map.tiles[tile + 1])
		if tile + map.width < map.tiles.size():
			_join(map, here, map.tiles[tile + map.width])


static func _join(map: RegionMap, a: int, b: int) -> void:
	if a != b and not map.neighbours[a].has(b):
		map.neighbours[a].append(b)
		map.neighbours[b].append(a)


static func _none(count: int) -> PackedInt32Array:
	var none: PackedInt32Array = PackedInt32Array()
	none.resize(count)
	return none

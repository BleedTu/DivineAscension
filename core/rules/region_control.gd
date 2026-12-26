class_name RegionControl
extends RefCounted
## Who controls the tiles of a world divided into regions ([RegionMap]), and so who gets the goods made there. All
## numbers are in data/regions.json.
##
## Every player has a strength from 0 to 100 on every tile. It comes from their [Parts]: the region's main tile, their
## home and forts nearby, their armies nearby, and a site of theirs on the tile. Every month it moves a step toward
## that ([method month_passed]), so land taken pays only after some months, and land left alone slips away.
##
## Their control of a tile is their share of all strength there ([method RegionMap.share_at]). Of what a held site
## makes, every player gets their control of its tile in percent, whoever holds it; the rest is lost ([Economy]). Their
## control of a region ([method control_of]) sums this up; it decides whom the people there obey ([Population]).
##
## The world beneath the sea ([Depths]) has no regions of its own: a region goes on down there, and whoever is strong on a tile of the
## sea is as strong on the one below ([method ground_of]). Sites and armies down there bring strength to their tile like any other, and
## so the open ocean ([member RegionMap.Region.ocean]) can be controlled too. Without such a world nobody has strength there.
##
## A trial: only while [member GameState.regions] is on. Off, or on a world without regions, everything reaches the
## owner as if there were none.

## What a player's strength on a tile moves toward.
class Parts:
	## Holding the region's main tile.
	var centre: int = 0
	## Their home or a fort nearby, the strongest.
	var fort: int = 0
	var troops: int = 0
	## Holding the site on the tile.
	var held: int = 0

	func total() -> int:
		return mini(centre + fort + troops + held, 100)

# How much of its strength a source has around it, by how far it reaches: (x, y, thousandths).
static var _discs: Dictionary[int, Array] = {}


## Divides the worlds that have regions, if not done yet, and gives everyone all the strength their sites and armies
## bring.
static func start(content: ContentDB, state: GameState) -> void:
	for world: int in state.worlds.size():
		var map: WorldMap = state.worlds[world]
		if map.regions == null:
			map.regions = RegionMaker.make(content, state, world)
		if map.regions == null or not map.regions.strength.is_empty():
			continue
		map.regions.fit(state.players.size())
		for player: PlayerState in state.players:
			if not player.eliminated:
				map.regions.set_strength(player.id, _goals(content, state, map.regions, world, player.id))


## Player [param player] has their strength at once wherever they hold something: for those who got their sites after [method start].
static func settle(content: ContentDB, state: GameState, player: int) -> void:
	for world: int in state.worlds.size():
		var map: RegionMap = state.worlds[world].regions
		if map != null:
			map.fit(state.players.size())
			map.set_strength(player, _goals(content, state, map, world, player))


## The regions of world [param world]; null while regions are off or when it has none.
static func on(state: GameState, world: int) -> RegionMap:
	return state.worlds[world].regions if state.regions and world >= 0 and world < state.worlds.size() else null


## The world whose regions world [param world] belongs to: the one above for a world beneath the sea, else itself.
static func ground_of(state: GameState, world: int) -> int:
	return state.worlds[world].above if world >= 0 and world < state.worlds.size() and state.worlds[world].above >= 0 else world


## The regions the tiles of world [param world] lie in ([method ground_of]); null while regions are off or when it has none.
static func over(state: GameState, world: int) -> RegionMap:
	return on(state, ground_of(state, world))


## How many percent of what [param site] makes [param player] gets.
static func goods_of(state: GameState, player: int, site: SiteState) -> int:
	var map: RegionMap = over(state, site.pos.world)
	if map == null:
		return 100 if site.owner == player else 0
	return map.share_at(player, map.tile_of(site.pos.cell))


## The sites other players hold of whose goods [param player] gets a share.
static func tapped_by(content: ContentDB, state: GameState, player: int) -> Array[SiteState]:
	var found: Array[SiteState] = []
	for world: int in state.worlds.size():
		var map: RegionMap = on(state, world)
		if map == null:
			continue
		_index(content, state, map, world)
		for region: int in map.list.size():
			if not map.is_present(player, region):
				continue
			for site: SiteState in map.paying[region] + map.sunken[region]:
				if site.owner >= 0 and site.owner != player and map.strength_at(player, map.tile_of(site.pos.cell)) > 0:
					found.append(site)
	return found


## [param player]'s control of [param region] of world [param world], 0 to 100: their control at its paying sites,
## held or not, counted by what each pays; without such sites, over all its land.
static func control_of(content: ContentDB, state: GameState, player: int, world: int, region: int) -> int:
	world = ground_of(state, world)
	var map: RegionMap = state.worlds[world].regions
	_sum_up(content, state, map, world)
	return map.control[player][region] if player >= 0 and player < map.control.size() else 0


## Every player's strength moves a step toward what they have on each tile. Returns an event for each region that
## enters another band for a human player.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for world: int in state.worlds.size():
		var map: RegionMap = on(state, world)
		if map == null:
			continue
		map.fit(state.players.size())
		_sum_up(content, state, map, world)
		var before: Array[PackedInt32Array] = map.control
		for player: PlayerState in state.players:
			_step(content, state, map, world, player)
		_sum_up(content, state, map, world)
		for player: PlayerState in state.players:
			if player.is_ai or player.npc:
				continue
			for region: int in map.list.size():
				var level: int = map.control[player.id][region]
				var band: String = content.regions.band_of(level).id
				var old_band: String = content.regions.band_of(before[player.id][region]).id
				if band != old_band:
					events.append(GameEvent.make(GameEvent.CONTROL_CHANGED, {"player": player.id, "world": world, "region": region,
						"from": old_band, "to": band, "control": level, "up": level > before[player.id][region]}))
	return events


static func _step(content: ContentDB, state: GameState, map: RegionMap, world: int, player: PlayerState) -> void:
	var step: int = content.regions.change
	var levels: PackedByteArray = map.strength[player.id]
	var goals: PackedByteArray = PackedByteArray()
	if player.eliminated:
		goals.resize(map.tiles.size())
	else:
		goals = _goals(content, state, map, world, player.id)
	if levels == goals:
		return
	for region: int in map.list.size():
		var cells: PackedInt32Array = map.tiles_of(region)
		for tile: int in cells:
			var level: int = levels[tile]
			var goal: int = goals[tile]
			if level < goal:
				levels[tile] = mini(level + step, goal)
			elif level > goal:
				levels[tile] = maxi(level - step, goal)
	map.set_strength(player.id, levels)


## What [param player]'s strength moves toward on every tile: [method parts_at] for the whole world at once.
static func _goals(content: ContentDB, state: GameState, map: RegionMap, world: int, player: int) -> PackedByteArray:
	var rules: RegionsDef = content.regions
	_index(content, state, map, world)
	var goals: PackedByteArray = PackedByteArray()
	goals.resize(map.tiles.size())
	var size: Vector2i = Vector2i(state.worlds[world].width, state.worlds[world].height)
	var ocean: PackedByteArray = map.ocean_tiles()
	if map.has_depths:
		ocean = PackedByteArray()
		ocean.resize(goals.size())
	if map.forts.has(player):
		for site: SiteState in map.forts[player]:
			if not Garrisons.mans(content, state, site):
				continue
			var force: Vector2i = force_at(content, state, site)
			var at: Vector2i = site.pos.cell
			for spot: Vector3i in _disc(force.y):
				var x: int = at.x + spot.x
				var y: int = at.y + spot.y
				if x >= 0 and y >= 0 and x < size.x and y < size.y and ocean[y * size.x + x] == 0:
					var here: int = roundi(force.x * spot.z / 1000.0)
					if here > goals[y * size.x + x]:
						goals[y * size.x + x] = here
	for region: int in map.list.size():
		if map.centre_owner[region] == player and not map.list[region].ocean:
			for tile: int in map.tiles_of(region):
				goals[tile] = mini(goals[tile] + rules.centre, 100)
	if map.held.has(player):
		for site: SiteState in map.held[player]:
			var tile: int = map.tile_of(site.pos.cell)
			if ocean[tile] == 0:
				goals[tile] = mini(goals[tile] + rules.held, 100)
	var troops: Dictionary[int, int] = {}
	for army: ArmyState in state.armies_of(player):
		if ground_of(state, army.pos.world) != world or not _counts(content, state, map, army):
			continue
		var strength: int = _strength_of(rules, army)
		for spot: Vector3i in _disc(rules.troop_reach):
			var x: int = army.pos.cell.x + spot.x
			var y: int = army.pos.cell.y + spot.y
			if x >= 0 and y >= 0 and x < size.x and y < size.y and ocean[y * size.x + x] == 0:
				var tile: int = y * size.x + x
				troops[tile] = (troops[tile] if troops.has(tile) else 0) + roundi(strength * spot.z / 1000.0)
	for tile: int in troops:
		goals[tile] = mini(goals[tile] + mini(troops[tile], rules.troops_most), 100)
	return goals


## What [param player]'s strength on tile [param cell] of world [param world] moves toward. [param with_site]: as if
## they held this site too. [param with_troops]: their armies count.
static func parts_at(content: ContentDB, state: GameState, player: int, world: int, cell: Vector2i,
		with_site: SiteState = null, with_troops: bool = true) -> Parts:
	var rules: RegionsDef = content.regions
	world = ground_of(state, world)
	var map: RegionMap = state.worlds[world].regions
	_index(content, state, map, world)
	var parts: Parts = Parts.new()
	var region: int = map.region_at(cell)
	if map.list[region].ocean and not map.has_depths:
		return parts
	if map.centre_owner[region] == player or (with_site != null and with_site.pos.cell == map.list[region].centre):
		parts.centre = rules.centre
	if map.forts.has(player):
		for site: SiteState in map.forts[player]:
			if not Garrisons.mans(content, state, site):
				continue
			var force: Vector2i = force_at(content, state, site)
			parts.fort = maxi(parts.fort, _faded(force.x, force.y, cell - site.pos.cell))
	var gained: Vector2i = rules.force_of(with_site.def_id) if with_site != null else Vector2i.ZERO
	if gained.x > 0:
		parts.fort = maxi(parts.fort, _faded(gained.x, gained.y, cell - with_site.pos.cell))
	if with_site != null and with_site.pos.cell == cell:
		parts.held = rules.held
	elif map.held.has(player):
		for site: SiteState in map.held[player]:
			if site.pos.cell == cell:
				parts.held = rules.held
	if with_troops:
		for army: ArmyState in state.armies_of(player):
			if ground_of(state, army.pos.world) == world and _counts(content, state, map, army):
				parts.troops += _faded(_strength_of(rules, army), rules.troop_reach, cell - army.pos.cell)
		parts.troops = mini(parts.troops, rules.troops_most)
	return parts


## How many percent of a site's goods on tile [param cell] [param player] would get in time, their armies not counted,
## with what they hold and [param with_site] too. Whoever holds [param with_site] now does not count.
static func share_with(content: ContentDB, state: GameState, player: int, world: int, cell: Vector2i, with_site: SiteState = null) -> float:
	world = ground_of(state, world)
	var map: RegionMap = state.worlds[world].regions
	var mine: int = parts_at(content, state, player, world, cell, with_site, false).total()
	var tile: int = map.tile_of(cell)
	var others: int = map.total_at(tile) - map.strength_at(player, tile)
	if with_site != null and with_site.owner != player:
		others -= map.strength_at(with_site.owner, tile)
	return mine * 100.0 / maxi(mine + others, 100)


## Whether player [param viewer] knows who controls [param region]: in the fog of war ([Sight]) only where they have
## strength themselves or see its main tile.
static func known_to(content: ContentDB, state: GameState, viewer: int, world: int, region: int) -> bool:
	world = ground_of(state, world)
	var map: RegionMap = state.worlds[world].regions
	return map.is_present(viewer, region) or Sight.sees(content, state, viewer, WorldPos.at(world, map.list[region].centre))


## The players with any control of [param region], as far as player [param viewer] knows, the strongest first.
static func strongest(content: ContentDB, state: GameState, viewer: int, world: int, region: int) -> Array[int]:
	var found: Array[int] = []
	world = ground_of(state, world)
	if not known_to(content, state, viewer, world, region):
		return found
	var map: RegionMap = state.worlds[world].regions
	_sum_up(content, state, map, world)
	for player: int in map.control.size():
		if map.control[player][region] > 0:
			found.append(player)
	found.sort_custom(func(a: int, b: int) -> bool:
		return map.control[a][region] > map.control[b][region] or (map.control[a][region] == map.control[b][region] and a < b))
	return found


## The players with any control of tile [param cell], as far as player [param viewer] knows, the strongest first.
static func strongest_at(content: ContentDB, state: GameState, viewer: int, world: int, cell: Vector2i) -> Array[int]:
	var found: Array[int] = []
	var map: RegionMap = state.worlds[ground_of(state, world)].regions
	var known: bool = known_to(content, state, viewer, world, map.region_at(cell)) or Sight.sees(content, state, viewer, WorldPos.at(world, cell))
	var tile: int = map.tile_of(cell)
	for player: int in map.strength.size():
		if map.share_at(player, tile) > 0 and (known or player == viewer):
			found.append(player)
	found.sort_custom(func(a: int, b: int) -> bool:
		var of_a: int = map.strength[a][tile]
		var of_b: int = map.strength[b][tile]
		return of_a > of_b or (of_a == of_b and a < b))
	return found


## The sites of [param region] of world [param world] that pay something, whoever holds them.
static func paying_sites(content: ContentDB, state: GameState, world: int, region: int) -> Array[SiteState]:
	var map: RegionMap = state.worlds[world].regions
	_index(content, state, map, world)
	var found: Array[SiteState] = []
	found.assign(map.paying[region])
	return found


## The sites that pay something beneath the sea of [param region] of world [param world], whoever holds them.
static func sunken_sites(content: ContentDB, state: GameState, world: int, region: int) -> Array[SiteState]:
	var map: RegionMap = state.worlds[world].regions
	_index(content, state, map, world)
	var found: Array[SiteState] = []
	found.assign(map.sunken[region])
	return found


## All sites of [param region] of world [param world], those beneath its sea not counted.
static func sites_in(content: ContentDB, state: GameState, world: int, region: int) -> Array[SiteState]:
	var map: RegionMap = state.worlds[world].regions
	_index(content, state, map, world)
	var found: Array[SiteState] = []
	found.assign(map.sites[region])
	return found


## An army is a guest in a region whose main tile belongs to someone its owner is not at war with: there it brings no
## strength, so nobody lives off a friend's land by standing on it.
static func _counts(content: ContentDB, state: GameState, map: RegionMap, army: ArmyState) -> bool:
	var host: int = map.centre_owner[map.region_at(army.pos.cell)]
	return host < 0 or host == army.owner or Relations.at_war(content, state, army.owner, host)


static func _strength_of(rules: RegionsDef, army: ArmyState) -> int:
	return mini(army.units.size() * rules.troop, rules.troops_most)


## The strength [param site] gives its holder on its tile, and how many tiles it reaches (one that needs soldiers: with them,
## [Garrisons]); nothing for most.
static func force_at(content: ContentDB, state: GameState, site: SiteState) -> Vector2i:
	if site.owner >= 0 and site.owner < state.players.size() and site.id == state.players[site.owner].home_site:
		return Vector2i(content.regions.seat, content.regions.seat_reach)
	return content.regions.force_of(site.def_id)


## Whether [param force] ([method force_at]) still gives some strength [param away] tiles off.
static func reaches(force: Vector2i, away: Vector2i) -> bool:
	return _faded(force.x, force.y, away) > 0


## What is left of [param strength] [param away] tiles off, when it reaches [param reach] tiles.
static func _faded(strength: int, reach: int, away: Vector2i) -> int:
	return roundi(strength * _left(reach, away) / 1000.0)


## Thousandths of a strength left [param away] tiles off.
static func _left(reach: int, away: Vector2i) -> int:
	return maxi(roundi(1000.0 * (1.0 - Vector2(away).length() / (reach + 1.0))), 0)


static func _disc(reach: int) -> Array:
	if not _discs.has(reach):
		var spots: Array[Vector3i] = []
		for y: int in range(-reach, reach + 1):
			for x: int in range(-reach, reach + 1):
				var left: int = _left(reach, Vector2i(x, y))
				if left > 0:
					spots.append(Vector3i(x, y, left))
		_discs[reach] = spots
	return _discs[reach]


## Works out which sites pay, and who holds what, unless no site changed since.
static func _index(content: ContentDB, state: GameState, map: RegionMap, world: int) -> void:
	var key: Vector2i = Vector2i(SiteState.changes, state.sites.size())
	if key == map.index_key:
		return
	map.index_key = key
	map.sites.clear()
	map.paying.clear()
	map.worth.clear()
	map.forts.clear()
	map.held.clear()
	map.sunken.clear()
	var depths: int = Depths.beneath(state, world)
	map.has_depths = depths >= 0
	map.centre_owner.resize(map.list.size())
	map.centre_owner.fill(RegionMap.NO_CENTRE)
	for _region: int in map.list.size():
		map.sites.append([])
		map.paying.append([])
		map.worth.append(PackedFloat32Array())
		map.sunken.append([])
	for site: SiteState in state.sites_on(world):
		var region: int = map.region_at(site.pos.cell)
		map.sites[region].append(site)
		var def: SiteDef = content.get_site(site.def_id)
		if def == null:
			continue
		if site.pos.cell == map.list[region].centre and content.regions.weight_of(def) > 0:
			map.centre_owner[region] = site.owner
		if def.capturable and not def.income.is_empty():
			var worth: float = 0.0
			for resource_id: String in def.income:
				worth += def.income[resource_id] * content.resource_value(resource_id)
			map.paying[region].append(site)
			map.worth[region].append(maxf(worth, 0.01))
		if site.owner < 0:
			continue
		if not map.held.has(site.owner):
			map.held[site.owner] = []
			map.forts[site.owner] = []
		map.held[site.owner].append(site)
		if content.regions.force_of(site.def_id).x > 0:
			map.forts[site.owner].append(site)
	for site: SiteState in state.sites_on(depths):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and def.capturable and not def.income.is_empty():
			map.sunken[map.region_at(site.pos.cell)].append(site)
		if site.owner >= 0:
			if not map.held.has(site.owner):
				map.held[site.owner] = []
				map.forts[site.owner] = []
			map.held[site.owner].append(site)


## Works out everyone's control of every region, unless nothing changed since.
static func _sum_up(content: ContentDB, state: GameState, map: RegionMap, world: int) -> void:
	var key: Vector3i = Vector3i(SiteState.changes, state.sites.size(), map.version)
	if key == map.control_key:
		return
	map.control_key = key
	_index(content, state, map, world)
	var summed: Array[PackedInt32Array] = []
	for _player: int in map.strength.size():
		var none: PackedInt32Array = PackedInt32Array()
		none.resize(map.list.size())
		summed.append(none)
	var land: PackedByteArray = PackedByteArray()
	for region: int in map.list.size():
		var here: PackedInt32Array = PackedInt32Array()
		for player: int in map.strength.size():
			if map.is_present(player, region):
				here.append(player)
		if here.is_empty():
			continue
		var at: PackedInt32Array = PackedInt32Array()
		var worth: PackedFloat32Array = map.worth[region]
		for site: SiteState in map.paying[region]:
			at.append(map.tile_of(site.pos.cell))
		if map.list[region].ocean:
			# The open ocean is worth what lies beneath it.
			worth = PackedFloat32Array()
			at = PackedInt32Array()
			for site: SiteState in map.sunken[region]:
				at.append(map.tile_of(site.pos.cell))
				worth.append(1.0)
		elif at.is_empty():
			if land.is_empty():
				land = RegionMaker.land_of(content, state.worlds[world])
			worth = PackedFloat32Array()
			for tile: int in map.tiles_of(region):
				if land[tile] == 1:
					at.append(tile)
					worth.append(1.0)
		var all: float = 0.0
		var sums: PackedFloat64Array = PackedFloat64Array()
		sums.resize(here.size())
		for index: int in at.size():
			all += worth[index]
			var together: int = 0
			for player: int in here:
				together += map.strength[player][at[index]]
			if together == 0:
				continue
			for slot: int in here.size():
				sums[slot] += worth[index] * map.strength[here[slot]][at[index]] / maxi(together, 100)
		for slot: int in here.size():
			summed[here[slot]][region] = roundi(100.0 * sums[slot] / all) if all > 0.0 else 0
	map.control = summed

class_name Population
extends RefCounted
## The people of the regions ([RegionMap.Region]) and what they do. Every one of them is one thing at a time:
##
## - free: only they multiply (data/regions.json "population"), as long as they are fed ([Provision]), and they can be put to work or trained;
## - workers: allocated to a site that needs them ([member SiteDef.workers], [member SiteState.workers]); without its
##   workers a site makes nothing. They still live in the region;
## - soldiers: recruited from the free people of the region ([RecruitCommand]), who leave it for good. Dismissed, they
##   settle where they stand.
##
## Who commands the people of a region ([method commander_of]): whoever controls it most, from some control on. Only they
## build ([BuildCommand]), open sites ([WorkCommand]) and train soldiers there; but a player always recruits at their own
## home. In a region nobody commands, controlling the tile is enough ([method obey]).
##
## Only on worlds divided into regions while [member GameState.regions] is on ([method on]). Everywhere else sites need
## no workers, nobody runs out of recruits and nothing can be built.


## The regions of world [param world] when they have a population; null otherwise.
static func on(state: GameState, world: int) -> RegionMap:
	var map: RegionMap = RegionControl.on(state, world)
	return map if map != null and map.peopled else null


## Settles the regions that have nobody yet: the people of the land and of its settlements ([member SiteDef.people]).
## Then the sites that need workers take them, in order, until a region has too few: the rest start closed.
static func start(content: ContentDB, state: GameState) -> void:
	var rules: RegionsDef = content.regions
	for world: int in state.worlds.size():
		var map: RegionMap = RegionControl.on(state, world)
		if map == null or map.peopled:
			continue
		if map.seabed:
			_settle_seabed(content, state, world, map)
			continue
		map.peopled = true
		for region: RegionMap.Region in map.list:
			region.free.clear()
			region.grown.clear()
			region.start = 0
			region.fed = 100
			if not region.ocean:
				region.free[rules.people_race] = rules.people_start
		var sites: Array[SiteState] = state.sites_on(world)
		for site: SiteState in sites:
			var region: RegionMap.Region = map.list[map.region_at(site.pos.cell)]
			var def: SiteDef = content.get_site(site.def_id)
			if not region.ocean and def != null and def.people > 0:
				region.free[rules.people_race] += def.people
		for region: RegionMap.Region in map.list:
			region.start = region.free_people()
			region.history.clear()
			region.remember(region.free_people())
		_first_elites(content, state, world)
		for site: SiteState in sites:
			site.workers.clear()
			hire(content, state, site)


## Beneath the sea people live only where a site says so, and of which race ([member SiteDef.race]): those regions are no empty sea any more.
static func _settle_seabed(content: ContentDB, state: GameState, world: int, map: RegionMap) -> void:
	for site: SiteState in state.sites_on(world):
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or def.race.is_empty() or def.people <= 0:
			continue
		var region: RegionMap.Region = map.list[map.region_at(site.pos.cell)]
		region.ocean = false
		region.free[def.race] = (region.free[def.race] if region.free.has(def.race) else 0) + def.people
		if def.elites > 0:
			region.elites[def.race] = (region.elites[def.race] if region.elites.has(def.race) else 0) + def.elites
		map.peopled = true
	map.beside.clear()
	for region: RegionMap.Region in map.list:
		region.start = region.free_people()
		region.fed = 100
		region.history.clear()
		if not region.ocean:
			region.remember(region.free_people())


## The race most people of [param region] are of; "" when nobody lives there.
static func main_race(region: RegionMap.Region) -> String:
	var most: String = ""
	for race: String in region.free:
		if region.free[race] > 0 and (most.is_empty() or region.free[race] > region.free[most]):
			most = race
	return most


## Some of the people around each player's home on [param world] are elites from the start ([member ClassesDef.elite_start]).
static func _first_elites(content: ContentDB, state: GameState, world: int) -> void:
	var race: String = content.regions.people_race
	for player: PlayerState in state.players:
		var home: SiteState = state.get_site(player.home_site)
		var region: RegionMap.Region = region_at(state, home.pos) if home != null and home.pos.world == world and not player.npc else null
		if region == null:
			continue
		var count: int = state.rng.derived(["elites", player.id]).range_int(content.classes.elite_start.x, content.classes.elite_start.y)
		count = mini(count, region.free[race] if region.free.has(race) else 0)
		if count > 0:
			region.free[race] -= count
			region.elites[race] = (region.elites[race] if region.elites.has(race) else 0) + count


## The region of [param pos], or null where nobody lives (no regions there, or the open ocean).
static func region_at(state: GameState, pos: WorldPos) -> RegionMap.Region:
	var map: RegionMap = on(state, pos.world)
	if map == null:
		return null
	var region: RegionMap.Region = map.list[map.region_at(pos.cell)]
	return null if region.ocean else region


## How many people work in each region of world [param world].
static func workers_by_region(state: GameState, map: RegionMap, world: int) -> PackedInt32Array:
	var working: PackedInt32Array = PackedInt32Array()
	working.resize(map.list.size())
	for site: SiteState in state.sites_on(world):
		if not site.workers.is_empty():
			working[map.region_at(site.pos.cell)] += site.worker_count()
	return working


## How many people work in [param region] of world [param world].
static func workers_in(content: ContentDB, state: GameState, world: int, region: int) -> int:
	var working: int = 0
	for site: SiteState in RegionControl.sites_in(content, state, world, region):
		working += site.worker_count()
	return working


## Whether [param site] makes anything: it is finished and has its workers, where it needs any.
static func works(content: ContentDB, state: GameState, site: SiteState) -> bool:
	if site.building > 0:
		return false
	var def: SiteDef = content.get_site(site.def_id)
	return def == null or site.worker_count() >= def.workers or on(state, site.pos.world) == null


## Whether [param site] waits for workers.
static func is_closed(content: ContentDB, state: GameState, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	return def != null and site.worker_count() < def.workers and on(state, site.pos.world) != null


## How many workers [param site] is to have: those of the larger building while it is being enlarged, who help to build it.
static func needed(content: ContentDB, site: SiteState) -> int:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null:
		return 0
	return content.get_site(def.grows.into).workers if site.growing > 0 and def.grows != null else def.workers


## Whom the people of [param region] obey: the player with the most control of it, from [member RegionsDef.people_obey]
## on; [constant GameState.NOBODY] when nobody has that much, or two have the same.
static func commander_of(content: ContentDB, state: GameState, world: int, region: int) -> int:
	var map: RegionMap = RegionControl.up_to_date(content, state, world)
	if map.commanders[region] != RegionMap.NO_CENTRE:
		return map.commanders[region]
	var found: int = GameState.NOBODY
	var most: int = content.regions.people_obey - 1
	for player: PlayerState in state.players:
		var control: int = map.control[player.id][region] if player.id < map.control.size() else 0
		if control > most:
			most = control
			found = player.id
		elif control == most:
			found = GameState.NOBODY
	map.commanders[region] = found
	return found


## Whether the people around [param pos] obey [param player]: they command the region or, when nobody does, control
## the tile that much.
static func obey(content: ContentDB, state: GameState, player: int, pos: WorldPos) -> bool:
	if region_at(state, pos) == null:
		return false
	var map: RegionMap = on(state, pos.world)
	var commander: int = commander_of(content, state, pos.world, map.region_at(pos.cell))
	if commander != GameState.NOBODY:
		return commander == player
	var tile: int = map.tile_of(pos.cell)
	var mine: int = map.share_at(player, tile)
	if mine < content.regions.people_obey:
		return false
	for other: PlayerState in state.players:
		if other.id != player and map.share_at(other.id, tile) >= mine:
			return false
	return true


## Of which people [param unit] is, by its tags; "" when it is not taken from a region's people (spirits, gods, slaves).
static func race_of(content: ContentDB, unit: UnitDef) -> String:
	if unit == null:
		return ""
	for tag: String in unit.tags:
		if content.regions.people_outside.has(tag):
			return ""
	for tag: String in unit.tags:
		if content.regions.people_growth.has(tag):
			return tag
	return ""


## Why [param player] cannot take [param count] people to train [param unit] at [param pos]; "" when they can.
static func refusal(content: ContentDB, state: GameState, player: int, pos: WorldPos, unit: UnitDef, count: int) -> String:
	if on(state, pos.world) == null:
		return ""
	var site: SiteState = state.site_at(pos)
	if (site == null or site.id != state.players[player].home_site) and not obey(content, state, player, pos):
		return not_obeyed(content)
	var race: String = race_of(content, unit)
	if race.is_empty():
		return ""
	var region: RegionMap.Region = region_at(state, pos)
	var free: int = region.free[race] if region != null and region.free.has(race) else 0
	if free < count:
		return Lang.n("The region has only %d free person left.", "The region has only %d free people left.", free) % free
	return ""


static func not_obeyed(content: ContentDB) -> String:
	return Lang.t("The people here do not obey you: you need the most control of their region, at least %d.") % content.regions.people_obey


## [param count] free people of [param unit]'s race leave the region at [param pos] as soldiers or a crew; nobody when it is not
## of the people. Check [method refusal] first.
static func enlist(content: ContentDB, state: GameState, pos: WorldPos, unit: UnitDef, count: int) -> void:
	var region: RegionMap.Region = region_at(state, pos)
	var race: String = race_of(content, unit)
	if region != null and not race.is_empty() and region.free.has(race):
		region.free[race] = maxi(region.free[race] - count, 0)


## Dismissed soldiers join the free people of the region at [param pos]; slaves stay slaves, but can work.
static func settle(content: ContentDB, state: GameState, pos: WorldPos, units: Array[UnitState]) -> void:
	var region: RegionMap.Region = region_at(state, pos)
	if region == null:
		return
	for unit: UnitState in units:
		var def: UnitDef = content.get_unit(unit.def_id)
		var race: String = Classes.SLAVE if Classes.is_slave(def) else race_of(content, def)
		if race.is_empty():
			continue
		region.free[race] = (region.free[race] if region.free.has(race) else 0) + def.people


## Gives [param site] the workers it needs, of the most numerous people first; while it is being enlarged those of the
## larger building, or at least enough to go on working as it is. False, and nothing done, when it has them, needs none or
## too few people are free.
static func hire(content: ContentDB, state: GameState, site: SiteState) -> bool:
	var region: RegionMap.Region = region_at(state, site.pos)
	var def: SiteDef = content.get_site(site.def_id)
	if region == null or def == null:
		return false
	var missing: int = needed(content, site) - site.worker_count()
	if region.free_people() < missing:
		missing = def.workers - site.worker_count()
	if missing <= 0 or region.free_people() < missing:
		return false
	while missing > 0:
		var most: String = ""
		for race: String in region.free:
			if most.is_empty() or region.free[race] > region.free[most]:
				most = race
		var taken: int = mini(missing, region.free[most])
		region.free[most] -= taken
		site.workers[most] = (site.workers[most] if site.workers.has(most) else 0) + taken
		missing -= taken
	return true


## Closes [param site]: its workers are free again.
static func release(state: GameState, site: SiteState) -> void:
	var region: RegionMap.Region = region_at(state, site.pos)
	for race: String in site.workers:
		if region != null:
			region.free[race] = (region.free[race] if region.free.has(race) else 0) + site.workers[race]
	site.workers.clear()


## How many people are born in [param region] this month, by race: a share of the free ones, parts of a person kept for
## later; fewer or none when they are hungry ([method Provision.growth_percent]) or
## unhappy. [param room_percent]: [method Housing.births_percent] there.
static func births(content: ContentDB, region: RegionMap.Region, room_percent: int = 100) -> Dictionary[String, int]:
	var born: Dictionary[String, int] = {}
	for race: String in region.free:
		# Slaves have no children of their own.
		if region.enslaves(race):
			born[race] = 0
			continue
		born[race] = floori(_grown(content, region, race, room_percent) / 100.0)
	return born


## Hundredths of people of [param race] born in [param region] by the end of this month, with those left from before.
static func _grown(content: ContentDB, region: RegionMap.Region, race: String, room_percent: int) -> int:
	var growth: int = content.regions.people_growth[race] if content.regions.people_growth.has(race) else 0
	return (region.grown[race] if region.grown.has(race) else 0) \
		+ floori(region.free[race] * growth * Provision.growth_percent(region.fed) / 100.0 * Classes.growth_percent(content, region) / 100.0 * room_percent / 100.0)


## The people multiply, then every growing settlement and every building that is put up or enlarged and has its workers
## and a builder ([Builders]) moves on a month.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for world: int in state.worlds.size():
		var map: RegionMap = on(state, world)
		if map == null:
			continue
		var working: PackedInt32Array = workers_by_region(state, map, world)
		for index: int in map.list.size():
			var region: RegionMap.Region = map.list[index]
			if region.ocean:
				continue
			var room_percent: int = Housing.births_percent(content, Housing.of(content, state, Vector2i(world, index)))
			for race: String in region.free.keys():
				if region.enslaves(race):
					continue
				var parts: int = _grown(content, region, race, room_percent)
				region.grown[race] = parts % 100
				region.free[race] += floori(parts / 100.0)
			region.remember(region.residents() + working[index])
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.growing > 0 and _can_grow(content, state, site):
			site.growing -= 1
			var small: SiteDef = content.get_site(site.def_id)
			if site.growing == 0 and small != null and small.grows != null:
				site.def_id = small.grows.into
				events.append(GameEvent.make(GameEvent.SITE_GREW, {"player": site.owner, "site": site.id, "from": small.id}))
		if site.building <= 0 or is_closed(content, state, site) or Builders.at(content, state, site) == null:
			continue
		site.building -= 1
		if site.building == 0:
			events.append(GameEvent.make(GameEvent.BUILDING_DONE, {"player": site.owner, "site": site.id}))
	return events


## Whether [param site] grows this month: a building only with a builder there and all workers of the larger one, who come as soon as enough
## people are free, unless it is closed.
static func _can_grow(content: ContentDB, state: GameState, site: SiteState) -> bool:
	if on(state, site.pos.world) == null:
		return true
	if Builders.missing_at(content, state, site):
		return false
	if site.worker_count() >= needed(content, site):
		return true
	if not is_closed(content, state, site):
		hire(content, state, site)
	return site.worker_count() >= needed(content, site)

class_name Supervisors
extends RefCounted
## The elites who supervise the buildings of their region ([member SiteDef.supervisors], numbers: data/classes.json
## "work"). A building without its supervisors makes only [member ClassesDef.unsupervised] percent, in between when some
## are missing. Nobody appoints them: the elites of a region ([Classes]) go to its buildings that work, those of whom the
## region obeys first, then where a supervisor brings the most. They stay elites in all else.


## Where the elites of region [param place] (world, region) are: how many supervise each site, by its id.
static func shared_out(content: ContentDB, state: GameState, place: Vector2i) -> Dictionary[int, int]:
	var found: Dictionary[int, int] = {}
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	var left: int = region.elite_people()
	if left <= 0:
		return found
	var sites: Array[SiteState] = []
	var worth: Dictionary[int, float] = {}
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or def.supervisors <= 0 or site.owner < 0 or not Population.works(content, state, site):
			continue
		sites.append(site)
		var made: float = 0.0
		for resource_id: String in def.income:
			made += def.income[resource_id] * content.resource_value(resource_id)
		var caught: Dictionary[String, int] = Fishing.catch_of(content, state, site.pos, def) if def.fishing > 0 else ({} as Dictionary[String, int])
		for resource_id: String in caught:
			made += caught[resource_id] * content.resource_value(resource_id)
		worth[site.id] = made / def.supervisors
	sites.sort_custom(func(a: SiteState, b: SiteState) -> bool:
		if (a.owner == region.obeys) != (b.owner == region.obeys):
			return a.owner == region.obeys
		return worth[a.id] > worth[b.id] or (worth[a.id] == worth[b.id] and a.id < b.id))
	for site: SiteState in sites:
		found[site.id] = mini(content.get_site(site.def_id).supervisors, left)
		left -= found[site.id]
		if left <= 0:
			break
	return found


## How many supervise [param site] now.
static func at(content: ContentDB, state: GameState, site: SiteState) -> int:
	var map: RegionMap = Population.on(state, site.pos.world)
	if map == null:
		return 0
	var shared: Dictionary[int, int] = shared_out(content, state, Vector2i(site.pos.world, map.region_at(site.pos.cell)))
	return shared[site.id] if shared.has(site.id) else 0


## How many percent [param site] makes for want of supervisors: 100 when it has them all or needs none.
static func percent(content: ContentDB, state: GameState, site: SiteState) -> int:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null or def.supervisors <= 0 or Population.region_at(state, site.pos) == null:
		return 100
	return percent_with(content, def, at(content, state, site))


## The same for a building of kind [param def] with [param count] supervisors.
static func percent_with(content: ContentDB, def: SiteDef, count: int) -> int:
	if def.supervisors <= 0:
		return 100
	var least: int = content.classes.unsupervised
	return least + floori((100 - least) * mini(count, def.supervisors) / float(def.supervisors))


## How many elites of region [param place] supervise nothing.
static func idle(content: ContentDB, state: GameState, place: Vector2i) -> int:
	var left: int = state.worlds[place.x].regions.list[place.y].elite_people()
	for count: int in shared_out(content, state, place).values():
		left -= count
	return left


## How many supervisors the buildings of region [param place] that work need in all.
static func wanted(content: ContentDB, state: GameState, place: Vector2i) -> int:
	var count: int = 0
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and site.owner >= 0 and Population.works(content, state, site):
			count += def.supervisors
	return count

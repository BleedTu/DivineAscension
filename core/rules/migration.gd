class_name Migration
extends RefCounted
## People who move by themselves between the regions of the player they obey (numbers: data/classes.json "migration",
## "loyalty"). Slaves never do.
##
## - Each month a few free commoners leave a region for the neighbouring one where life is clearly better
##   ([method pull]): places to live, food, open jobs, happy people and no enemies. Whoever has work stays.
## - Elites without a building to supervise ([Supervisors]) go to the nearest region, reached through the player's own,
##   whose buildings need some: one a month for each such region.
## - Buildings without enough workers take them as soon as many people are free, unless they were closed ([WorkCommand]).
## - When a region begins to obey someone else, those loyal to their old ruler flee to that ruler's nearest regions, at
##   work or not ([method flee]).


## Everyone moves on a month, all by how things were before anybody did.
static func month_passed(content: ContentDB, state: GameState) -> void:
	if not state.regions:
		return
	for world: int in state.worlds.size():
		var map: RegionMap = Population.on(state, world)
		for region: RegionMap.Region in map.list if map != null else ([] as Array[RegionMap.Region]):
			region.moved = 0
	var threats: Dictionary[Vector2i, PackedInt32Array] = Classes.threats(state)
	for player: PlayerState in state.players:
		if not Provision.active(state, player):
			continue
		var places: Array[Vector2i] = Classes.regions_of(content, state, player.id)
		_staff(content, state, player.id, places)
		_send_elites(content, state, places)
		_send_commoners(content, state, player, places, threats)


## The commoners of [param region] who are free.
static func free_commoners(region: RegionMap.Region) -> int:
	return region.free_people() - (region.free[Classes.SLAVE] if region.free.has(Classes.SLAVE) else 0)


## How many workers the buildings [param player] holds in region [param place] still wait for.
static func jobs(content: ContentDB, state: GameState, player: int, place: Vector2i) -> int:
	var missing: int = 0
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		if site.owner == player and not site.shut:
			missing += maxi(Population.needed(content, site) - site.worker_count(), 0)
	return missing


## How good life is for commoners in region [param place] of [param player], in points: the more the better.
static func pull(content: ContentDB, state: GameState, player: PlayerState, place: Vector2i, threats: Dictionary[Vector2i, PackedInt32Array]) -> int:
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	var points: int = clampi(floori((100 - Housing.of(content, state, place).percent()) / 2.0), -40, 30)
	points += clampi(floori((region.fed - 100) / 2.0), -40, 10)
	points += clampi(Classes.mood_of(content, state, player, ClassesDef.COMMONERS, place).happiness - content.classes.start, -20, 20)
	if jobs(content, state, player.id, place) > free_commoners(region):
		points += 20
	for owner: int in threats[place] if threats.has(place) else PackedInt32Array():
		if Relations.at_war(content, state, owner, player.id):
			points -= 20
			break
	return points


static func _staff(content: ContentDB, state: GameState, player: int, places: Array[Vector2i]) -> void:
	for place: Vector2i in places:
		var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
		for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
			var missing: int = Population.needed(content, site) - site.worker_count()
			if site.owner == player and not site.shut and missing > 0 and region.free_people() >= missing * 2:
				Population.hire(content, state, site)


static func _send_elites(content: ContentDB, state: GameState, places: Array[Vector2i]) -> void:
	var idle: Dictionary[Vector2i, int] = {}
	var lacking: Array[Vector2i] = []
	for place: Vector2i in places:
		var elites: int = state.worlds[place.x].regions.list[place.y].elite_people()
		var wanted: int = Supervisors.wanted(content, state, place)
		if elites > wanted:
			idle[place] = elites - wanted
		elif elites < wanted:
			lacking.append(place)
	for to: Vector2i in lacking:
		if idle.is_empty():
			return
		var from: Vector2i = _nearest_idle(state, places, idle, to)
		if from == Classes.ALL:
			continue
		_move(content, state, from, to, 1, true)
		idle[from] -= 1
		if idle[from] == 0:
			idle.erase(from)


## The nearest of the regions [param idle] that [param to] is joined with through [param places]; [constant Classes.ALL]
## for none.
static func _nearest_idle(state: GameState, places: Array[Vector2i], idle: Dictionary[Vector2i, int], to: Vector2i) -> Vector2i:
	var found: Array[Vector2i] = [to]
	var index: int = 0
	while index < found.size():
		var at: Vector2i = found[index]
		index += 1
		if idle.has(at):
			return at
		for beside: int in state.worlds[at.x].regions.neighbours_of(at.y):
			var next: Vector2i = Vector2i(at.x, beside)
			if places.has(next) and not found.has(next):
				found.append(next)
	return Classes.ALL


static func _send_commoners(content: ContentDB, state: GameState, player: PlayerState, places: Array[Vector2i],
		threats: Dictionary[Vector2i, PackedInt32Array]) -> void:
	var rules: ClassesDef = content.classes
	if places.size() < 2:
		return
	var pulls: Dictionary[Vector2i, int] = {}
	for place: Vector2i in places:
		pulls[place] = pull(content, state, player, place, threats)
	# (from, to) and how many.
	var going: Array[Array] = []
	for from: Vector2i in places:
		var region: RegionMap.Region = state.worlds[from.x].regions.list[from.y]
		var free: int = free_commoners(region)
		var spare: int = free - maxi(rules.move_keep, jobs(content, state, player.id, from))
		if spare <= 0:
			continue
		var best: Vector2i = Classes.ALL
		for beside: int in state.worlds[from.x].regions.neighbours_of(from.y):
			var to: Vector2i = Vector2i(from.x, beside)
			if pulls.has(to) and pulls[to] - pulls[from] >= rules.move_better and (best == Classes.ALL or pulls[to] > pulls[best]):
				best = to
		if best != Classes.ALL:
			going.append([from, best, mini(maxi(floori(free * rules.move_share / 100.0), 1), spare)])
	for move: Array in going:
		var from: Vector2i = move[0]
		var to: Vector2i = move[1]
		var many: int = move[2]
		_move(content, state, from, to, many, false)


## Region [param place] obeys [param old] no longer: part of its loyal people go to the nearest regions of that player,
## the nearest first as far as they have places; the rest crowd into the nearest. Returns the news, if anybody left.
static func flee(content: ContentDB, state: GameState, place: Vector2i, old: int, master: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if old < 0 or old >= state.players.size() or not Provision.active(state, state.players[old]):
		return events
	var map: RegionMap = state.worlds[place.x].regions
	var region: RegionMap.Region = map.list[place.y]
	var homes: Array[Vector2i] = []
	for home: Vector2i in Classes.regions_of(content, state, old):
		if home.x == place.x and home != place:
			homes.append(home)
	if homes.is_empty():
		return events
	var away: Callable = func(home: Vector2i) -> int: return (map.list[home.y].middle - region.middle).length_squared()
	homes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return away.call(a) < away.call(b) or (away.call(a) == away.call(b) and a.y < b.y))
	var gone: Vector2i = Vector2i.ZERO
	for class_id: String in [ClassesDef.ELITES, ClassesDef.COMMONERS]:
		if not region.moods.has(class_id):
			continue
		var of_elites: bool = class_id == ClassesDef.ELITES
		var loyalty: int = region.moods[class_id].loyalty
		var share: int = flight_percent(content, loyalty)
		if share <= 0:
			continue
		var leaving: Dictionary[String, int] = {}
		var sources: Array[Dictionary] = [region.elites if of_elites else region.free]
		if not of_elites:
			for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
				sources.append(site.workers)
		for source: Dictionary[String, int] in sources:
			for race: String in source.keys():
				if race == Classes.SLAVE:
					continue
				var count: int = roundi(source[race] * share / 100.0)
				source[race] -= count
				leaving[race] = (leaving[race] if leaving.has(race) else 0) + count
		var each: int = maxi(content.classes.place_elite if of_elites else content.classes.place_commoner, 1)
		for race: String in leaving:
			var left: int = leaving[race]
			region.moved -= left
			if of_elites:
				gone.y += left
			else:
				gone.x += left
			for home: Vector2i in homes:
				var room: Housing.Room = Housing.of(content, state, home)
				var fits: int = clampi(floori((room.places - room.needed()) / float(each)), 0, left)
				_settle(content, state, home, race, fits, of_elites, loyalty)
				left -= fits
				if left == 0:
					break
			_settle(content, state, homes[0], race, left, of_elites, loyalty)
	if gone != Vector2i.ZERO:
		events.append(GameEvent.make(GameEvent.PEOPLE_FLED, {"player": old, "to": master, "world": place.x, "region": place.y, "people": gone.x, "elites": gone.y}))
	return events


## How many percent of those [param loyalty] percent loyal flee from a new master.
static func flight_percent(content: ContentDB, loyalty: int) -> int:
	var rules: ClassesDef = content.classes
	if loyalty <= rules.flee_from:
		return 0
	return rules.flee_least + roundi((rules.flee_most - rules.flee_least) * (loyalty - rules.flee_from) / maxf(100 - rules.flee_from, 1.0))


## [param many] free commoners, or [param elites], go from one region to another, of the most numerous race first.
static func _move(content: ContentDB, state: GameState, from: Vector2i, to: Vector2i, many: int, elites: bool) -> void:
	var region: RegionMap.Region = state.worlds[from.x].regions.list[from.y]
	var source: Dictionary[String, int] = region.elites if elites else region.free
	var class_id: String = ClassesDef.ELITES if elites else ClassesDef.COMMONERS
	var loyalty: int = region.moods[class_id].loyalty if region.moods.has(class_id) else content.classes.loyalty_people
	var left: int = many
	while left > 0:
		var most: String = ""
		for race: String in source:
			if race != Classes.SLAVE and source[race] > (source[most] if not most.is_empty() else 0):
				most = race
		if most.is_empty():
			return
		var count: int = mini(left, source[most])
		source[most] -= count
		left -= count
		region.moved -= count
		_settle(content, state, to, most, count, elites, loyalty)


## [param many] people arrive in region [param place], who bring their loyalty with them.
static func _settle(content: ContentDB, state: GameState, place: Vector2i, race: String, many: int, elites: bool, loyalty: int) -> void:
	if many <= 0:
		return
	var region: RegionMap.Region = state.worlds[place.x].regions.list[place.y]
	var class_id: String = ClassesDef.ELITES if elites else ClassesDef.COMMONERS
	var there: int = region.elite_people() if elites else Classes.commoners_in(content, state, place)
	if not region.moods.has(class_id):
		var ruler: String = state.players[region.obeys].faction_id if region.obeys >= 0 else ""
		region.moods[class_id] = Classes.fresh(content, ruler, class_id)
		there = 0
	var mood: ClassMood = region.moods[class_id]
	mood.loyalty = roundi((mood.loyalty * there + loyalty * many) / float(there + many))
	var home: Dictionary[String, int] = region.elites if elites else region.free
	home[race] = (home[race] if home.has(race) else 0) + many
	region.moved += many

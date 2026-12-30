class_name Horde
extends RefCounted
## How the ancient Deep Ones live ([HordeDef]). Nobody is born among them, they need no food and hire nobody. They only grow by turning others.
##
## - 300 to 400 live around each Sunken City at the start: a part guards the city, some gather in circles around the few Dreamseers who are still
##   sane, and the others have lost their minds.
## - The lost wander through the ruins in packs, now and then out into the deep, and attack whatever comes near and is not stronger. Now and
##   then a pack goes far away into the kelp and hunts the Naga there.
## - A circle rests near its city. Every 8 to 20 months one circle of a city goes into a region where others live and stays there for some months: each
##   month it takes some of the people, more with more control of the region, and some flee to other regions. With a captive for every warrior,
##   when its time is over or somebody stronger comes, it goes home.
## - In the city the captives slowly become Deep Ones ([member SiteState.captives]) and guard it. From a crowded city a pack wanders off.
## - Whoever beats an army that drags captives along, or takes the city, sets them free: they go home.
## - A circle without its Dreamseer is a pack of the lost. A city without one takes nobody any more.
##
## Has random numbers of its own, so the rest of the world does not change with it.

## Tiles tried for a place to stand.
const TRIES: int = 40
## So many of the best regions are looked at before a circle picks one of the first two that will do.
const LOOKED_AT: int = 6
## A band keeps this far from the middle of a region where it takes people, where its guards are.
const APART: Vector2i = Vector2i(2, 5)
## A pack that goes hunting picks a tile at most this much farther than the nearest one.
const WIDE: int = 6
## So many months a circle is outside the region it goes to before it gives up.
const MOST_UNDER_WAY: int = 30


## The horde of [param player], null for everyone else.
static func of(content: ContentDB, player: PlayerState) -> HordeDef:
	var faction: FactionDef = content.get_faction(player.faction_id) if player.npc and not player.eliminated and not player.fallen else null
	return faction.horde if faction != null else null


## Settles everybody around the homes on world [param world]: at the start of a game, once the posts are manned.
static func start(content: ContentDB, state: GameState, world: int) -> void:
	for player: PlayerState in state.players:
		var horde: HordeDef = of(content, player)
		if horde == null:
			continue
		for home: SiteState in _homes(state, player, horde):
			if home.pos.world == world:
				_settle(content, state, player, horde, home, state.rng.derived(["horde", home.id]))
		if RegionControl.on(state, world) != null:
			# Control was given out before they were there.
			RegionControl.settle(content, state, player.id)


static func _settle(content: ContentDB, state: GameState, player: PlayerState, horde: HordeDef, home: SiteState, rng: GameRng) -> void:
	var left: int = rng.range_int(horde.people.x, horde.people.y)
	var guard: ArmyState = _guard(state, player, home)
	_add(content, state, guard, HordeDef.draw(horde.kinds, roundi(left * horde.guard_percent / 100.0) - guard.size(), rng))
	left -= guard.size()
	for _circle: int in rng.range_int(horde.circles.x, horde.circles.y):
		var size: int = mini(rng.range_int(horde.circle_size.x, horde.circle_size.y), left)
		var place: WorldPos = _free_ground(content, state, rng, home.pos, horde.circle_radius, horde.ground)
		if size < 2 or place == null:
			break
		var circle: ArmyState = NpcFactions.raise(content, state, player.id, place, {horde.seer: 1})
		_add(content, state, circle, HordeDef.draw(horde.kinds, size - 1, rng))
		circle.band = BandState.create(horde.circle, home.id, BandState.REST)
		circle.band.idle = rng.range_int(1, horde.rest.y)
		left -= size
	while left >= horde.lost_size.x:
		var size: int = mini(rng.range_int(horde.lost_size.x, horde.lost_size.y), left)
		var place: WorldPos = _free_ground(content, state, rng, home.pos, horde.radius, horde.ground)
		if place == null:
			break
		_lose(content, state, player, horde, home, place, HordeDef.draw(horde.kinds, size, rng))
		left -= size
	_add(content, state, guard, HordeDef.draw(horde.kinds, left, rng))


## A new pack of the lost at [param place].
static func _lose(content: ContentDB, state: GameState, player: PlayerState, horde: HordeDef, home: SiteState, place: WorldPos, units: Dictionary[String, int]) -> ArmyState:
	var pack: ArmyState = NpcFactions.raise(content, state, player.id, place, units)
	pack.band = BandState.create(horde.lost, home.id, BandState.WANDER)
	return pack


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var horde: HordeDef = of(content, player)
		if horde == null:
			continue
		var rng: GameRng = state.rng.derived(["horde", state.turn, player.id])
		var homes: Array[SiteState] = _homes(state, player, horde)
		for home: SiteState in homes:
			_change(content, state, player, horde, home, rng)
		# Which homes have a circle away, and which a pack that hunts.
		var away: Dictionary[int, bool] = {}
		var hunting: Dictionary[int, bool] = {}
		var bands: Array[ArmyState] = []
		for army: ArmyState in state.armies_of(player.id, true):
			if army.band == null or (army.band.def_id != horde.circle and army.band.def_id != horde.lost):
				continue
			bands.append(army)
			if army.band.def_id == horde.circle and army.band.errand != BandState.REST:
				away[army.band.home] = true
			elif army.band.def_id == horde.lost and army.band.errand == BandState.PROWL:
				hunting[army.band.home] = true
		for home: SiteState in homes:
			if not horde.hunt_ground.is_empty() and rng.range_int(1, 100) > horde.hunt_chance:
				hunting[home.id] = true
		for army: ArmyState in bands:
			if army.attack_target != null or state.get_army(army.id) != army:
				continue
			var home: SiteState = _home_of(homes, army)
			if army.band.def_id == horde.circle and army.has_kind(horde.seer):
				events.append_array(_circle_month(content, state, player, horde, army, home, away, rng))
				continue
			if army.band.def_id == horde.circle:
				# Nobody holds them together any more.
				army.band.def_id = horde.lost
				army.band.errand = BandState.WANDER
				army.band.goal = null
				army.band.lose_way()
			events.append_array(_lost_month(content, state, horde, army, home, hunting, rng))
	return events


static func _homes(state: GameState, player: PlayerState, horde: HordeDef) -> Array[SiteState]:
	return state.sites_of(player.id).filter(func(site: SiteState) -> bool: return horde.homes.has(site.def_id))


## Where [param army] belongs: its home, or the nearest of [param homes] when that is lost; null when there is none on its world.
static func _home_of(homes: Array[SiteState], army: ArmyState) -> SiteState:
	var nearest: SiteState = null
	for home: SiteState in homes:
		if home.id == army.band.home:
			return home
		if home.pos.world == army.pos.world and (nearest == null or Bands._gap(home.pos, army.pos) < Bands._gap(nearest.pos, army.pos)):
			nearest = home
	if nearest != null:
		army.band.home = nearest.id
	return nearest


## Those who guard [param home]; a new army for them when nobody is left.
static func _guard(state: GameState, player: PlayerState, home: SiteState) -> ArmyState:
	for army: ArmyState in state.armies_at(home.pos):
		if army.owner == player.id and army.band == null:
			return army
	return NpcFactions._new_army(state, player.id, home.pos)


static func _add(content: ContentDB, state: GameState, army: ArmyState, units: Dictionary[String, int]) -> void:
	for unit_id: String in units:
		for _one: int in units[unit_id]:
			NpcFactions._enlist(content, state, army, content.get_unit(unit_id))


## A tile of [param ground] within [param radius] of [param middle] with nobody and nothing on it, that can be walked to from there; null when none was found.
static func _free_ground(content: ContentDB, state: GameState, rng: GameRng, middle: WorldPos, radius: int, ground: PackedStringArray, costs: Dictionary[String, int] = {}) -> WorldPos:
	var map: WorldMap = state.worlds[middle.world]
	for _try: int in TRIES:
		var pos: WorldPos = WorldPos.at(middle.world, middle.cell + Vector2i(rng.range_int(-radius, radius), rng.range_int(-radius, radius)))
		if map.in_bounds(pos.cell) and ground.has(map.terrain_at(pos.cell)) and state.site_at(pos) == null and state.armies_at(pos).is_empty() \
				and (costs.is_empty() or Landmass.joined(content, map, costs, middle.cell, pos.cell)):
			return pos
	return null


# --- The city ---

## A month for the captives at [param home]: some of them change, and join its guard. From a crowded home a pack wanders off.
static func _change(content: ContentDB, state: GameState, player: PlayerState, horde: HordeDef, home: SiteState, rng: GameRng) -> void:
	if home.captives.is_empty():
		return
	var guard: ArmyState = _guard(state, player, home)
	for race: String in home.captives.keys():
		var some: int = mini(ceili(home.captives[race] * horde.change_percent / 100.0), home.captives[race])
		home.captives[race] -= some
		if home.captives[race] <= 0:
			home.captives.erase(race)
		_add(content, state, guard, HordeDef.draw(horde.changed, some, rng))
	if guard.size() < horde.guard_most:
		return
	var place: WorldPos = _free_ground(content, state, rng, home.pos, horde.radius, horde.ground)
	if place == null:
		return
	var going: Array[UnitState] = guard.units.filter(func(unit: UnitState) -> bool: return unit.id != guard.leader_id).slice(-horde.lost_size.y)
	guard.units = guard.units.filter(func(unit: UnitState) -> bool: return not going.has(unit))
	var pack: ArmyState = _lose(content, state, player, horde, home, place, {})
	pack.units = going
	Leadership.take_lead(content, pack)
	pack.rest(content)


## How many captives [param held] are.
static func count(held: Dictionary[String, int]) -> int:
	var all: int = 0
	for race: String in held:
		all += held[race]
	return all


## The captives [param army] drags along stay at [param home].
static func _deliver(army: ArmyState, home: SiteState) -> void:
	for race: String in army.band.captives:
		home.captives[race] = (home.captives[race] if home.captives.has(race) else 0) + army.band.captives[race]
	army.band.captives.clear()


# --- The circles ---

static func _circle_month(content: ContentDB, state: GameState, player: PlayerState, horde: HordeDef, army: ArmyState, home: SiteState, away: Dictionary[int, bool],
		rng: GameRng) -> Array[GameEvent]:
	var band: BandState = army.band
	if home == null:
		# No temple is left to bring anybody to.
		return []
	var events: Array[GameEvent] = []
	if band.errand == BandState.PROWL:
		if army.size() * 2 < horde.circle_size.x or Warbands._outmatched(content, state, army):
			_go_home(band)
		else:
			events = _take_month(content, state, player, horde, army, rng)
			if band.errand == BandState.PROWL:
				return events
	if band.errand == BandState.HOME:
		if not army.pos.equals(home.pos):
			band.goal = home.pos.duplicate_pos()
			events.append_array(Gatherers._walk(content, state, army))
		if army.pos.equals(home.pos):
			_deliver(army, home)
			band.errand = BandState.REST
			band.idle = rng.range_int(horde.rest.x, horde.rest.y)
			band.goal = _free_ground(content, state, rng, home.pos, horde.circle_radius, horde.ground, Bands._costs(content, army))
			band.lose_way()
		return events
	# At rest near the city.
	if band.goal != null:
		if army.pos.equals(band.goal):
			band.goal = null
		else:
			events = Gatherers._walk(content, state, army)
	elif Bands._gap(army.pos, home.pos) <= horde.circle_radius + 1:
		_gather_round(state, player, horde, army, home)
	band.idle -= 1
	if band.idle > 0 or away.has(home.id):
		return events
	if not _set_out(content, state, player, horde, army, rng):
		band.idle = horde.rest.x
		return events
	away[home.id] = true
	events.append_array(Gatherers._walk(content, state, army))
	return events


## Those who fell are replaced by others from the city who come to the Dreamseer, as long as enough stay there.
static func _gather_round(state: GameState, player: PlayerState, horde: HordeDef, army: ArmyState, home: SiteState) -> void:
	var missing: int = horde.circle_size.x - army.size()
	if missing <= 0:
		return
	var guard: ArmyState = _guard(state, player, home)
	var some: int = mini(missing, guard.size() - horde.guard_least)
	if some <= 0:
		if guard.is_empty():
			state.remove_army(guard.id)
		return
	var going: Array[UnitState] = guard.units.filter(func(unit: UnitState) -> bool: return unit.id != guard.leader_id).slice(-some)
	guard.units = guard.units.filter(func(unit: UnitState) -> bool: return not going.has(unit))
	army.units.append_array(going)


static func _go_home(band: BandState) -> void:
	band.errand = BandState.HOME
	band.goal = null
	band.region = -1
	band.lose_way()


## Sends [param army] into one of the best regions to take people from: many of them, near, and nobody there it could not beat. False when there is none.
static func _set_out(content: ContentDB, state: GameState, player: PlayerState, horde: HordeDef, army: ArmyState, rng: GameRng) -> bool:
	var map: RegionMap = Population.on(state, army.pos.world)
	if map == null:
		return false
	var best: Array[Vector2i] = []
	for region: int in map.list.size():
		var people: int = _takeable(map.list[region])
		var gap: int = Bands._gap(WorldPos.at(army.pos.world, map.list[region].centre), army.pos)
		if people >= horde.take_from and gap <= horde.reach:
			best.append(Vector2i(roundi(people * 1000.0 / (gap + 10)), region))
	best.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x > b.x or (a.x == b.x and a.y < b.y))
	var costs: Dictionary[String, int] = Bands._costs(content, army)
	var own: float = NpcFactions.power_of(content, [army])
	var fitting: Array[Vector3i] = []
	for one: Vector2i in best.slice(0, LOOKED_AT):
		var place: WorldPos = _stand(content, state, player, horde, army, map, one.y, costs, own, rng)
		if place != null:
			fitting.append(Vector3i(place.cell.x, place.cell.y, one.y))
		if fitting.size() == 2:
			break
	if fitting.is_empty():
		return false
	var chosen: Vector3i = fitting[rng.range_int(0, fitting.size() - 1)]
	army.band.errand = BandState.PROWL
	army.band.region = chosen.z
	army.band.goal = WorldPos.at(army.pos.world, Vector2i(chosen.x, chosen.y))
	army.band.idle = rng.range_int(horde.stay.x, horde.stay.y)
	army.band.looked = 0
	army.band.lose_way()
	return true


## The free people of [param region] whom anybody could take: no slaves, and some always hide.
static func _takeable(region: RegionMap.Region) -> int:
	var race: String = Population.main_race(region)
	return maxi((region.free[race] if region.free.has(race) and race != Classes.SLAVE else 0) - NpcFactions.KEPT, 0)


## Where [param army] can stand in region [param region], a little away from its middle and with nobody near it could not beat; null for nowhere.
static func _stand(content: ContentDB, state: GameState, player: PlayerState, horde: HordeDef, army: ArmyState, map: RegionMap, region: int,
		costs: Dictionary[String, int], own: float, rng: GameRng) -> WorldPos:
	var world: WorldMap = state.worlds[army.pos.world]
	var middle: Vector2i = map.list[region].centre
	var fitting: Array[WorldPos] = []
	for tile: int in map.tiles_of(region):
		var cell: Vector2i = Vector2i(tile % map.width, floori(tile / float(map.width)))
		var gap: int = maxi(absi(cell.x - middle.x), absi(cell.y - middle.y))
		var pos: WorldPos = WorldPos.at(army.pos.world, cell)
		if gap >= APART.x and gap <= APART.y and costs[world.terrain_at(cell)] > 0 and state.site_at(pos) == null and state.armies_at(pos).is_empty():
			fitting.append(pos)
	for _try: int in mini(fitting.size(), 6):
		var pos: WorldPos = fitting.pop_at(rng.range_int(0, fitting.size() - 1))
		if not Landmass.joined(content, world, costs, army.pos.cell, pos.cell):
			return null
		var near: Rect2i = Rect2i(pos.cell - Vector2i.ONE * Warbands.DANGER_TILES, Vector2i.ONE * (Warbands.DANGER_TILES * 2 + 1))
		if state.armies_within(pos.world, near).all(func(other: ArmyState) -> bool:
				return not Relations.can_attack(content, state, player.id, other.owner) or own >= horde.take_odds * NpcFactions.power_of(content, [other])):
			return pos
	return null


## [param army] on its way to the region it takes people from, or there. It attacks who is weaker and near.
static func _take_month(content: ContentDB, state: GameState, player: PlayerState, horde: HordeDef, army: ArmyState, rng: GameRng) -> Array[GameEvent]:
	var band: BandState = army.band
	var events: Array[GameEvent] = _strike(content, state, army, horde.taking_kinds())
	if army.attack_target != null:
		return events
	var map: RegionMap = Population.on(state, army.pos.world)
	if map == null or band.region < 0 or band.region >= map.list.size():
		_go_home(band)
		return events
	if events.is_empty() and band.goal != null:
		if not army.pos.equals(band.goal):
			events = Gatherers._walk(content, state, army)
		if army.pos.equals(band.goal):
			band.goal = null
			band.lose_way()
	if map.region_at(army.pos.cell) != band.region:
		# On its way, or a chase or a current has carried it out again. It does not try for ever.
		band.looked += 1
		if band.looked > MOST_UNDER_WAY:
			_go_home(band)
		elif band.goal == null:
			band.goal = _stand(content, state, player, horde, army, map, band.region, Bands._costs(content, army), NpcFactions.power_of(content, [army]), rng)
			band.lose_way()
			if band.goal == null:
				_go_home(band)
		return events
	events.append_array(_take(content, state, player, horde, army, map))
	Hunger.eat(content, state, army, events)
	band.idle -= 1
	if band.goal == null and band.idle > 0 and rng.range_int(1, 100) <= horde.moves:
		band.goal = _stand(content, state, player, horde, army, map, band.region, Bands._costs(content, army), NpcFactions.power_of(content, [army]), rng)
	if band.idle <= 0 or count(band.captives) >= army.size() or _takeable(map.list[band.region]) <= 0:
		_go_home(band)
	return events


## The people of the region where [param army] stands: a part becomes its captives, the more control it has the more, and some flee to other regions, the more control
## it has the fewer.
static func _take(content: ContentDB, state: GameState, player: PlayerState, horde: HordeDef, army: ArmyState, map: RegionMap) -> Array[GameEvent]:
	var region: RegionMap.Region = map.list[army.band.region]
	var race: String = Population.main_race(region)
	var there: int = _takeable(region)
	if there <= 0:
		return []
	var control: int = RegionControl.control_of(content, state, player.id, army.pos.world, army.band.region)
	var taken: int = mini(mini(maxi(floori(there * horde.take_percent * control / 10000.0), ceili(army.size() * horde.take_least / 100.0)), there), army.size() - count(army.band.captives))
	var fled: int = mini(floori(there * horde.flee_percent * (100 - control) / 10000.0), there - taken)
	var to: RegionMap.Region = _nearest_with(map, race, army.pos.cell, army.band.region)
	fled = fled if to != null else 0
	region.free[race] -= taken + fled
	if fled > 0:
		to.free[race] += fled
	if taken > 0:
		army.band.captives[race] = (army.band.captives[race] if army.band.captives.has(race) else 0) + taken
	if taken + fled <= 0:
		return []
	return [GameEvent.make(GameEvent.PEOPLE_TAKEN, {"by": player.id, "race": race, "count": taken, "fled": fled, "world": army.pos.world, "region": army.band.region,
		"pos": army.pos.to_dict()})]


## The region nearest to [param cell] where people of [param race] live, but not region [param but]; null for none.
static func _nearest_with(map: RegionMap, race: String, cell: Vector2i, but: int = -1) -> RegionMap.Region:
	var nearest: RegionMap.Region = null
	var least: int = 1 << 30
	for index: int in map.list.size():
		var region: RegionMap.Region = map.list[index]
		if index == but or not region.free.has(race):
			continue
		var gap: int = maxi(absi(region.centre.x - cell.x), absi(region.centre.y - cell.y))
		if gap < least:
			least = gap
			nearest = region
	return nearest


# --- The lost ---

static func _lost_month(content: ContentDB, state: GameState, horde: HordeDef, army: ArmyState, home: SiteState, hunting: Dictionary[int, bool],
		rng: GameRng) -> Array[GameEvent]:
	var band: BandState = army.band
	var hunts: bool = band.errand == BandState.PROWL and not horde.hunt_ground.is_empty()
	if not hunts and band.errand != BandState.HOME:
		band.errand = BandState.WANDER
	var held: int = count(band.captives)
	if home != null and held > 0 and (not hunts or held * 2 >= army.size()):
		if band.errand != BandState.HOME:
			_go_home(band)
	if band.errand == BandState.HOME:
		if home == null:
			band.errand = BandState.WANDER
			return []
		if army.pos.equals(home.pos) or (held == 0 and Bands._gap(army.pos, home.pos) <= horde.radius):
			_deliver(army, home)
			band.errand = BandState.WANDER
			band.goal = null
			band.lose_way()
			return []
		band.goal = home.pos.duplicate_pos()
		return Gatherers._walk(content, state, army)
	var struck: Array[GameEvent] = _strike(content, state, army, horde.prey_kinds(hunts))
	if not struck.is_empty() or army.attack_target != null:
		return struck
	if hunts:
		return _hunt(content, state, horde, army, home, rng)
	if home != null and not hunting.has(home.id) and army.size() >= horde.lost_size.x:
		hunting[home.id] = true
		if _go_hunting(content, state, horde, army, rng):
			return Gatherers._walk(content, state, army)
	if rng.range_int(1, 100) > horde.moves:
		return []
	if band.goal == null or band.goal.equals(army.pos):
		var deep: bool = rng.range_int(1, 100) <= horde.deep_percent
		var middle: WorldPos = home.pos if home != null and home.pos.world == army.pos.world else army.pos
		band.goal = _free_ground(content, state, rng, middle, horde.deep_radius if deep else horde.radius, horde.deep_ground if deep else horde.ground)
	return _drift(content, state, army)


## One of the lost packs goes into the nearest ground where the Naga gather. False when there is none it can get to.
static func _go_hunting(content: ContentDB, state: GameState, horde: HordeDef, army: ArmyState, rng: GameRng) -> bool:
	var costs: Dictionary[String, int] = Bands._costs(content, army)
	var map: WorldMap = state.worlds[army.pos.world]
	var suits: PackedByteArray = map.flags_of(horde.hunt_ground)
	var nearest: int = horde.hunt_reach + 1
	var there: Array[Vector2i] = []
	for y: int in range(maxi(army.pos.cell.y - horde.hunt_reach, 0), mini(army.pos.cell.y + horde.hunt_reach + 1, map.height)):
		for x: int in range(maxi(army.pos.cell.x - horde.hunt_reach, 0), mini(army.pos.cell.x + horde.hunt_reach + 1, map.width)):
			if suits[map.tiles[y * map.width + x]] == 0 or not Landmass.joined(content, map, costs, army.pos.cell, Vector2i(x, y)):
				continue
			var gap: int = maxi(absi(x - army.pos.cell.x), absi(y - army.pos.cell.y))
			nearest = mini(nearest, gap)
			there.append(Vector2i(x, y))
	var free: Array[Vector2i] = there.filter(func(cell: Vector2i) -> bool:
		return maxi(absi(cell.x - army.pos.cell.x), absi(cell.y - army.pos.cell.y)) <= nearest + WIDE and Bands._open(state, WorldPos.at(army.pos.world, cell), {}))
	if free.is_empty():
		return false
	army.band.errand = BandState.PROWL
	army.band.goal = WorldPos.at(army.pos.world, free[rng.range_int(0, free.size() - 1)])
	army.band.idle = rng.range_int(horde.hunt_stay.x, horde.hunt_stay.y)
	army.band.lose_way()
	return true


## Far from home: on the way there, then from place to place, until its time is over or hardly anybody is left.
static func _hunt(content: ContentDB, state: GameState, horde: HordeDef, army: ArmyState, home: SiteState, rng: GameRng) -> Array[GameEvent]:
	var band: BandState = army.band
	var there: bool = horde.hunt_ground.has(state.worlds[army.pos.world].terrain_at(army.pos.cell))
	band.idle -= 1 if there else 0
	if home != null and (band.idle <= 0 or army.size() * 2 < horde.lost_size.x):
		_go_home(band)
		return []
	if band.goal != null and not band.goal.equals(army.pos):
		var way: Array[GameEvent] = Gatherers._walk(content, state, army)
		if way.is_empty():
			band.idle -= 1
		return way
	band.goal = _free_ground(content, state, rng, army.pos, horde.radius, horde.hunt_ground)
	band.lose_way()
	return _drift(content, state, army)


## [param army] goes for the nearest enemy of one of [param kinds]' grounds that is not too strong for it, and takes sites there that nobody guards. Nothing when there is none.
static func _strike(content: ContentDB, state: GameState, army: ArmyState, kinds: Array[FactionDef.Warband]) -> Array[GameEvent]:
	var near: Rect2i = Rect2i(army.pos.cell - Vector2i.ONE * Warbands.SCENT, Vector2i.ONE * (Warbands.SCENT * 2 + 1))
	# Most months nobody else is anywhere near.
	if state.armies_within(army.pos.world, near).all(func(other: ArmyState) -> bool: return other.owner == army.owner or (other.owner < 0 and other.band == null)) \
			and state.sites_within(army.pos.world, near).all(func(site: SiteState) -> bool: return site.owner < 0 or site.owner == army.owner):
		return []
	for kind: FactionDef.Warband in kinds:
		var prey: WorldPos = Warbands._prey(content, state, army, kind)
		var move: Bands.Move = Bands._walk_to(content, state, army, prey, {}) if prey != null else null
		if move == null:
			continue
		army.band.lose_way()
		var events: Array[GameEvent] = Bands._carry_out(state, move)
		if move.target == null and army.pos.equals(prey):
			events.append_array(ConquestRules.enter(content, state, army))
		return events
	return []


## A few steps toward [member BandState.goal], each to the free tile beside that is nearest to it: nobody among the lost looks for a way around.
static func _drift(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	if band.goal == null or band.goal.world != army.pos.world:
		return []
	var costs: Dictionary[String, int] = Bands._costs(content, army)
	var map: WorldMap = state.worlds[army.pos.world]
	var move: Bands.Move = Bands.Move.new()
	move.army = army
	var at: Vector2i = army.pos.cell
	while at != band.goal.cell:
		var best: Vector2i = at
		var least: int = at.distance_squared_to(band.goal.cell)
		for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
			var next: Vector2i = at + step
			var away: int = next.distance_squared_to(band.goal.cell)
			if away >= least or not map.in_bounds(next):
				continue
			var cost: int = costs[map.terrain_at(next)]
			if cost > 0 and move.cost + cost <= army.ap and Bands._open(state, WorldPos.at(army.pos.world, next), {}):
				best = next
				least = away
		if best == at:
			break
		move.cost += costs[map.terrain_at(best)]
		move.path.append(best)
		at = best
	if move.path.is_empty():
		# Something is in the way: they turn to somewhere else.
		band.goal = null
		return []
	return Bands._carry_out(state, move)


# --- Battles ---

## After a battle, before the dead are taken away: the captives of the beaten go home, and those of the horde who won drag off a part of the
## fallen whose people live in this sea ([param dead]: unit ids).
static func after_battle(content: ContentDB, state: GameState, winners: Array[ArmyState], losers: Array[ArmyState], dead: Array[int]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in losers:
		if army.band != null and not army.band.captives.is_empty():
			events.append(set_free(state, army.band.captives, army.pos, army.owner, winners[0].owner if not winners.is_empty() else GameState.NEUTRAL))
	for army: ArmyState in winners:
		var horde: HordeDef = of(content, state.players[army.owner]) if army.owner >= 0 else null
		var home: SiteState = state.site_at(army.pos) if horde != null and army.band == null else null
		if horde == null or (army.band == null and (home == null or home.owner != army.owner or not horde.homes.has(home.def_id))):
			continue
		var map: RegionMap = Population.on(state, army.pos.world)
		if map == null:
			return events
		var fell: Dictionary[int, bool] = {}
		for unit_id: int in dead:
			fell[unit_id] = true
		var held: Dictionary[String, int] = army.band.captives if army.band != null else home.captives
		var room: int = army.size() - count(held) if army.band != null else 1 << 20
		var caught: Dictionary[String, int] = {}
		for loser: ArmyState in losers:
			for unit: UnitState in loser.units:
				var race: String = Population.race_of(content, content.get_unit(unit.def_id)) if fell.has(unit.id) else ""
				if not race.is_empty() and _nearest_with(map, race, army.pos.cell) != null:
					caught[race] = (caught[race] if caught.has(race) else 0) + 1
		for race: String in caught:
			var some: int = mini(floori(caught[race] * horde.catches / 100.0), room)
			if some > 0:
				room -= some
				held[race] = (held[race] if held.has(race) else 0) + some
		# Nobody can be dragged off twice.
		break
	return events


## The [param captives] are free: they go to the nearest region where their people live. [param victor]: who freed them.
static func set_free(state: GameState, captives: Dictionary[String, int], from: WorldPos, by: int, victor: int) -> GameEvent:
	var map: RegionMap = Population.on(state, from.world)
	var freed: Dictionary[String, int] = {}
	for race: String in captives:
		var region: RegionMap.Region = _nearest_with(map, race, from.cell) if map != null else null
		if region != null:
			region.free[race] += captives[race]
			freed[race] = captives[race]
	captives.clear()
	return GameEvent.make(GameEvent.CAPTIVES_FREED, {"player": victor, "by": by, "freed": freed, "pos": from.to_dict()})

class_name Hive
extends RefCounted
## How the swarm in the corals ([Swarm]) lives and grows ([HiveDef]). Nothing of it comes from nothing:
##
## - Only a **queen** lays eggs ([member SiteState.eggs]). An egg hatches when there is food for it ([member SiteState.store]): a little for the small,
##   much for the great, and the more a nest has eaten in all, the greater what it can raise. Without food the eggs wait.
## - **Food** comes from farms near the nest, from the animals its patrols kill, and from raids on the coasts ([Bands]), to which a nest sends only
##   when it is hungry.
## - Those a nest does not need walk to the spires in groups, to the one with the fewest.
## - In each nest one **royal egg** is fed for two years. The new queen leaves with a large guard and founds a nest of her own, in an abandoned one
##   when there is one near. There is a limit to how many queens there are.
## - A nest that lost its queen is abandoned when its last egg has hatched. Its soldiers become a lone squad and search the corals for another queen.
## - Where a nest is too far from the next spire a herald raises a new one by a ritual, now and then. It takes food, and part of his soldiers go there.
##
## Whoever takes a nest takes its eggs as food ([method take_eggs]).

## Tiles looked at for a place to walk to.
const TRIES: int = 30
## How far a lone squad walks to its next place, in tiles.
const ROAM: int = 24
## How many months of walking a queen and those who look for one plan ahead.
const FAR_MONTHS: int = 48


## The hive of the swarm; null when it has none.
static func of(content: ContentDB) -> HiveDef:
	var band: BandDef = Swarm.band_of(content)
	return band.swarm.hive if band != null else null


## Whether a site of kind [param site_id] grows by eggs and food here, not like other lairs.
static func rules(content: ContentDB, site_id: String) -> bool:
	var band: BandDef = Swarm.band_of(content)
	return band != null and band.swarm.hive != null and (band.swarm.nests.has(site_id) or site_id == band.swarm.spire)


## Every nest has its queen, eggs and food from the start, and lone squads roam the corals.
static func start(content: ContentDB, state: GameState, world: int) -> void:
	var band: BandDef = Swarm.band_of(content)
	if band == null or band.swarm.hive == null:
		return
	var hive: HiveDef = band.swarm.hive
	var homes: Array[SiteState] = Swarm.homes_of(state, band.swarm, world)
	for nest: SiteState in _nests(band.swarm, homes):
		var guard: ArmyState = Bands.guard_of(state, nest)
		if guard == null:
			continue
		guard.units.append(UnitState.create(state.new_id(), content.get_unit(hive.queen)))
		nest.eggs = hive.eggs_start
		feed(nest, hive.food_start)
		for _squad: int in hive.squads_each if not hive.squad_units.is_empty() else 0:
			var at: WorldPos = _place(content, state, band.swarm.ground, world, homes, hive.squad_sight + 1)
			if at != null:
				var units: Dictionary[String, int] = hive.squad_units[state.rng.range_int(0, hive.squad_units.size() - 1)]
				_appear(content, state, at, units).band = BandState.create(hive.squad, -1, BandState.WANDER)


## [param nest] gets [param food].
static func feed(nest: SiteState, food: int) -> void:
	nest.store += food
	nest.eaten += food


## Whether the nest [param site] sends raiders to the coasts: always, unless it lives by these rules and
## has enough to eat: it is hungry when half its place is full of eggs that wait for food.
static func raids(content: ContentDB, site: SiteState) -> bool:
	if not rules(content, site.def_id):
		return true
	var hive: HiveDef = of(content)
	return site.store < hive.hungry and (site.eggs * 2 >= hive.eggs_most or site.eggs == 0)


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var band: BandDef = Swarm.band_of(content)
	if band == null or band.swarm.hive == null or not state.roaming:
		return events
	for world: int in state.worlds.size():
		if state.worlds[world].above < 0:
			continue
		var homes: Array[SiteState] = Swarm.homes_of(state, band.swarm, world)
		if homes.is_empty():
			continue
		var nests: Array[SiteState] = _nests(band.swarm, homes)
		_harvest(state, band.swarm.hive, world, nests)
		var room: int = Bands._most(content, state, world, band.swarm.hive.queens_most) - queens_on(state, band.swarm.hive, world)
		for nest: SiteState in nests:
			var queens: Array[GameEvent] = []
			room -= _month_of(content, state, band, nest, homes, room, queens)
			events.append_array(queens)
		events.append_array(_ritual(content, state, band, world, homes))
	return events


static func _nests(swarm: SwarmDef, homes: Array[SiteState]) -> Array[SiteState]:
	return homes.filter(func(site: SiteState) -> bool: return swarm.nests.has(site.def_id))


static func _nearest(sites: Array[SiteState], pos: WorldPos, within: int = 1 << 20) -> SiteState:
	var nearest: SiteState = null
	for site: SiteState in sites:
		var gap: int = Bands._gap(site.pos, pos)
		if gap <= within and (nearest == null or gap < Bands._gap(nearest.pos, pos)):
			nearest = site
	return nearest


## What the farms bring this month goes to the nest nearest to each.
static func _harvest(state: GameState, hive: HiveDef, world: int, nests: Array[SiteState]) -> void:
	for site: SiteState in state.sites_on(world):
		if site.def_id == hive.farm and site.owner < 0:
			var nest: SiteState = _nearest(nests, site.pos)
			if nest != null:
				feed(nest, hive.farm_food)


## A patrol of the swarm brings [param army]'s meat to the nest nearest to [param pos].
static func bring(swarm: SwarmDef, homes: Array[SiteState], army: ArmyState, pos: WorldPos) -> void:
	var nest: SiteState = _nearest(_nests(swarm, homes), pos)
	if nest != null and army.band.food > 0:
		feed(nest, army.band.food)
		army.band.food = 0


static func has_queen(hive: HiveDef, army: ArmyState) -> bool:
	return army != null and army.units.any(func(unit: UnitState) -> bool: return unit.def_id == hive.queen)


## How many queens live on world [param world], those on their way too.
static func queens_on(state: GameState, hive: HiveDef, world: int) -> int:
	var count: int = 0
	for army: ArmyState in state.armies_of(GameState.NEUTRAL, true):
		if army.pos.world == world and has_queen(hive, army):
			count += 1
	return count


## A month at [param nest], with room for [param room] more queens on its world; what happens goes to [param events]. Returns how many new queens left.
static func _month_of(content: ContentDB, state: GameState, band: BandDef, nest: SiteState, homes: Array[SiteState], room: int, events: Array[GameEvent]) -> int:
	var left: int = 0
	var hive: HiveDef = band.swarm.hive
	var guard: ArmyState = Bands.guard_of(state, nest)
	if guard == null:
		return left
	var ruled: bool = has_queen(hive, guard)
	if ruled:
		nest.eggs = mini(nest.eggs + hive.laid, hive.eggs_most)
		left = 1 if room > 0 and _royal(content, state, band, nest, guard, homes) else 0
	var saved: int = _build_farm(content, state, hive, nest)
	if _lacks_spire(content, state, band.swarm, nest, homes):
		saved = maxi(saved, hive.ritual_food)
	var before: int = guard.units.size()
	_hatch(content, state, band, nest, guard, saved)
	if guard.units.size() > before:
		events.append(GameEvent.make(GameEvent.LAIR_GREW, {"site": nest.id, "units": guard.units.size()}))
	if not ruled and nest.eggs <= 0:
		_abandon(hive, nest, guard)
		return left
	_send_on(content, state, band.swarm, nest, guard, homes)
	return left


## The royal egg is fed; when its time has come the new queen leaves, if there is a place for another nest. Whether she did.
static func _royal(content: ContentDB, state: GameState, band: BandDef, nest: SiteState, guard: ArmyState, homes: Array[SiteState]) -> bool:
	var hive: HiveDef = band.swarm.hive
	if nest.royal < hive.royal_months:
		if nest.store >= hive.royal_food:
			nest.store -= hive.royal_food
			nest.royal += 1
		return false
	var going: Array[UnitState] = _pick(guard, hive.escort)
	if going.size() * 2 < _total(hive.escort):
		# Not without a guard worth the name: some come from the nearest spire.
		var spire: SiteState = _nearest(homes.filter(func(site: SiteState) -> bool: return site.def_id == band.swarm.spire), nest.pos, band.swarm.calls)
		var others: ArmyState = Bands.guard_of(state, spire) if spire != null else null
		if others != null and others.units.size() > _total(hive.escort) * 2:
			for unit: UnitState in _pick(others, hive.escort):
				others.units.erase(unit)
				guard.units.append(unit)
				if not going.has(unit):
					going.append(unit)
	if going.size() * 2 < _total(hive.escort):
		return false
	var place: WorldPos = _place_for_nest(content, state, band, nest.pos, homes)
	if place == null:
		return false
	nest.royal = 0
	var army: ArmyState = Swarm._leave(content, state, hive.queen_band, nest, guard, going)
	army.units.append(UnitState.create(state.new_id(), content.get_unit(hive.queen)))
	army.rest(content)
	army.band.errand = BandState.QUEEN
	army.band.goal = place
	return true


static func _total(units: Dictionary[String, int]) -> int:
	var total: int = 0
	for unit_id: String in units:
		total += units[unit_id]
	return total


## Those of [param guard] who go when these [param units] are wanted, as far as it has them.
static func _pick(guard: ArmyState, units: Dictionary[String, int]) -> Array[UnitState]:
	var left: Dictionary[String, int] = units.duplicate()
	var found: Array[UnitState] = []
	for unit: UnitState in guard.units:
		if left.has(unit.def_id) and left[unit.def_id] > 0:
			left[unit.def_id] -= 1
			found.append(unit)
	return found


## Eggs hatch while there is food for what comes out of them and room for it. What the nest saves for something it builds ([param saved]) is not touched.
static func _hatch(content: ContentDB, state: GameState, band: BandDef, nest: SiteState, guard: ArmyState, saved: int) -> void:
	for _egg: int in band.swarm.hive.hatch_most:
		if nest.eggs <= 0 or band.brood == null or guard.units.size() >= band.brood.most:
			return
		var kind: BandDef.Kind = Broods._raising(state, nest, guard, band.brood)
		if kind == null or nest.store < kind.food + saved:
			return
		nest.store -= kind.food
		nest.eggs -= 1
		nest.raising = ""
		guard.units.append(UnitState.create(state.new_id(), content.get_unit(kind.unit)))


## Those the nest does not need go to the spire with the fewest around.
static func _send_on(content: ContentDB, state: GameState, swarm: SwarmDef, nest: SiteState, guard: ArmyState, homes: Array[SiteState]) -> void:
	var hive: HiveDef = swarm.hive
	var free: Array[UnitState] = guard.units.filter(func(unit: UnitState) -> bool: return unit.def_id != hive.queen)
	if free.size() < hive.keep + hive.group:
		return
	var goal: SiteState = null
	var fewest: int = hive.spire_most
	for site: SiteState in homes:
		var there: ArmyState = Bands.guard_of(state, site)
		var count: int = there.units.size() if there != null else 0
		if site.def_id == swarm.spire and Bands._gap(site.pos, nest.pos) <= swarm.calls and count < fewest:
			goal = site
			fewest = count
	if goal == null:
		return
	# The oldest go first; of the great ones some stay.
	var army: ArmyState = Swarm._leave(content, state, hive.warband, nest, guard, free.slice(0, free.size() - hive.keep))
	army.band.home = goal.id
	army.band.errand = BandState.HOME


## Nobody lays eggs here any more: the nest falls silent, and those who are left look for another queen.
static func _abandon(hive: HiveDef, nest: SiteState, guard: ArmyState) -> void:
	Broods.forget(nest)
	if hive.abandoned.is_empty():
		return
	nest.def_id = hive.abandoned
	guard.band = BandState.create(hive.squad, -1, BandState.WANDER)


## Whoever takes [param nest] with [param army] eats its eggs, or lets them be eaten. Returns the event; null when there were none.
static func take_eggs(state: GameState, nest: SiteState, army: ArmyState) -> GameEvent:
	if nest.eggs <= 0 or army.owner < 0:
		return null
	var food: int = nest.eggs
	Economy.add(state.players[army.owner], {"food": food})
	return GameEvent.make(GameEvent.EGGS_TAKEN, {"player": army.owner, "site": nest.id, "food": food, "pos": nest.pos.to_dict()})


# --- Building ---

## A farm near [param nest] when it has fewer than it may and the food for it. Returns how much food it saves for one; 0 when it needs none or has no
## room for it.
static func _build_farm(content: ContentDB, state: GameState, hive: HiveDef, nest: SiteState) -> int:
	if hive.farm.is_empty():
		return 0
	var near: Array[SiteState] = state.sites_within(nest.pos.world, Bands._square(nest.pos.cell, hive.farm_near.y))
	if near.filter(func(site: SiteState) -> bool: return site.def_id == hive.farm and site.owner < 0).size() >= hive.farms_each:
		return 0
	var free: Array[WorldPos] = []
	for cell: Vector2i in _around(nest.pos.cell, hive.farm_near.x, hive.farm_near.y):
		var pos: WorldPos = WorldPos.at(nest.pos.world, cell)
		if _is_free(state, pos, hive.farm_ground) and state.sites_within(pos.world, Bands._square(cell, 1)).is_empty():
			if nest.store < hive.farm_cost:
				# There is room: that is all it needs to know for now.
				return hive.farm_cost
			free.append(pos)
	if free.is_empty():
		return 0
	nest.store -= hive.farm_cost
	var at: WorldPos = free[state.rng.range_int(0, free.size() - 1)]
	_found(content, state, hive.farm, at)
	_appear(content, state, at, hive.farm_guard)
	return 0


static func _found(content: ContentDB, state: GameState, site_id: String, pos: WorldPos) -> SiteState:
	var site: SiteState = SiteState.create(state.new_id(), content.get_site(site_id), pos.duplicate_pos())
	site.looted = true
	state.sites[site.id] = site
	return site


static func _appear(content: ContentDB, state: GameState, pos: WorldPos, units: Dictionary[String, int]) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = GameState.NEUTRAL
	army.pos = pos.duplicate_pos()
	for unit_id: String in units:
		for _one: int in units[unit_id]:
			army.units.append(UnitState.create(state.new_id(), content.get_unit(unit_id)))
	state.armies[army.id] = army
	army.rest(content)
	return army


## All tiles from [param least] to [param most] away from [param cell].
static func _around(cell: Vector2i, least: int, most: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for dy: int in range(-most, most + 1):
		for dx: int in range(-most, most + 1):
			if maxi(absi(dx), absi(dy)) >= least:
				found.append(cell + Vector2i(dx, dy))
	return found


static func _is_free(state: GameState, pos: WorldPos, ground: PackedStringArray) -> bool:
	var map: WorldMap = state.worlds[pos.world]
	return map.in_bounds(pos.cell) and ground.has(map.terrain_at(pos.cell)) and state.site_at(pos) == null and state.armies_at(pos).is_empty()


## A free tile of [param ground] at least [param apart] tiles from all [param homes]; null when none was found.
static func _place(_content: ContentDB, state: GameState, ground: PackedStringArray, world: int, homes: Array[SiteState], apart: int) -> WorldPos:
	var map: WorldMap = state.worlds[world]
	for _try: int in TRIES * 8:
		var pos: WorldPos = WorldPos.at(world, Vector2i(state.rng.range_int(0, map.width - 1), state.rng.range_int(0, map.height - 1)))
		if _is_free(state, pos, ground) and _nearest(homes, pos, apart - 1) == null:
			return pos
	return null


## Where a queen from [param from] founds her nest: the nearest abandoned one she can get to, else reef far enough from every nest. Null for nowhere.
static func _place_for_nest(content: ContentDB, state: GameState, band: BandDef, from: WorldPos, homes: Array[SiteState]) -> WorldPos:
	var hive: HiveDef = band.swarm.hive
	var nests: Array[SiteState] = _nests(band.swarm, homes)
	var costs: Dictionary[String, int] = _costs_of(content, hive.queen)
	var map: WorldMap = state.worlds[from.world]
	var bound: Array[WorldPos] = []
	for army: ArmyState in state.armies_of(GameState.NEUTRAL, true):
		if army.band != null and army.band.def_id == hive.queen_band and army.band.goal != null:
			bound.append(army.band.goal)
	var suits: Callable = func(pos: WorldPos) -> bool:
		return not bound.any(func(other: WorldPos) -> bool: return Bands._gap(other, pos) < hive.nest_apart) \
			and state.armies_at(pos).all(func(army: ArmyState) -> bool: return army.owner < 0) and Landmass.joined(content, map, costs, from.cell, pos.cell)
	var old: SiteState = null
	for site: SiteState in state.sites_on(from.world):
		if site.def_id == hive.abandoned and site.owner < 0 and Bands._gap(site.pos, from) <= hive.nest_reach * 2 and suits.call(site.pos) \
				and (old == null or Bands._gap(site.pos, from) < Bands._gap(old.pos, from)):
			old = site
	if old != null:
		return old.pos.duplicate_pos()
	var free: Array[WorldPos] = []
	for cell: Vector2i in _around(from.cell, hive.nest_apart, hive.nest_reach):
		var pos: WorldPos = WorldPos.at(from.world, cell)
		if _is_free(state, pos, hive.nest_ground) and _nearest(nests, pos, hive.nest_apart - 1) == null \
				and state.sites_within(pos.world, Bands._square(cell, 1)).is_empty():
			free.append(pos)
	while not free.is_empty():
		var index: int = state.rng.range_int(0, free.size() - 1)
		if suits.call(free[index]):
			return free[index]
		free.remove_at(index)
	return null


static func _costs_of(content: ContentDB, unit_id: String) -> Dictionary[String, int]:
	var one: ArmyState = ArmyState.new()
	one.units.append(UnitState.create(-1, content.get_unit(unit_id)))
	return Bands._costs(content, one)


## Whether [param nest] stands too far from every spire, and a herald lives who could raise one.
static func _lacks_spire(content: ContentDB, state: GameState, swarm: SwarmDef, nest: SiteState, homes: Array[SiteState]) -> bool:
	var spires: Array[SiteState] = homes.filter(func(site: SiteState) -> bool: return site.def_id == swarm.spire)
	return _nearest(spires, nest.pos, swarm.hive.spire_gap) == null and spires.size() < Bands._most(content, state, nest.pos.world, swarm.hive.spires_most) \
		and spires.any(func(site: SiteState) -> bool:
			var guard: ArmyState = Bands.guard_of(state, site)
			return guard != null and guard.units.any(func(unit: UnitState) -> bool: return unit.def_id == swarm.herald))


## Where a nest has no spire near a herald may raise one: food of the nests, part of his soldiers, one a month in all.
static func _ritual(content: ContentDB, state: GameState, band: BandDef, world: int, homes: Array[SiteState]) -> Array[GameEvent]:
	var hive: HiveDef = band.swarm.hive
	var swarm: SwarmDef = band.swarm
	var spires: Array[SiteState] = homes.filter(func(site: SiteState) -> bool: return site.def_id == swarm.spire)
	if spires.size() >= Bands._most(content, state, world, hive.spires_most):
		return []
	var caller: SiteState = null
	for site: SiteState in spires:
		var guard: ArmyState = Bands.guard_of(state, site)
		if guard != null and guard.units.size() > hive.ritual_units * 2 and guard.units.any(func(unit: UnitState) -> bool: return unit.def_id == swarm.herald):
			caller = site
	if caller == null or state.rng.range_int(1, 100) > hive.ritual_chance:
		return []
	for nest: SiteState in _nests(swarm, homes):
		if nest.store < hive.ritual_food or _nearest(spires, nest.pos, hive.spire_gap) != null:
			continue
		var free: Array[WorldPos] = []
		for cell: Vector2i in _around(nest.pos.cell, 2, hive.spire_gap - 1):
			var pos: WorldPos = WorldPos.at(world, cell)
			if _is_free(state, pos, hive.nest_ground) and _nearest(spires, pos, hive.spire_apart) == null and state.sites_within(world, Bands._square(cell, 1)).is_empty():
				free.append(pos)
		if free.is_empty():
			continue
		nest.store -= hive.ritual_food
		var spire: SiteState = _found(content, state, swarm.spire, free[state.rng.range_int(0, free.size() - 1)])
		var court: ArmyState = Bands.guard_of(state, caller)
		var going: Array[UnitState] = court.units.filter(func(unit: UnitState) -> bool: return not swarm.stays.has(unit.def_id)).slice(0, hive.ritual_units)
		var army: ArmyState = Swarm._leave(content, state, hive.warband, caller, court, going)
		army.band.home = spire.id
		army.band.errand = BandState.HOME
		return [GameEvent.make(GameEvent.CAMP_FOUNDED, {"site": spire.id, "band": band.id, "pos": spire.pos.to_dict()})]
	return []


# --- On the way ---

## What a group of the hive ([param army]) does this month, when it is none that patrols or marches. Null: it is none of these.
static func walk(content: ContentDB, state: GameState, band: BandDef, army: ArmyState, homes: Array[SiteState], taken: Dictionary[Vector3i, bool]) -> Array[GameEvent]:
	var hive: HiveDef = band.swarm.hive
	if army.band.def_id == hive.queen_band:
		return _found_nest(content, state, band, army, homes, taken)
	if army.band.def_id == hive.squad:
		return _search(content, state, band, army, homes, taken)
	return Swarm._go_home(content, state, army, homes, taken)


## Whether [param army] follows only its own errand, whoever enters the land: a new queen on her way.
static func minds_itself(content: ContentDB, army: ArmyState) -> bool:
	var hive: HiveDef = of(content)
	return hive != null and army.band.def_id == hive.queen_band


static func _found_nest(content: ContentDB, state: GameState, band: BandDef, army: ArmyState, homes: Array[SiteState], taken: Dictionary[Vector3i, bool]) -> Array[GameEvent]:
	var hive: HiveDef = band.swarm.hive
	if not has_queen(hive, army):
		return Swarm._go_home(content, state, army, homes, taken)
	var goal: WorldPos = army.band.goal
	var there: SiteState = state.site_at(goal) if goal != null else null
	if goal == null or (there != null and (there.def_id != hive.abandoned or there.owner >= 0)) \
			or state.armies_at(goal).any(func(other: ArmyState) -> bool: return other.owner >= 0):
		goal = _place_for_nest(content, state, band, army.pos, homes)
		army.band.goal = goal
		if goal == null:
			return Swarm._go_home(content, state, army, homes, taken)
	var events: Array[GameEvent] = []
	if Bands._gap(army.pos, goal) > 1:
		events = Swarm._go(content, state, army, goal, taken, FAR_MONTHS)
		if events.is_empty():
			# No way there after all: another place next month.
			army.band.goal = null
	if Bands._gap(army.pos, goal) > 1:
		return events
	var nest: SiteState = state.site_at(goal)
	if nest == null:
		nest = _found(content, state, band.swarm.nests[0], goal)
	else:
		nest.def_id = band.swarm.nests[0]
		nest.cleared = false
	army.pos = nest.pos.duplicate_pos()
	for other: ArmyState in state.armies_at(nest.pos).duplicate():
		if other != army and other.owner < 0 and (other.band == null or other.band.def_id == hive.squad):
			# Those who waited here for a queen.
			army.units.append_array(other.units)
			state.remove_army(other.id)
	army.band = null
	nest.eggs = 0
	nest.royal = 0
	nest.raising = ""
	nest.store = 0
	nest.eaten = 0
	feed(nest, hive.food_start)
	events.append(GameEvent.make(GameEvent.CAMP_FOUNDED, {"site": nest.id, "band": band.id, "pos": nest.pos.to_dict()}))
	return events


## A lone squad walks about in the corals until it finds a nest with a queen.
static func _search(content: ContentDB, state: GameState, band: BandDef, army: ArmyState, homes: Array[SiteState], taken: Dictionary[Vector3i, bool]) -> Array[GameEvent]:
	var hive: HiveDef = band.swarm.hive
	var ruled: Array[SiteState] = _nests(band.swarm, homes).filter(func(site: SiteState) -> bool: return has_queen(hive, Bands.guard_of(state, site)))
	var nest: SiteState = _nearest(ruled, army.pos, hive.squad_sight)
	if nest != null:
		army.band.home = nest.id
		return Swarm._go_home(content, state, army, ruled, taken)
	if army.band.goal == null or Bands._gap(army.pos, army.band.goal) <= 1 or not state.armies_at(army.band.goal).is_empty():
		army.band.goal = null
		var map: WorldMap = state.worlds[army.pos.world]
		var costs: Dictionary[String, int] = Bands._costs(content, army)
		for _try: int in TRIES:
			var pos: WorldPos = WorldPos.at(army.pos.world, army.pos.cell + Vector2i(state.rng.range_int(-ROAM, ROAM), state.rng.range_int(-ROAM, ROAM)))
			if _is_free(state, pos, band.swarm.ground) and Landmass.joined(content, map, costs, army.pos.cell, pos.cell):
				army.band.goal = pos
				break
		if army.band.goal == null:
			return []
	var events: Array[GameEvent] = Swarm._go(content, state, army, army.band.goal, taken, FAR_MONTHS)
	if events.is_empty():
		army.band.goal = null
	return events


## The patrol [param army] goes for animals it sees on the swarm's land and can kill. Those it reaches are eaten, at some cost. Returns the events of its
## way; null when there is nothing to hunt.
static func hunt(content: ContentDB, state: GameState, swarm: SwarmDef, army: ArmyState, homes: Array[SiteState], taken: Dictionary[Vector3i, bool]) -> Variant:
	if army.band.food > 0:
		return null
	var own: float = NpcFactions.power_of(content, [army])
	var prey: ArmyState = null
	for other: ArmyState in state.armies_within(army.pos.world, Bands._square(army.pos.cell, swarm.sight)):
		if other.owner < 0 and Bands.is_animals(content, other) and Swarm.is_theirs(state, swarm, homes, other.pos) \
				and own >= swarm.hive.hunt_odds * NpcFactions.power_of(content, [other]) and (prey == null or Bands._gap(other.pos, army.pos) < Bands._gap(prey.pos, army.pos)):
			prey = other
	if prey == null:
		return null
	var events: Array[GameEvent] = []
	if Bands._gap(prey.pos, army.pos) > 1:
		events = Swarm._go(content, state, army, _beside(state, prey.pos, army.pos, taken), taken)
	if Bands._gap(prey.pos, army.pos) > 1:
		return events
	var meat: int = 0
	for unit: UnitState in prey.units:
		meat += unit.hp
	army.band.food = mini(ceili(meat / float(swarm.hive.meat_part)), swarm.hive.meat_most)
	var lost: int = floori(NpcFactions.power_of(content, [prey]) / maxf(own, 1.0) * army.units.size() * swarm.hive.hunt_losses / 100.0)
	for _one: int in mini(lost, army.units.size() - 1):
		var weakest: UnitState = army.units[0]
		for unit: UnitState in army.units:
			weakest = unit if content.get_unit(unit.def_id).power() < content.get_unit(weakest.def_id).power() else weakest
		army.units.erase(weakest)
	state.remove_army(prey.id)
	return events


## The free tile beside [param pos] nearest to [param from]; [param pos] itself when there is none.
static func _beside(state: GameState, pos: WorldPos, from: WorldPos, taken: Dictionary[Vector3i, bool]) -> WorldPos:
	var best: WorldPos = pos
	for offset: Vector2i in Battlefield.NEIGHBOURS:
		var at: WorldPos = WorldPos.at(pos.world, pos.cell + offset)
		if state.worlds[pos.world].in_bounds(at.cell) and Bands._open(state, at, taken) and (best == pos or Bands._gap(at, from) < Bands._gap(best, from)):
			best = at
	return best

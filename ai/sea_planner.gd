class_name SeaPlanner
extends RefCounted
## How the AI player goes to sea ([Ships]): it has a dock built beside its home, ships for its strongest army, and sends that army over the water
## when what it finds on another coast is worth more, for the months it takes, than anything it can walk to.
##
## It keeps no plan: every month each army looks anew at what is best from where it stands. An army goes aboard ships of its player that wait with
## room for all of it, sails to the coast nearest to its target, lands or attacks from the ship, and walks on from there. Without a target it
## sails home. Everything goes through ordinary commands.

## How many months a voyage takes at most, and how far inland (tiles) from the water it looks for targets.
const MONTHS: int = 8
const INLAND: int = 3
## So far inland its home may lie for an army that sails back there.
const HOME_FAR: int = 9
## So many months more than the way itself a voyage counts: going aboard and landing.
const OVERHEAD: float = 1.5
## A voyage has to be worth so many times as much as the best target on foot.
const BETTER: float = 1.25
## An army too big for the ships that wait goes with as many as they carry, at least so many places' worth, when one of its sites lies so near the
## ships that the others guard it meanwhile.
const LEAST_PARTY: int = 15
const GUARD_NEAR: int = 3
## An enemy army so many months' walk away keeps an army from going to sea.
const ALARM: int = 1
## A ship is built only for a target that would take at least so many times as long on foot.
const FASTER: float = 1.5
## It has a dock built once it has so many troops, within so many tiles of one of its sites, beside water of so many tiles. What the dock is worth to
## its builders.
const DOCK_TROOPS: int = 30
const DOCK_NEAR: int = 3
## At how many grounds on the sea it looks for a place to fish them from.
const GROUNDS_TRIED: int = 3
const OPEN_SEA: int = 150
const DOCK_WORTH: float = 60.0
## The most ships it has built.
const MOST_SHIPS: int = 4

## A way over the sea.
class Voyage:
	## Where it goes, the last tile of water, and where the army steps ashore: the target itself when that lies on the coast.
	var target: Vector3i = ConquestBot.NOWHERE
	var water: Vector3i = ConquestBot.NOWHERE
	var ashore: Vector3i = ConquestBot.NOWHERE
	var months: float = 0.0
	var score: float = 0.0
	## Every tile of water reached from where it starts.
	var sea: Pathfinder.Reach = null


# --- Voyages ---

## The water around [param from] as ships of pace [param pace] reach it in [constant MONTHS] months, past enemies.
static func _sea_from(core: GameCore, player_id: int, from: Vector3i, pace: int) -> Pathfinder.Reach:
	var graph: Pathfinder.Graph = MovementRules.graph_of(core.content, core.state)
	graph.costs = _ship_costs(core.content)
	graph.gates = {}
	var budget: int = pace * MONTHS
	return Pathfinder.reachable(graph, from, budget, MovementRules.blocked_for(core.content, core.state, player_id, MovementRules.around(graph, from, budget)))


static func _ship_costs(content: ContentDB) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = {}
	for terrain_id: String in content.terrain_order:
		costs[terrain_id] = content.terrain[terrain_id].move_cost if Ships.is_water(content.terrain[terrain_id]) else -1
	return costs


## Months to land for [param cell]: x for how many tiles inland it lies there, or a voyage without a target when no water near it is reached.
static func _landing(core: GameCore, trip: Voyage, cell: Vector2i, world: int, ship_pace: int, pace: int, far: int) -> bool:
	var map: WorldMap = core.state.worlds[world]
	var best: float = INF
	for ring: int in range(1, far + 1):
		for y: int in range(cell.y - ring, cell.y + ring + 1):
			for x: int in range(cell.x - ring, cell.x + ring + 1):
				if maxi(absi(x - cell.x), absi(y - cell.y)) != ring:
					continue
				var water: Vector3i = Vector3i(x, y, world)
				if water != trip.sea.start and not trip.sea.can_reach(water):
					continue
				var months: float = _cost(trip.sea, water) / float(ship_pace) + ring / float(pace)
				if months >= best:
					continue
				var step: Vector2i = _step_ashore(core, map, water, cell)
				if step.x < 0:
					continue
				best = months
				trip.water = water
				trip.ashore = Vector3i(step.x, step.y, world)
				trip.months = months
		if best < INF:
			return true
	return false


static func _cost(sea: Pathfinder.Reach, node: Vector3i) -> int:
	return 0 if node == sea.start else sea.cost_to(node)


## The tile beside [param water] nearest to [param cell] where an army can step ashore; (-1, -1) for none.
static func _step_ashore(core: GameCore, map: WorldMap, water: Vector3i, cell: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var least: int = 1000
	for step: Vector2i in Pathfinder.STRAIGHT + (Pathfinder.DIAGONAL if core.content.diagonal_movement else ([] as Array[Vector2i])):
		var to: Vector2i = Vector2i(water.x, water.y) + step
		if not map.in_bounds(to):
			continue
		var terrain: TerrainDef = core.content.get_terrain(map.terrain_at(to))
		var gap: int = maxi(absi(to.x - cell.x), absi(to.y - cell.y))
		if terrain != null and terrain.passable and gap < least:
			least = gap
			best = to
	return best


## The best target over the sea for an army of [param power] that sails from the tile of water [param from]; null for none.
static func voyage(core: GameCore, player_id: int, army: ArmyState, from: Vector3i, power: float, attack_players: bool) -> Voyage:
	var ship_pace: int = _ship_pace(core.content)
	var pace: int = _pace(core.content, army)
	var best: Voyage = null
	var sea: Pathfinder.Reach = _sea_from(core, player_id, from, ship_pace)
	var far: int = ship_pace * MONTHS + INLAND
	for site: SiteState in core.state.sites_within(from.z, Rect2i(from.x - far, from.y - far, far * 2 + 1, far * 2 + 1)):
		if site.hidden or not ConquestBot._willing(core, player_id, site.owner):
			continue
		var trip: Voyage = Voyage.new()
		trip.sea = sea
		# Cheap things first: whether one gets there at all, before what guards it.
		if not _landing(core, trip, site.pos.cell, from.z, ship_pace, pace, INLAND):
			continue
		var prospect: ConquestBot.Prospect = ConquestBot.prospect(core, player_id, site, power, attack_players)
		if prospect == null or (prospect.guard_power > 0.0 and prospect.joining >= prospect.guard_power * ConquestBot.SAFETY):
			continue
		trip.target = Pathfinder.node(site.pos)
		trip.score = prospect.score((trip.months + OVERHEAD) * pace)
		if best == null or trip.score > best.score:
			best = trip
	return best


static func _ship_pace(content: ContentDB) -> int:
	var slowest: int = 0
	for def: UnitDef in content.units.values():
		if def.carries > 0 and def.holds == 0:
			slowest = def.move if slowest == 0 else mini(slowest, def.move)
	return maxi(slowest, 1)


## How far [param army] walks in a month, without its ships.
static func _pace(content: ContentDB, army: ArmyState) -> int:
	return maxi((Ships._on_foot(content, army) if Ships.places(content, army) > 0 else army).max_ap(content), 1)


# --- Going aboard ---

## Whether any ships of [param player_id] wait for somebody.
static func ships_wait(core: GameCore, player_id: int) -> bool:
	return core.state.armies_of(player_id, true).any(func(army: ArmyState) -> bool: return Ships.adrift(core.content, army))


## Whether [param army] needs ships to go to sea and stands ashore.
static func can_embark(core: GameCore, army: ArmyState) -> bool:
	return army.owner >= 0 and not army.leaderless() and Ships.needs(core.content, army) > 0 and not Ships.on_water(core.content, core.state, army.pos)


## [param army] goes to the ships that wait for it when what it could reach with them is worth more than [param target], where it would walk along
## [param far]. Null when it had better walk.
static func embark(core: GameCore, player_id: int, army: ArmyState, far: Pathfinder.Reach, target: Vector3i, attack_players: bool) -> Command:
	var needed: int = Ships.needs(core.content, army)
	var berth: Vector3i = ConquestBot.NOWHERE
	var coast: Vector3i = ConquestBot.NOWHERE
	var least: int = 0
	var share: float = 1.0
	for waiting: ArmyState in core.state.armies_of(player_id, true):
		if not Ships.adrift(core.content, waiting) or waiting.pos.world != army.pos.world:
			continue
		var spare: int = Ships.spare_at(core.content, core.state, waiting.pos, player_id)
		if spare < needed and (spare < LEAST_PARTY or not _guarded(core, player_id, waiting.pos)):
			continue
		for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
			var beside: Vector3i = Pathfinder.node(waiting.pos) + Vector3i(step.x, step.y, 0)
			var way: int = 0 if beside == far.start else far.cost_to(beside)
			if way >= 0 and (berth == ConquestBot.NOWHERE or way < least):
				berth = Pathfinder.node(waiting.pos)
				coast = beside
				least = way
				share = minf(float(spare) / needed, 1.0)
	if berth == ConquestBot.NOWHERE:
		return null
	var power: float = ConquestBot._power_of(core, army) * share
	var trip: Voyage = voyage(core, player_id, army, berth, power, attack_players)
	if trip == null:
		return null
	# The way to the ship counts too.
	var pace: float = _pace(core.content, army)
	var worth: float = trip.score * (1.0 + (trip.months + OVERHEAD) * pace) / (1.0 + (trip.months + OVERHEAD) * pace + least)
	if worth <= _worth_on_foot(core, player_id, army, far, target, power, attack_players) * BETTER:
		return null
	var reach: Pathfinder.Reach = core.reach_of(army.id)
	# The whole of an army too big cannot; those who go can, once it stands beside the ships ([method lighten]).
	if reach.can_reach(berth) or (share < 1.0 and coast == far.start):
		return MoveCommand.create(player_id, army.id, Pathfinder.pos_of(berth))
	var goal: Vector3i = far.start
	for step: Vector3i in far.path_to(coast) if coast != far.start else ([] as Array[Vector3i]):
		if reach.can_reach(step):
			goal = step
	return MoveCommand.create(player_id, army.id, Pathfinder.pos_of(goal)) if goal != far.start else null


## Whether a site of [param player_id] lies near [param pos].
static func _guarded(core: GameCore, player_id: int, pos: WorldPos) -> bool:
	return core.state.sites_within(pos.world, Rect2i(pos.cell - Vector2i.ONE * GUARD_NEAR, Vector2i.ONE * (GUARD_NEAR * 2 + 1))).any(func(site: SiteState) -> bool:
		return site.owner == player_id)


## Before [param army] goes aboard with [param aboard], those the ships have no room for stay on the shore, the cheapest troops first.
static func lighten(core: GameCore, army: ArmyState, aboard: Command) -> Array[GameEvent]:
	var move: MoveCommand = aboard as MoveCommand
	if move == null or not Ships.on_water(core.content, core.state, move.target):
		return []
	var over: int = Ships.needs(core.content, army) - Ships.spare_at(core.content, core.state, move.target, army.owner)
	if over <= 0:
		return []
	var troops: Array[UnitState] = army.units.filter(func(unit: UnitState) -> bool: return not core.content.get_unit(unit.def_id).commander)
	troops.sort_custom(func(a: UnitState, b: UnitState) -> bool:
		var one: float = core.content.get_unit(a.def_id).power()
		var other: float = core.content.get_unit(b.def_id).power()
		return one < other or (one == other and a.id < b.id))
	var staying: Array[int] = []
	for unit: UnitState in troops:
		if over <= 0:
			break
		var room: int = Ships.room_for(core.content, army, unit)
		if room > 0:
			staying.append(unit.id)
			over -= room
	return core.submit(TransferUnitsCommand.create(army.owner, army.id, TransferUnitsCommand.LEAVE, staying)).events if over <= 0 else ([] as Array[GameEvent])


## What walking to [param target] is worth, as [method voyage] rates it: nothing for going home. An enemy army comes before any voyage when it is
## so near that [param army] could be there in [constant ALARM] months, and else is no reason to stay.
static func _worth_on_foot(core: GameCore, player_id: int, army: ArmyState, far: Pathfinder.Reach, target: Vector3i, power: float, attack_players: bool) -> float:
	if target == far.start:
		return 0.0
	var site: SiteState = core.state.site_at(Pathfinder.pos_of(target))
	if site == null:
		return INF if far.cost_to(target) <= ALARM * _pace(core.content, army) else 0.0
	if site.owner == player_id:
		return 0.0
	var prospect: ConquestBot.Prospect = ConquestBot.prospect(core, player_id, site, power, attack_players)
	# Too strong for it alone: it goes there with others.
	return prospect.score(far.cost_to(target)) if prospect != null else INF


# --- At sea ---

## Whether [param army] is at sea on ships.
static func at_sea(core: GameCore, army: ArmyState) -> bool:
	return Ships.places(core.content, army) > 0 and Ships.on_water(core.content, core.state, army.pos)


## [param army] sails on: to the best target it can beat, else home. Null when there is nowhere to go.
static func sail(core: GameCore, player_id: int, army: ArmyState, attack_players: bool) -> Command:
	var here: Vector3i = Pathfinder.node(army.pos)
	var trip: Voyage = voyage(core, player_id, army, here, ConquestBot._power_of(core, army), attack_players)
	if trip == null:
		trip = _homeward(core, player_id, army, here)
	if trip == null:
		return null
	var reach: Pathfinder.Reach = core.reach_of(army.id)
	for place: Vector3i in [trip.target, trip.ashore]:
		if reach.can_reach(place) or (place == trip.target and reach.can_attack(place)):
			return MoveCommand.create(player_id, army.id, Pathfinder.pos_of(place))
	var goal: Vector3i = here
	for step: Vector3i in trip.sea.path_to(trip.water) if trip.water != here else ([] as Array[Vector3i]):
		if reach.can_reach(step):
			goal = step
	return MoveCommand.create(player_id, army.id, Pathfinder.pos_of(goal)) if goal != here else null


## The way to the nearest of its player's sites near the coast, its home before all others.
static func _homeward(core: GameCore, player_id: int, army: ArmyState, here: Vector3i) -> Voyage:
	var ship_pace: int = _ship_pace(core.content)
	var pace: int = _pace(core.content, army)
	var best: Voyage = null
	var sea: Pathfinder.Reach = _sea_from(core, player_id, here, ship_pace)
	for site: SiteState in core.state.sites_of(player_id):
		if site.pos.world != here.z:
			continue
		var trip: Voyage = Voyage.new()
		trip.sea = sea
		trip.target = Pathfinder.node(site.pos)
		if _landing(core, trip, site.pos.cell, here.z, ship_pace, pace, HOME_FAR if site.id == core.state.players[player_id].home_site else INLAND) \
				and (best == null or trip.months < best.months):
			best = trip
	return best


# --- Docks and ships ---

## The docks of [param player_id], also those still being built.
static func _docks(core: GameCore, player_id: int) -> Array[SiteState]:
	return core.state.sites_of(player_id).filter(func(site: SiteState) -> bool: return core.content.get_site(site.def_id).ships != null)


## Adds to [param found] the best place for a first dock: beside open sea and one of its sites, the nearer to its home the better, but first
## of all where its boats find something to fish ([Fishing]), once it has troops to send.
static func add_dock(core: GameCore, player_id: int, found: Array[LandPlanner.Spot]) -> void:
	var state: GameState = core.state
	var home: SiteState = state.get_site(state.players[player_id].home_site)
	if home == null or home.owner != player_id or LandPlanner._troops(core, player_id) < DOCK_TROOPS or not _docks(core, player_id).is_empty():
		return
	var kind: SiteDef = _first_dock(core.content)
	var map: WorldMap = state.worlds[home.pos.world]
	if kind == null:
		return
	var seas: PackedInt32Array = Landmass.of(core.content, map, _ship_costs(core.content))
	var sites: Array[SiteState] = state.sites_of(player_id).filter(func(site: SiteState) -> bool: return site.pos.world == home.pos.world)
	sites.sort_custom(func(a: SiteState, b: SiteState) -> bool:
		var one: int = Bands._gap(a.pos, home.pos)
		var other: int = Bands._gap(b.pos, home.pos)
		return one < other or (one == other and a.id < b.id))
	var best: WorldPos = null
	for site: SiteState in sites:
		var near: WorldPos = _dock_near(core, player_id, site.pos, kind, seas)
		var fishes: bool = near != null and not Fishing.in_reach(core.content, state, near, kind.fishing, player_id).is_empty()
		if fishes or best == null:
			best = near
		if fishes:
			break
	if best != null:
		var spot: LandPlanner.Spot = LandPlanner.Spot.new()
		spot.pos = best
		spot.building = kind
		spot.cost = kind.build.cost
		spot.months = maxi(kind.build.months, 1)
		spot.region = state.worlds[best.world].regions.region_at(best.cell)
		spot.value = DOCK_WORTH
		found.append(spot)


## Adds to [param found] places for docks at grounds on the sea ([Fishing]) that none of its own fishes yet: the [constant GROUNDS_TRIED] it knows
## nearest to its home, each worth what the boats would catch there.
static func add_fishers(core: GameCore, player_id: int, income: Dictionary[String, int], found: Array[LandPlanner.Spot]) -> void:
	var state: GameState = core.state
	var home: SiteState = state.get_site(state.players[player_id].home_site)
	var kind: SiteDef = _first_dock(core.content)
	if home == null or home.owner != player_id or kind == null or kind.fishing == 0:
		return
	var open: Array[Fishing.Ground] = Fishing.grounds_on(core.content, state, home.pos.world, player_id).filter(func(ground: Fishing.Ground) -> bool:
		return not _docks(core, player_id).any(func(dock: SiteState) -> bool:
			return dock.pos.world == ground.pos.world and Bands._gap(dock.pos, ground.pos) <= core.content.get_site(dock.def_id).fishing))
	open.sort_custom(func(a: Fishing.Ground, b: Fishing.Ground) -> bool:
		var one: int = Bands._gap(a.pos, home.pos)
		var other: int = Bands._gap(b.pos, home.pos)
		return one < other or (one == other and a.beneath.id < b.beneath.id))
	if open.is_empty():
		return
	var map: WorldMap = state.worlds[home.pos.world]
	var seas: PackedInt32Array = Landmass.of(core.content, map, _ship_costs(core.content))
	for ground: Fishing.Ground in open.slice(0, GROUNDS_TRIED):
		var at: WorldPos = _dock_near(core, player_id, ground.pos, kind, seas, kind.fishing)
		if at == null or found.any(func(other: LandPlanner.Spot) -> bool: return other.pos.equals(at)):
			continue
		var spot: LandPlanner.Spot = LandPlanner.Spot.new()
		spot.pos = at
		spot.building = kind
		spot.cost = kind.build.cost
		spot.months = maxi(kind.build.months, 1)
		spot.region = map.regions.region_at(at.cell)
		var control: int = mini(map.regions.share_at(player_id, map.regions.tile_of(at.cell)) + core.content.regions.held, 100)
		spot.value = LandPlanner._worth_of(core, player_id, WorldRules.income_on(core.content, state, kind, at, 0, null, player_id), income) * control / 100.0
		if spot.value > 0.0:
			found.append(spot)


## The dock anyone can build; null for none.
static func _first_dock(content: ContentDB) -> SiteDef:
	for building: SiteDef in content.sites.values():
		if building.build != null and building.ships != null and building.thralls == null and not building.secret:
			return building
	return null


## The nearest place to [param pos] where [param kind] can stand, money aside; null for none.
static func _dock_near(core: GameCore, player_id: int, pos: WorldPos, kind: SiteDef, seas: PackedInt32Array, near: int = DOCK_NEAR) -> WorldPos:
	var map: WorldMap = core.state.worlds[pos.world]
	for ring: int in range(1, near + 1):
		for y: int in range(pos.cell.y - ring, pos.cell.y + ring + 1):
			for x: int in range(pos.cell.x - ring, pos.cell.x + ring + 1):
				var at: WorldPos = WorldPos.at(pos.world, Vector2i(x, y))
				if maxi(absi(x - pos.cell.x), absi(y - pos.cell.y)) == ring and map.in_bounds(at.cell) and kind.build.terrain.has(map.terrain_at(at.cell)) \
						and _open_sea(core, seas, at) and core.state.site_at(at) == null and Population.obey(core.content, core.state, player_id, at) \
						and LandPlanner.can_spare(core, at, kind.workers):
					return at
	return null


## Whether [param at] lies beside water that leads somewhere: [param seas] numbers the waters.
static func _open_sea(core: GameCore, seas: PackedInt32Array, at: WorldPos) -> bool:
	for step: Vector2i in Pathfinder.STRAIGHT:
		var beside: WorldPos = WorldPos.at(at.world, at.cell + step)
		if Ships.on_water(core.content, core.state, beside):
			return seas.count(seas[beside.cell.y * core.state.worlds[at.world].width + beside.cell.x]) >= OPEN_SEA
	return false


## The ship [param player_id] builds at [param dock]; null for none.
static func ship_at(core: GameCore, player_id: int, dock: SiteState) -> UnitDef:
	for unit_id: String in core.content.get_site(dock.def_id).ships.kinds:
		var def: UnitDef = core.content.get_unit(unit_id)
		if def.holds == 0 and BuildShipCommand.known_to(core.content, core.state, player_id, def):
			return def
	return null


## Where the next ship should be built, for the strongest army of [param player_id], money aside; null when it needs none: only with a target that is
## much nearer by sea.
static func ship_wanted(core: GameCore, player_id: int, attack_players: bool = true) -> SiteState:
	var docks: Array[SiteState] = _docks(core, player_id).filter(func(site: SiteState) -> bool: return site.building == 0)
	var ship: UnitDef = ship_at(core, player_id, docks[0]) if not docks.is_empty() else null
	if ship == null:
		return null
	var ships: int = 0
	var room: int = 0
	var army: ArmyState = null
	var most: float = 0.0
	for own: ArmyState in core.state.armies_of(player_id, true):
		ships += ceili(Ships.places(core.content, own) / float(ship.carries))
		if Ships.adrift(core.content, own):
			room += Ships.places(core.content, own)
		elif can_embark(core, own) and not Builders.leads(core.content, own) and ConquestBot._power_of(core, own) > most:
			most = ConquestBot._power_of(core, own)
			army = own
	if army == null or ships >= MOST_SHIPS or room >= Ships.needs(core.content, army) or Ships.needs(core.content, army) > MOST_SHIPS * ship.carries:
		return null
	var dock: SiteState = docks[0]
	var slip: WorldPos = Ships.slipway(core.content, core.state, dock)
	var trip: Voyage = voyage(core, player_id, army, Pathfinder.node(slip), most, attack_players) if slip != null else null
	if trip == null:
		return null
	var graph: Pathfinder.Graph = MovementRules.graph_of(core.content, core.state)
	graph.costs = Traits.walk_costs(core.content, army)
	var budget: int = ceili((trip.months + OVERHEAD) * FASTER * _pace(core.content, army))
	var walk: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(dock.pos), budget, {}, trip.target)
	return dock if walk.cost_to(trip.target) < 0 else null


## Builder [param army] goes to [param dock] and builds a ship there.
static func build_ship(core: GameCore, army: ArmyState, dock: SiteState) -> Array[GameEvent]:
	var events: Array[GameEvent] = LandPlanner._walk(core, army, Pathfinder.node(dock.pos), LandPlanner._far(core, army))
	if not army.pos.equals(dock.pos):
		return events
	var order: BuildShipCommand = BuildShipCommand.create(army.owner, dock.id, ship_at(core, army.owner, dock).id)
	if order.validate(core.content, core.state).ok:
		events.append_array(core.submit(order).events)
	return events

class_name Bands
extends RefCounted
## Independents that move over the map ([BandDef], data/bands.json), once a month like the NPC factions' patrols, while
## [member GameState.roaming] is on.
##
## Camps ([member SiteDef.band]) that nobody holds and that have enough at home send some out:
## - raiders look for a site worth it ([member BandDef.seeks]) among those players and NPC factions hold, go there with
##   detours, attack when they are strong enough, carry off what they can, kill people, and walk home;
## - ants attack whoever comes near a nest ([member BandDef.ground]), sites and armies, and drive them out;
## - ants also walk between their nests in small patrols, and now and then a queen leaves with a large guard to dig a
##   new nest a few tiles away. Without her the rest go home.
## A camp has one raiding band out at a time. One whose camp is gone joins the nearest other of its kind, or goes on
## without one. Coming home to a camp a player left empty, it takes the camp back.
##
## Wild animals appear on forest land from time to time, one kind to a group, and wander about. They attack nobody.
##
## Independents never fight each other, and leave the sites of the wild alone.

## Months without getting nearer to its goal (or finding one) before a band thinks again.
const PATIENCE: int = 4
## Months a band without a camp keeps quiet after a raid.
const QUIET_MONTHS: int = 3
## Tiles looked at for a place where animals appear.
const TRIES: int = 40
## How far aside a detour leads, in tiles.
const DETOUR: int = 4


## One band's move this month, decided before anybody moves.
class Move:
	var army: ArmyState = null
	## The tiles it walks over, the last one where it stops; empty when it stays.
	var path: Array[Vector2i] = []
	var cost: int = 0
	## The tile it attacks from there when the next month ends; null for none.
	var target: WorldPos = null

## Some of a camp leaving.
class Order:
	var site: SiteState = null
	var guard: ArmyState = null
	var count: int = 0
	var errand: String = ""
	var goal: WorldPos = null


## How well each place is defended ([method _defence]) while everybody decides: nobody moves meanwhile, and several bands
## look at the same places. Not used otherwise.
static var _defences: Dictionary[Vector3i, float] = {}
static var _deciding: bool = false


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.roaming:
		return events
	_animals_appear(content, state)
	# Who guards each camp, and what it has out: errands by camp id.
	var guards: Dictionary[Vector3i, ArmyState] = {}
	var out: Dictionary[int, PackedStringArray] = {}
	for army: ArmyState in state.armies_of(GameState.NEUTRAL, true):
		if army.band == null:
			guards[Pathfinder.node(army.pos)] = army
		elif army.band.home >= 0:
			if not out.has(army.band.home):
				out[army.band.home] = PackedStringArray()
			out[army.band.home].append(army.band.errand)
	# Everybody decides before anybody leaves or moves: the state's lists of who stands where are made only once.
	_defences.clear()
	_deciding = true
	var orders: Array[Order] = []
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or not def.is_camp() or site.owner >= 0 or not guards.has(Pathfinder.node(site.pos)):
			continue
		var order: Order = _order_of(content, state, site, content.bands[def.band], guards[Pathfinder.node(site.pos)],
			out[site_id] if out.has(site_id) else PackedStringArray())
		if order != null:
			orders.append(order)
	for order: Order in orders:
		_leave(content, state, order)
	var moves: Array[Move] = []
	var taken: Dictionary[Vector3i, bool] = {}
	for army: ArmyState in state.armies_of(GameState.NEUTRAL, true):
		if army.band != null and army.attack_target == null and army.ap > 0 and content.bands.has(army.band.def_id):
			var move: Move = _decide(content, state, army, content.bands[army.band.def_id], taken)
			if move != null:
				moves.append(move)
				if not move.path.is_empty():
					var stop: Vector2i = move.path[move.path.size() - 1]
					taken[Vector3i(stop.x, stop.y, army.pos.world)] = true
	_deciding = false
	for move: Move in moves:
		events.append_array(_carry_out(state, move))
	# Those who join a guard are taken away together: each change of the armies makes the state list them all anew.
	var joined: Array[int] = []
	for move: Move in moves:
		if move.target == null and move.army.band != null and move.army.band.goal != null and move.army.band.goal.equals(move.army.pos):
			events.append_array(_arrive(content, state, move.army, joined))
	for army_id: int in joined:
		state.remove_army(army_id)
	return events


## The name of the independents in [param army]: its kind of band's, or "" for guards and players' armies.
static func name_of(content: ContentDB, army: ArmyState) -> String:
	return content.bands[army.band.def_id].name if army.band != null and content.bands.has(army.band.def_id) else ""


## Whether [param army] are wild animals.
static func is_animals(content: ContentDB, army: ArmyState) -> bool:
	return army.band != null and content.bands.has(army.band.def_id) and content.bands[army.band.def_id].animals != null


## The guards of the camp at [param site]: independents there who are not on their way anywhere; null when none are.
static func guard_of(state: GameState, site: SiteState) -> ArmyState:
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == GameState.NEUTRAL and army.band == null:
			return army
	return null


# --- Leaving the camp ---

## Who leaves the camp at [param site] this month, or null for nobody. [param out]: the errands of those already away.
static func _order_of(content: ContentDB, state: GameState, site: SiteState, def: BandDef, guard: ArmyState,
		out: PackedStringArray) -> Order:
	var home: int = guard.units.size()
	var order: Order = Order.new()
	order.site = site
	order.guard = guard
	if def.sends != null and home >= def.sends.from and not out.has(BandState.RAID) and not out.has(BandState.HOME) \
			and (def.ground > 0 or not def.seeks.is_empty()):
		if def.ground > 0:
			order.goal = _intruder(content, state, site.pos, def, NpcFactions.power_of(content, [guard]) * def.sends.percent / 100.0)
		if (order.goal != null or def.ground == 0) and _chance(state, def.sends.chance):
			order.errand = BandState.RAID
			order.count = floori(home * def.sends.percent / 100.0)
			return order
	if def.queen != null and home >= def.queen.from and not out.has(BandState.QUEEN) and _chance(state, def.queen.chance) \
			and _camps(content, state, site.pos.world, def.id).size() < _most(content, state, site.pos.world, def.queen.most):
		order.goal = _new_place(state, site.pos, def.queen)
		if order.goal != null:
			order.errand = BandState.QUEEN
			order.count = floori(home * def.queen.percent / 100.0)
			return order
	if def.patrols != null and home >= def.patrols.from and out.is_empty() and _chance(state, def.patrols.chance):
		var others: Array[SiteState] = []
		for other: SiteState in _camps(content, state, site.pos.world, def.id):
			if other != site and other.owner < 0 and _gap(other.pos, site.pos) <= def.patrols.reach:
				others.append(other)
		if not others.is_empty():
			order.errand = BandState.PATROL
			order.count = def.patrols.size
			order.goal = others[state.rng.range_int(0, others.size() - 1)].pos
			return order
	return null


## A new band of [member Order.count] of the guard's units (at least one, and never all of them).
static func _leave(content: ContentDB, state: GameState, order: Order) -> void:
	var def: BandDef = content.bands[content.get_site(order.site.def_id).band]
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = GameState.NEUTRAL
	army.pos = order.site.pos.duplicate_pos()
	army.band = BandState.create(def.id, order.site.id, order.errand)
	army.band.goal = order.goal.duplicate_pos() if order.goal != null else null
	if order.errand == BandState.QUEEN:
		army.units.append(UnitState.create(state.new_id(), content.get_unit(def.queen.unit)))
	for _i: int in clampi(order.count, 1, order.guard.units.size() - 1):
		army.units.append(order.guard.units.pop_back())
	army.rest(content)
	state.armies[army.id] = army


# --- Walking ---

## What [param army] does this month; null for nothing. [param taken]: tiles others stop on this month.
static func _decide(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, taken: Dictionary[Vector3i, bool]) -> Move:
	var band: BandState = army.band
	match band.errand:
		BandState.WANDER:
			return _stray(content, state, army, def, taken) if _chance(state, def.stray) else null
		BandState.QUEEN:
			if not _has_queen(army, def):
				_turn_home(state, army)
			elif band.goal == null or not _free_place(state, band.goal, def.queen):
				band.goal = _new_place(state, army.pos, def.queen)
				if band.goal == null:
					_turn_home(state, army)
		BandState.PATROL:
			var other: SiteState = state.site_at(band.goal) if band.goal != null else null
			if other == null or other.owner >= 0 or not _is_camp_of(content, other, def.id):
				_turn_home(state, army)
	if band.errand == BandState.HOME and not _find_home(content, state, army, def):
		_go_on(band, def)
		return _stray(content, state, army, def, taken)
	if band.errand == BandState.RAID:
		if band.idle < 0:
			band.idle += 1
			return _stray(content, state, army, def, taken)
		if not _worth_going(content, state, army, def):
			band.goal = _choose(content, state, army, def)
		if band.goal == null:
			band.idle += 1
			if band.idle >= PATIENCE or def.ground > 0:
				_turn_home(state, army)
			return _stray(content, state, army, def, taken)
	return _go(content, state, army, def, taken)


## [param army] is done with its errand: home, the way it came if it still knows it.
static func _turn_home(state: GameState, army: ArmyState) -> void:
	var band: BandState = army.band
	band.errand = BandState.HOME
	band.goal = null
	band.idle = 0
	var home: SiteState = state.get_site(band.home)
	var here: int = band.route.find(army.pos.cell)
	if home != null and here >= 0 and home.pos.world == army.pos.world and band.route[0] == home.pos.cell:
		band.route = band.route.slice(0, here + 1)
		band.route.reverse()
		band.at = 0
	else:
		band.lose_way()


## A band without a camp goes on on its own.
static func _go_on(band: BandState, def: BandDef) -> void:
	band.errand = BandState.WANDER if def.seeks.is_empty() else BandState.RAID
	band.home = -1
	band.goal = null
	band.idle = -QUIET_MONTHS
	band.lose_way()


## One month's walk along its way to its goal; an attack when it gets there or someone weaker stands in the way.
static func _go(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, taken: Dictionary[Vector3i, bool]) -> Move:
	var band: BandState = army.band
	var move: Move = Move.new()
	move.army = army
	if band.goal.equals(army.pos):
		return move
	var costs: Dictionary[String, int] = _costs(content, army)
	if band.route.is_empty() or band.route[band.route.size() - 1] != band.goal.cell or band.route.find(army.pos.cell) < 0:
		if not _plan(content, state, army, costs, band.errand == BandState.RAID and _chance(state, def.stray)):
			# No way there: another goal, or no camp to go home to.
			if band.errand == BandState.HOME:
				_go_on(band, def)
			elif band.errand == BandState.RAID:
				band.goal = null
				band.idle += 1
			else:
				_turn_home(state, army)
			return null
	band.at = band.route.find(army.pos.cell)
	if band.errand == BandState.RAID and _chance(state, floori(def.stray / 2.0)):
		# They rest or look around on the way.
		return null
	var map: WorldMap = state.worlds[army.pos.world]
	var stop: int = band.at
	var spent: Array[int] = [0]
	var foes: WorldPos = null
	for index: int in range(band.at + 1, band.route.size()):
		var cost: int = spent[spent.size() - 1] + costs[map.terrain_at(band.route[index])]
		if cost > army.ap:
			break
		var pos: WorldPos = WorldPos.at(army.pos.world, band.route[index])
		if not ConquestRules.hostile_armies_at(content, state, pos, GameState.NEUTRAL).is_empty() \
				or ConquestRules.garrisoned_against(content, state, state.site_at(pos), GameState.NEUTRAL):
			foes = pos
			break
		spent.append(cost)
		stop = index
	if foes != null:
		if _strong_enough(content, state, army, def, foes):
			move.target = foes
		else:
			# Too strong: around them, or somewhere else.
			band.idle += 1
			band.lose_way()
			if foes.equals(band.goal) or band.idle >= PATIENCE:
				band.goal = null
				band.idle = 0
				if band.errand == BandState.HOME:
					band.home = -1
			return null
	elif band.route[stop] != band.goal.cell:
		# Not on a site or on somebody else's tile, if there is a free one before it.
		var free: int = stop
		while free > band.at and not _open(state, WorldPos.at(army.pos.world, band.route[free]), taken):
			free -= 1
		stop = free if free > band.at else stop
	move.path = band.route.slice(band.at + 1, stop + 1)
	move.cost = spent[stop - band.at]
	band.at = stop
	return move


## Plans the way from where [param army] stands to its goal, with [param detour] past some other tile nearby. False when
## there is none.
static func _plan(content: ContentDB, state: GameState, army: ArmyState, costs: Dictionary[String, int], detour: bool) -> bool:
	var band: BandState = army.band
	band.lose_way()
	if band.goal.world != army.pos.world:
		return false
	var map: WorldMap = state.worlds[army.pos.world]
	var past: Vector2i = army.pos.cell
	if detour:
		var aside: Vector2i = past + Vector2i(state.rng.range_int(-DETOUR, DETOUR), state.rng.range_int(-DETOUR, DETOUR))
		if map.in_bounds(aside) and costs[map.terrain_at(aside)] > 0:
			past = aside
	var graph: Pathfinder.Graph = Pathfinder.Graph.new()
	graph.content = content
	graph.worlds = state.worlds
	graph.costs = costs
	var blocked: Dictionary[Vector3i, bool] = {}
	for other: ArmyState in state.armies_within(army.pos.world, _square(army.pos.cell, DETOUR * 2)):
		if other.owner >= 0 and not other.pos.equals(band.goal):
			blocked[Pathfinder.node(other.pos)] = true
	var far: int = maxi(absi(past.x - band.goal.cell.x), absi(past.y - band.goal.cell.y))
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Vector3i(past.x, past.y, army.pos.world), clampi(far * 2 + 8, 10, 48), blocked)
	if not reach.can_reach(Pathfinder.node(band.goal)):
		return _plan(content, state, army, costs, false) if past != army.pos.cell else false
	if past != army.pos.cell:
		var back: Array[Vector3i] = reach.path_to(Pathfinder.node(army.pos))
		if back.is_empty():
			return _plan(content, state, army, costs, false)
		back.reverse()
		for node: Vector3i in back:
			band.route.append(Vector2i(node.x, node.y))
	band.route.append(past)
	for node: Vector3i in reach.path_to(Pathfinder.node(band.goal)):
		band.route.append(Vector2i(node.x, node.y))
	return true


## A month's walk without aim; animals keep to the land they live on as long as there is some.
static func _stray(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, taken: Dictionary[Vector3i, bool]) -> Move:
	var costs: Dictionary[String, int] = _costs(content, army)
	var map: WorldMap = state.worlds[army.pos.world]
	var move: Move = Move.new()
	move.army = army
	var at: Vector2i = army.pos.cell
	while true:
		var steps: Array[Vector2i] = []
		var at_home: Array[Vector2i] = []
		for direction: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
			var next: Vector2i = at + direction
			if not map.in_bounds(next) or next == army.pos.cell or move.path.has(next):
				continue
			var terrain_id: String = map.terrain_at(next)
			if costs[terrain_id] < 0 or move.cost + costs[terrain_id] > army.ap or not _open(state, WorldPos.at(army.pos.world, next), taken):
				continue
			steps.append(next)
			if def.animals != null and def.animals.terrain.has(terrain_id):
				at_home.append(next)
		if not at_home.is_empty():
			steps = at_home
		if steps.is_empty():
			break
		at = steps[state.rng.range_int(0, steps.size() - 1)]
		move.cost += costs[map.terrain_at(at)]
		move.path.append(at)
	army.band.lose_way()
	return move if not move.path.is_empty() else null


## Moves the army of [param move] and gives the order to attack. Returns the events.
static func _carry_out(state: GameState, move: Move) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var army: ArmyState = move.army
	army.walk(move.cost)
	if not move.path.is_empty():
		var from: WorldPos = army.pos
		army.pos = WorldPos.at(from.world, move.path[move.path.size() - 1])
		var walked: Array[Array] = []
		for cell: Vector2i in move.path:
			walked.append([cell.x, cell.y, from.world])
		events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army.id, "from": from.to_dict(), "to": army.pos.to_dict(), "path": walked}))
	if move.target != null:
		army.attack_target = move.target.duplicate_pos()
		army.attack_order = state.new_id()
		army.spend_all()
		events.append(GameEvent.make(GameEvent.ATTACK_ORDERED, {"army": army.id, "owner": army.owner, "target": move.target.to_dict(),
			"from": army.pos.to_dict()}))
	return events


## Whether nobody and no site is at [param pos], and none of the [param taken] tiles is it.
static func _open(state: GameState, pos: WorldPos, taken: Dictionary[Vector3i, bool]) -> bool:
	return not taken.has(Pathfinder.node(pos)) and state.site_at(pos) == null and state.armies_at(pos).is_empty()


## Action points a step for [param army] by terrain id, all of them; -1 for what it cannot enter.
static func _costs(content: ContentDB, army: ArmyState) -> Dictionary[String, int]:
	var costs: Dictionary[String, int] = Traits.walk_costs(content, army)
	for terrain_id: String in content.terrain_order:
		if not costs.has(terrain_id):
			var terrain: TerrainDef = content.terrain[terrain_id]
			costs[terrain_id] = terrain.move_cost if terrain.passable else -1
	return costs


# --- What they want ---

## Whether the raiders in [param army] should keep going where they go.
static func _worth_going(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> bool:
	if army.band.goal == null or not _strong_enough(content, state, army, def, army.band.goal):
		return false
	var site: SiteState = state.site_at(army.band.goal)
	if site != null and site.owner >= 0:
		return true
	if def.seeks.has(BandDef.ITEMS) and state.ground.has(Pathfinder.node(army.band.goal)):
		return true
	return def.ground > 0 and not ConquestRules.hostile_armies_at(content, state, army.band.goal, GameState.NEUTRAL).is_empty()


## A site for the raiders in [param army], at random, the better and nearer the likelier; null when none is worth it.
static func _choose(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> WorldPos:
	if def.ground > 0:
		var camp: SiteState = state.get_site(army.band.home)
		return _intruder(content, state, camp.pos if camp != null else army.pos, def, NpcFactions.power_of(content, [army]))
	var strength: float = NpcFactions.power_of(content, [army])
	var sites: Array[SiteState] = []
	var weights: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	for site: SiteState in state.sites_within(army.pos.world, _square(army.pos.cell, def.sight)):
		if site.owner < 0 or site.pos.equals(army.pos):
			continue
		var worth: int = worth_of(content, site, def)
		if worth <= 0 or strength < def.odds * _defence(content, state, site.pos):
			continue
		sites.append(site)
		weights.append(maxi(floori(worth * 100.0 / (4 + _gap(army.pos, site.pos))), 1))
		total += weights[weights.size() - 1]
	var places: Array[WorldPos] = []
	for site: SiteState in sites:
		places.append(site.pos)
	if def.seeks.has(BandDef.ITEMS):
		# What lies on the ground where they can see it.
		var seen: Rect2i = _square(army.pos.cell, def.sight)
		var piles: Array[Vector3i] = state.ground.keys()
		piles.sort()
		for node: Vector3i in piles:
			var pos: WorldPos = WorldPos.at(node.z, Vector2i(node.x, node.y))
			if node.z != army.pos.world or not seen.has_point(pos.cell) or strength < def.odds * _defence(content, state, pos):
				continue
			places.append(pos)
			weights.append(maxi(floori(def.seeks[BandDef.ITEMS] * mini(state.ground[node].size(), 3) * 100.0 / (4 + _gap(army.pos, pos))), 1))
			total += weights[weights.size() - 1]
	if places.is_empty():
		return null
	var roll: int = state.rng.range_int(1, total)
	for index: int in places.size():
		roll -= weights[index]
		if roll <= 0:
			return places[index].duplicate_pos()
	return null


## How much a band of kind [param def] wants [param site] ([member BandDef.seeks]).
static func worth_of(content: ContentDB, site: SiteState, def: BandDef) -> int:
	var kind: SiteDef = content.get_site(site.def_id)
	if kind == null or not kind.capturable or site.building > 0:
		return 0
	var worth: int = 0
	for wanted: String in def.seeks:
		if wanted == BandDef.SETTLEMENT:
			worth += def.seeks[wanted] if kind.housing > 0 else 0
		elif wanted == BandDef.LARGE:
			worth += def.seeks[wanted] if kind.housing >= BandDef.LARGE_HOUSING else 0
		elif kind.income.has(wanted):
			worth += def.seeks[wanted] * kind.income[wanted]
	return worth


## The nearest site or army of a player (or an NPC faction) within [member BandDef.ground] of [param around] that
## [param strength] is enough against; null when there is none.
static func _intruder(content: ContentDB, state: GameState, around: WorldPos, def: BandDef, strength: float) -> WorldPos:
	var places: Array[WorldPos] = []
	var near: Rect2i = _square(around.cell, def.ground)
	for site: SiteState in state.sites_within(around.world, near):
		var kind: SiteDef = content.get_site(site.def_id)
		if site.owner >= 0 and kind != null and kind.capturable:
			places.append(site.pos)
	for army: ArmyState in state.armies_within(around.world, near):
		if army.owner >= 0:
			places.append(army.pos)
	var best: WorldPos = null
	for place: WorldPos in places:
		if (best == null or _gap(place, around) < _gap(best, around)) and strength >= def.odds * _defence(content, state, place):
			best = place
	return best.duplicate_pos() if best != null else null


static func _strong_enough(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, at: WorldPos) -> bool:
	return NpcFactions.power_of(content, [army]) >= def.odds * _defence(content, state, at)


static func _defence(content: ContentDB, state: GameState, at: WorldPos) -> float:
	var node: Vector3i = Pathfinder.node(at)
	if _deciding and _defences.has(node):
		return _defences[node]
	var defence: float = (NpcFactions.power_of(content, ConquestRules.hostile_armies_at(content, state, at, GameState.NEUTRAL)) \
		+ ConquestRules.garrison_power(content, state, state.site_at(at), GameState.NEUTRAL)) * ConquestRules.wall_factor(content, state.site_at(at))
	if _deciding:
		_defences[node] = defence
	return defence


# --- Getting there ---

## The band [param army] came to its tile, by walking or by winning a battle for it. Returns the events.
static func arrive(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var joined: Array[int] = []
	var events: Array[GameEvent] = _arrive(content, state, army, joined)
	for army_id: int in joined:
		state.remove_army(army_id)
	return events


## [method arrive]; the ids of armies that joined a guard, still to be removed, go to [param joined].
static func _arrive(content: ContentDB, state: GameState, army: ArmyState, joined: Array[int]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if army.band == null or not content.bands.has(army.band.def_id):
		return events
	var def: BandDef = content.bands[army.band.def_id]
	var band: BandState = army.band
	var site: SiteState = state.site_at(army.pos)
	var there: bool = band.goal != null and band.goal.equals(army.pos)
	if site == null:
		if there and band.errand == BandState.RAID and def.seeks.has(BandDef.ITEMS):
			Items.take_all(content, state, army)
		if there and band.errand == BandState.QUEEN and _has_queen(army, def) and _free_place(state, army.pos, def.queen):
			events.append(_found_camp(content, state, army, def))
		elif there and band.errand == BandState.RAID:
			_turn_home(state, army)
		return events
	if _is_camp_of(content, site, def.id):
		var taken_back: bool = site.owner >= 0
		if taken_back:
			events.append(come_back(site, def.id))
		if taken_back or band.errand == BandState.HOME:
			if _settle(state, army, site):
				joined.append(army.id)
		elif there and band.errand == BandState.PATROL:
			_turn_home(state, army)
		return events
	if site.owner >= 0 and there:
		events.append(_raid(content, state, army, def, site))
	return events


## The camp [param site] belongs to its independents again. Returns the event.
static func come_back(site: SiteState, band_id: String) -> GameEvent:
	var from: int = site.owner
	site.owner = GameState.NOBODY
	site.lair_age = 0
	return GameEvent.make(GameEvent.CAMP_RETURNED, {"site": site.id, "from": from, "band": band_id, "pos": site.pos.to_dict()})


## The band stays at the camp [param site]: it joins the guard there, or becomes it. An ant queen is only one more ant.
## True when it joined: the army is to be removed.
static func _settle(state: GameState, army: ArmyState, site: SiteState) -> bool:
	var guard: ArmyState = guard_of(state, site)
	if guard == null:
		army.band = null
		return false
	guard.units.append_array(army.units)
	for item: ItemState in army.items:
		item.bearer = ItemState.BAGGAGE
		item.place = 0
		guard.items.append(item)
	army.items = []
	return true


## The queen in [param army] digs in: a new camp of the kind she came from, guarded by those who came with her.
static func _found_camp(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> GameEvent:
	var old: SiteState = state.get_site(army.band.home)
	var kind: SiteDef = content.get_site(old.def_id) if old != null and _is_camp_of(content, old, def.id) else null
	if kind == null:
		for other: SiteDef in content.sites.values():
			if kind == null and other.band == def.id:
				kind = other
	var site: SiteState = SiteState.create(state.new_id(), kind, army.pos.duplicate_pos())
	site.looted = true
	state.sites[site.id] = site
	army.units = army.units.filter(func(unit: UnitState) -> bool: return unit.def_id != def.queen.unit)
	army.band = null
	if army.units.is_empty():
		state.remove_army(army.id)
	return GameEvent.make(GameEvent.CAMP_FOUNDED, {"site": site.id, "band": def.id, "pos": site.pos.to_dict()})


## [param army] plunders [param site] and turns home. Returns the event.
static func _raid(content: ContentDB, state: GameState, army: ArmyState, def: BandDef, site: SiteState) -> GameEvent:
	var holder: PlayerState = state.players[site.owner]
	var kind: SiteDef = content.get_site(site.def_id)
	var taken: Dictionary[String, int] = {}
	for good: String in def.takes:
		var amount: int = mini(def.takes[good] * army.units.size(), holder.resources[good] if holder.resources.has(good) else 0)
		if amount > 0:
			taken[good] = amount
			holder.resources[good] -= amount
	var died: int = 0
	var land: RegionMap = Population.on(state, site.pos.world)
	if land != null and def.kills > 0 and (kind.housing > 0 or kind.workers > 0):
		died = Classes.bury(content, state, Vector2i(site.pos.world, land.region_at(site.pos.cell)), def.kills * army.units.size())
	var lost: bool = def.drives_out and kind.garrison.is_empty() and not kind.recruit and holder.home_site != site.id
	if lost:
		Population.release(state, site)
		site.owner = GameState.NOBODY
	_turn_home(state, army)
	if army.band.home < 0:
		_go_on(army.band, def)
	return GameEvent.make(GameEvent.SITE_RAIDED, {"site": site.id, "owner": holder.id, "band": def.id, "taken": taken, "died": died,
		"lost": lost, "pos": site.pos.to_dict()})


# --- Camps ---

static func _is_camp_of(content: ContentDB, site: SiteState, band_id: String) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	return def != null and def.is_camp() and def.band == band_id


static func _camps(content: ContentDB, state: GameState, world: int, band_id: String) -> Array[SiteState]:
	var found: Array[SiteState] = []
	for site: SiteState in state.sites_on(world):
		if _is_camp_of(content, site, band_id):
			found.append(site)
	return found


## Sets the goal of [param army] to its camp, or to the nearest wild one of its kind when that is gone. False without any.
static func _find_home(content: ContentDB, state: GameState, army: ArmyState, def: BandDef) -> bool:
	var camp: SiteState = state.get_site(army.band.home)
	if camp == null or not _is_camp_of(content, camp, def.id) or camp.pos.world != army.pos.world:
		camp = null
		for other: SiteState in _camps(content, state, army.pos.world, def.id):
			if other.owner < 0 and (camp == null or _gap(other.pos, army.pos) < _gap(camp.pos, army.pos)):
				camp = other
	army.band.home = camp.id if camp != null else -1
	army.band.goal = camp.pos.duplicate_pos() if camp != null else null
	return camp != null


## A free tile for a new camp [member BandDef.Queen.near] to [member BandDef.Queen.far] tiles from [param from], at
## random; null when there is none.
static func _new_place(state: GameState, from: WorldPos, queen: BandDef.Queen) -> WorldPos:
	var free: Array[WorldPos] = []
	for dy: int in range(-queen.far, queen.far + 1):
		for dx: int in range(-queen.far, queen.far + 1):
			var pos: WorldPos = WorldPos.at(from.world, from.cell + Vector2i(dx, dy))
			if maxi(absi(dx), absi(dy)) >= queen.near and _free_place(state, pos, queen):
				free.append(pos)
	return free[state.rng.range_int(0, free.size() - 1)] if not free.is_empty() else null


## Whether a queen can dig at [param pos]: the right land, no site on it or beside it and nobody's army there.
static func _free_place(state: GameState, pos: WorldPos, queen: BandDef.Queen) -> bool:
	var map: WorldMap = state.worlds[pos.world]
	if not map.in_bounds(pos.cell) or not queen.terrain.has(map.terrain_at(pos.cell)):
		return false
	if not state.sites_within(pos.world, _square(pos.cell, 1)).is_empty():
		return false
	for army: ArmyState in state.armies_at(pos):
		if army.owner >= 0:
			return false
	return true


static func _has_queen(army: ArmyState, def: BandDef) -> bool:
	for unit: UnitState in army.units:
		if def.queen != null and unit.def_id == def.queen.unit:
			return true
	return false


# --- Animals ---

## On each world with land for them a group of wild animals may appear, and then none for a while.
static func _animals_appear(content: ContentDB, state: GameState) -> void:
	for world: int in state.worlds.size():
		var rest: int = state.wildlife_rest[world] if state.wildlife_rest.has(world) else 0
		if rest > 0:
			state.wildlife_rest[world] = rest - 1
			continue
		if not _chance(state, content.wildlife_chance):
			continue
		var living: int = 0
		for army: ArmyState in state.armies_on(world):
			living += 1 if army.owner == GameState.NEUTRAL and is_animals(content, army) else 0
		if living < _most(content, state, world, content.wildlife_most) and _spawn_animals(content, state, world):
			state.wildlife_rest[world] = content.wildlife_rest


## A group on some free tile of [param world] where any animals live. False when no such tile was found.
static func _spawn_animals(content: ContentDB, state: GameState, world: int) -> bool:
	var map: WorldMap = state.worlds[world]
	for _try: int in TRIES:
		var pos: WorldPos = WorldPos.at(world, Vector2i(state.rng.range_int(0, map.width - 1), state.rng.range_int(0, map.height - 1)))
		var kinds: Array[BandDef] = []
		var total: int = 0
		for def: BandDef in content.bands.values():
			if def.animals != null and def.animals.terrain.has(map.terrain_at(pos.cell)):
				kinds.append(def)
				total += def.animals.weight
		if total <= 0 or state.site_at(pos) != null or not state.armies_at(pos).is_empty():
			continue
		var roll: int = state.rng.range_int(1, total)
		for def: BandDef in kinds:
			roll -= def.animals.weight
			if roll <= 0:
				spawn_animals(content, state, def, pos)
				return true
	return false


## A group of the animals [param def] at [param pos].
static func spawn_animals(content: ContentDB, state: GameState, def: BandDef, pos: WorldPos) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = GameState.NEUTRAL
	army.pos = pos.duplicate_pos()
	army.band = BandState.create(def.id, -1, BandState.WANDER)
	for _i: int in state.rng.range_int(def.animals.count.x, def.animals.count.y):
		army.units.append(UnitState.create(state.new_id(), content.get_unit(def.animals.unit)))
	army.rest(content)
	state.armies[army.id] = army
	return army


# --- Small things ---

## [param count] for a world of the base size, grown with the side of [param world]'s map.
static func _most(content: ContentDB, state: GameState, world: int, count: int) -> int:
	var map: WorldMap = state.worlds[world]
	var def: WorldDef = content.get_world(map.def_id)
	if def == null or def.width <= 0 or def.height <= 0:
		return count
	return WorldDef.scaled(count, WorldDef.SIDE, map.width * map.height / float(def.width * def.height))


static func _chance(state: GameState, percent: int) -> bool:
	return percent > 0 and state.rng.range_int(1, 100) <= percent


static func _gap(a: WorldPos, b: WorldPos) -> int:
	return maxi(absi(a.cell.x - b.cell.x), absi(a.cell.y - b.cell.y)) if a.world == b.world else 1000


static func _square(cell: Vector2i, range_of: int) -> Rect2i:
	return Rect2i(cell - Vector2i(range_of, range_of), Vector2i.ONE * (range_of * 2 + 1))

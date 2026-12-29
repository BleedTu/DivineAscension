class_name Ships
extends RefCounted
## Ships ([member UnitDef.carries]) take armies over water that nobody could cross on foot.
##
## - A ship is a unit, but it never leaves the water. An army with ships in it is at sea and sails at the pace of the slowest of them. Everyone
##   aboard who neither swims nor flies takes a place for each square they cover, and an army sails only when all of them have one.
## - Going aboard and landing are the last step of a month, from the coast onto the water and back ([method add_steps]). An army going
##   aboard takes as many of the ships waiting there as it needs ([method board]); landing, it leaves them behind ([method leave]).
## - Ships wait as troops without a commander. With soldiers among them they are guarded; without ([method adrift]) whoever comes takes them.
## - Several armies may share the places on one tile ([method spare_at]). Who has none is in the water: the army gets one tile a month,
##   and each of them loses [constant DROWNING] percent of its hit points when the month ends ([method month_passed]).
## - Battles on the water are fought on them ([Decks]); the ships of the beaten go to the winner ([method take_over]).
##   What sinks may become a wreck on the ground beneath ([method sink]).
## - Docks build them ([member SiteDef.ships], [BuildShipCommand]).

const DROWNING: int = 50


## Whether [param terrain] is water that takes a ship.
static func is_water(terrain: TerrainDef) -> bool:
	return terrain != null and not terrain.passable and terrain.crossed_by.has(TraitDef.SWIMMING)


static func on_water(content: ContentDB, state: GameState, pos: WorldPos) -> bool:
	var map: WorldMap = state.worlds[pos.world]
	return map.in_bounds(pos.cell) and is_water(content.get_terrain(map.terrain_at(pos.cell)))


static func is_ship(content: ContentDB, unit_id: String) -> bool:
	var def: UnitDef = content.get_unit(unit_id)
	return def != null and def.carries > 0


## The places on the ships of [param army].
static func places(content: ContentDB, army: ArmyState) -> int:
	var total: int = 0
	for squad: ArmyState.Squad in army.squads():
		var def: UnitDef = content.get_unit(squad.def_id)
		total += def.carries * squad.count if def != null else 0
	return total


## The kind of the first ship in [param army]; "" for none.
static func first_of(content: ContentDB, army: ArmyState) -> String:
	for squad: ArmyState.Squad in army.squads():
		if is_ship(content, squad.def_id):
			return squad.def_id
	return ""


## The places [param unit] of [param army] takes aboard: none for ships and for those who cross water by themselves.
static func room_for(content: ContentDB, army: ArmyState, unit: UnitState) -> int:
	var def: UnitDef = Traits.fighting_def(content, army, unit)
	return 0 if def == null or def.carries > 0 or def.has_rule(TraitDef.SWIMMING) or def.has_rule(TraitDef.FLYING) else def.size * def.size


## The places [param army] needs aboard.
static func needs(content: ContentDB, army: ArmyState) -> int:
	var total: int = 0
	if army.items.is_empty() and army.traits.is_empty() and army.asleep():
		for squad: ArmyState.Squad in army.squads():
			total += room_for(content, army, UnitState.create(squad.first, content.get_unit(squad.def_id))) * squad.count
		return total
	for unit: UnitState in army.units:
		total += room_for(content, army, unit)
	return total


## Whether [param army] is nothing but a player's ships with nobody aboard.
static func adrift(content: ContentDB, army: ArmyState) -> bool:
	if army.owner < 0 or army.is_empty() or not army.leaderless():
		return false
	return army.squads().all(func(squad: ArmyState.Squad) -> bool: return is_ship(content, squad.def_id))


## The places left over at [param pos] for player [param owner]: on all their ships there and those nobody guards that they can take, less
## what their armies there need, without [param apart]. Below 0: so many have none.
static func spare_at(content: ContentDB, state: GameState, pos: WorldPos, owner: int, apart: ArmyState = null) -> int:
	var spare: int = 0
	for army: ArmyState in state.armies_at(pos):
		if army == apart:
			continue
		if army.owner == owner:
			spare += places(content, army) - needs(content, army)
		elif _takes(content, state, owner, army):
			spare += places(content, army)
	return spare


static func _takes(content: ContentDB, state: GameState, owner: int, army: ArmyState) -> bool:
	return army.owner >= 0 and army.owner != owner and Relations.can_attack(content, state, owner, army.owner) and adrift(content, army)


## Whether [param army] can sail on: everyone in it has a place, and it leaves nobody of its player in the water.
static func may_sail(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	return places(content, army) >= needs(content, army) and (spare_at(content, state, army.pos, army.owner, army) >= 0 \
		or spare_at(content, state, army.pos, army.owner) < 0)


# --- Boarding and landing ---

## Adds to [param reach] what [param army] can do only as the last step of its month: go aboard ships beside the coast, land from the water, and attack
## from one onto the other. Not in the costs a [Pathfinder.Reach] lists: computer players plan their voyages apart ([SeaPlanner]). With [param only] just the
## steps onto that node are looked for: a way across an ocean passes thousands of others.
static func add_steps(content: ContentDB, state: GameState, army: ArmyState, reach: Pathfinder.Reach, graph: Pathfinder.Graph,
		blocked: Dictionary[Vector3i, bool], budget: int, near: Array[MovementRules.Area], only: Vector3i = Pathfinder.ANYWHERE) -> void:
	if army.owner < 0 or army.leaderless() or budget < 1:
		return
	var needed: int = needs(content, army)
	if on_water(content, state, army.pos):
		if needed > 0 or places(content, army) > 0:
			_add_landing(content, state, army, reach, graph, blocked, budget, only)
	elif needed > 0:
		if only != Pathfinder.ANYWHERE:
			var spot: MovementRules.Area = MovementRules.Area.new()
			spot.world = only.z
			spot.tiles = Rect2i(only.x, only.y, 1, 1)
			near = [spot]
		_add_boarding(content, state, army, reach, graph, blocked, budget, needed, near)


static func _add_landing(content: ContentDB, state: GameState, army: ArmyState, reach: Pathfinder.Reach, graph: Pathfinder.Graph,
		blocked: Dictionary[Vector3i, bool], budget: int, only: Vector3i) -> void:
	var feet: Dictionary[String, int] = Traits.move_costs(content, _on_foot(content, army))
	var swims: bool = not may_sail(content, state, army)
	var from: Array[Vector3i] = []
	if only == Pathfinder.ANYWHERE:
		from = reach.found()
	else:
		for step: Vector2i in _around(content):
			from.append(only - Vector3i(step.x, step.y, 0))
	for node: Vector3i in from:
		var there: int = 0 if node == reach.start else reach.cost_to(node)
		var cost: int = there + 1
		if there < 0 or cost > budget or reach.ends_at(node) or reach.can_attack(node) or not on_water(content, state, Pathfinder.pos_of(node)):
			continue
		for step: Vector2i in _around(content):
			var to: Vector3i = node + Vector3i(step.x, step.y, 0)
			if only != Pathfinder.ANYWHERE and to != only:
				continue
			var terrain: TerrainDef = graph.terrain_at(to)
			if terrain == null or graph.closed.has(to) or not graph.knows(to):
				continue
			var walks: bool = (feet[terrain.id] if feet.has(terrain.id) else (terrain.move_cost if terrain.passable else -1)) >= 0
			if not (walks and not is_water(terrain)) and not (swims and is_water(terrain)):
				continue
			reach.end_at(to, node, cost, blocked.has(to))


static func _add_boarding(content: ContentDB, state: GameState, army: ArmyState, reach: Pathfinder.Reach, graph: Pathfinder.Graph,
		blocked: Dictionary[Vector3i, bool], budget: int, needed: int, near: Array[MovementRules.Area]) -> void:
	var seen: Dictionary[Vector3i, bool] = {}
	for other: ArmyState in MovementRules.armies_in(state, near):
		var to: Vector3i = Pathfinder.node(other.pos)
		if other.owner < 0 or seen.has(to) or places(content, other) == 0 or not graph.knows(to):
			continue
		seen[to] = true
		var guarded: bool = blocked.has(to)
		if not guarded and (graph.closed.has(to) or spare_at(content, state, other.pos, army.owner) < needed):
			continue
		for step: Vector2i in _around(content):
			var node: Vector3i = to - Vector3i(step.x, step.y, 0)
			var there: int = 0 if node == reach.start else reach.cost_to(node)
			if there < 0 or there + 1 > budget or reach.can_attack(node) or reach.ends_at(node) or on_water(content, state, Pathfinder.pos_of(node)):
				continue
			reach.end_at(to, node, there + 1, guarded)


static func _around(content: ContentDB) -> Array[Vector2i]:
	return Pathfinder.STRAIGHT + Pathfinder.DIAGONAL if content.diagonal_movement else Pathfinder.STRAIGHT


## [param army] without its ships, for asking where it walks. In no game.
static func _on_foot(content: ContentDB, army: ArmyState) -> ArmyState:
	var walkers: ArmyState = ArmyState.new()
	walkers.owner = army.owner
	walkers.leader_id = army.leader_id
	walkers.traits = army.traits
	walkers.items = army.items
	walkers.units = army.units.filter(func(unit: UnitState) -> bool: return not is_ship(content, unit.def_id))
	return walkers


## [param army] has come to where it stands. On the water it takes the ships nobody guards there from their owners, and as many of its player's
## waiting ships into the army as it needs.
static func board(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if army.owner < 0 or not on_water(content, state, army.pos):
		return events
	if not Builders.leads(content, army):
		for other: ArmyState in state.armies_at(army.pos):
			if _takes(content, state, army.owner, other):
				events.append(_taken(other.owner, army.owner, army.pos, other.size()))
				var turned: GameEvent = Relations.hostile_act(content, state, army.owner, other.owner, content.relation_site_taken)
				if turned != null:
					events.append(turned)
				_hand_over(content, state, other, army.owner, army.pos)
	var missing: int = needs(content, army) - places(content, army)
	for waiting: ArmyState in state.armies_at(army.pos):
		if waiting.owner != army.owner or not waiting.leaderless() or missing <= 0:
			continue
		var spare: int = places(content, waiting) - needs(content, waiting)
		var kept: Array[UnitState] = []
		for unit: UnitState in waiting.units:
			var def: UnitDef = content.get_unit(unit.def_id)
			if def == null or def.carries == 0 or missing <= 0 or spare < def.carries:
				kept.append(unit)
				continue
			spare -= def.carries
			missing -= def.carries
			unit.spot = UnitState.NO_SPOT
			army.units.append(unit)
		waiting.units = kept
		if waiting.is_empty():
			state.remove_army(waiting.id)
	return events


## The ships of [param army] stay behind where it stands, or at [param coast], where it landed: it goes on without them. Returns the troops they
## wait with; null when it has none.
static func leave(content: ContentDB, state: GameState, army: ArmyState, coast: WorldPos = null) -> ArmyState:
	var ships: Array[UnitState] = _ships_of(content, army)
	if ships.is_empty():
		return null
	army.units = army.units.filter(func(unit: UnitState) -> bool: return not ships.has(unit))
	return _moor(content, state, army.owner, coast if coast != null else army.pos, ships)


static func _ships_of(content: ContentDB, army: ArmyState) -> Array[UnitState]:
	if places(content, army) == 0:
		return []
	return army.units.filter(func(unit: UnitState) -> bool: return is_ship(content, unit.def_id))


## Puts [param ships] of player [param owner] at [param pos], beside those that wait there.
static func _moor(content: ContentDB, state: GameState, owner: int, pos: WorldPos, ships: Array[UnitState]) -> ArmyState:
	var waiting: ArmyState = Leadership.guard_on(state, pos, owner)
	for ship: UnitState in ships:
		ship.spot = UnitState.NO_SPOT
	waiting.units.append_array(ships)
	waiting.rest(content)
	# Told by hand: their number changed, not their tile.
	ArmyState.moves += 1
	return waiting


static func _hand_over(content: ContentDB, state: GameState, from: ArmyState, to: int, pos: WorldPos) -> void:
	var ships: Array[UnitState] = _ships_of(content, from)
	from.units = from.units.filter(func(unit: UnitState) -> bool: return not ships.has(unit))
	if from.is_empty():
		state.remove_army(from.id)
	_moor(content, state, to, pos, ships)


static func _taken(from: int, by: int, pos: WorldPos, count: int) -> GameEvent:
	return GameEvent.make(GameEvent.SHIPS_TAKEN, {"player": by, "from": from, "count": count, "pos": pos.to_dict()})


# --- After a battle ---

## The ships of the beaten [param army] still afloat go to player [param winner], where they are; to nobody when they are independents or pirates: then they sink.
static func take_over(content: ContentDB, state: GameState, army: ArmyState, winner: int) -> Array[GameEvent]:
	var ships: Array[UnitState] = _ships_of(content, army)
	if ships.is_empty():
		return []
	if winner < 0 or Pirates.is_seat(content, state, winner):
		var lost: Array[GameEvent] = []
		for ship: UnitState in ships:
			lost.append(sink(content, state, army.owner, army.pos, ship.def_id))
		army.units = army.units.filter(func(unit: UnitState) -> bool: return not ships.has(unit))
		return lost
	var told: GameEvent = _taken(army.owner, winner, army.pos, ships.size())
	army.units = army.units.filter(func(unit: UnitState) -> bool: return not ships.has(unit))
	_moor(content, state, winner, army.pos, ships)
	return [told]


## A ship of kind [param def_id] sinks at [param pos]. On open ground beneath the sea it becomes a wreck ([member UnitDef.wreck]).
static func sink(content: ContentDB, state: GameState, owner: int, pos: WorldPos, def_id: String) -> GameEvent:
	var def: UnitDef = content.get_unit(def_id)
	var told: Dictionary = {"owner": owner, "unit": def_id, "pos": pos.to_dict(), "wreck": -1}
	var below: int = Depths.beneath(state, pos.world)
	var at: WorldPos = WorldPos.at(below, pos.cell)
	var biome: SeaDef.Biome = Depths.biome_at(content, state, at) if below >= 0 else null
	if biome != null and not def.wreck.is_empty() and state.site_at(at) == null:
		var ground: TerrainDef = content.get_terrain(state.worlds[below].terrain_at(at.cell))
		var kind: SiteDef = content.get_site(def.wreck[biome.id] if def.wreck.has(biome.id) else def.wreck["other"])
		if ground.passable and kind != null:
			var wreck: SiteState = SiteState.create(state.new_id(), kind, at)
			state.sites[wreck.id] = wreck
			told["wreck"] = wreck.id
	return GameEvent.make(GameEvent.SHIP_SUNK, told)


# --- In the water ---

## Those at sea without a place on a ship are nearer to drowning when the month ends: the last in each army.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army: ArmyState in state.owned_armies():
		if not on_water(content, state, army.pos):
			continue
		var missing: int = -spare_at(content, state, army.pos, army.owner)
		if missing <= 0:
			continue
		var losses: Dictionary[int, int] = {}
		for index: int in range(army.units.size() - 1, -1, -1):
			var unit: UnitState = army.units[index]
			var room: int = room_for(content, army, unit)
			if missing <= 0:
				break
			if room == 0:
				continue
			missing -= room
			var def: UnitDef = Traits.fighting_def(content, army, unit)
			if not def.has_rule(TraitDef.WATER_BREATHING):
				losses[unit.id] = ceili(def.hp * DROWNING / 100.0)
		if not losses.is_empty():
			Perils.hurt(content, state, army, losses, {"why": "water"}, events)
	return events


## A new month: whoever is in the water gets no farther than a tile. Run after the armies have rested.
static func hold_back(content: ContentDB, state: GameState) -> void:
	for army: ArmyState in state.owned_armies():
		if army.ap > 1 and on_water(content, state, army.pos) and spare_at(content, state, army.pos, army.owner) < 0:
			army.ap = 1


# --- Building them ---

## Where a ship built at [param site] is launched: a tile of water beside it without enemies; null for none.
static func slipway(content: ContentDB, state: GameState, site: SiteState) -> WorldPos:
	for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		var at: WorldPos = WorldPos.at(site.pos.world, site.pos.cell + step)
		if on_water(content, state, at) and ConquestRules.hostile_armies_at(content, state, at, site.owner).is_empty():
			return at
	return null


## How many of the four sides of [param pos] face water, frozen or not.
static func wet_sides(content: ContentDB, state: GameState, pos: WorldPos) -> int:
	var sides: int = 0
	for step: Vector2i in Pathfinder.STRAIGHT:
		sides += 1 if on_water(content, state, WorldPos.at(pos.world, pos.cell + step)) else 0
	return sides


## Puts a new ship of kind [param def] beside [param site].
static func launch(content: ContentDB, state: GameState, site: SiteState, def: UnitDef) -> ArmyState:
	return _moor(content, state, site.owner, slipway(content, state, site), [UnitState.create(state.new_id(), def)])

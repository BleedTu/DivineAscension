class_name Leadership
extends RefCounted
## How many troops an army's commanders can lead. Every commander has leadership points
## ([member UnitDef.leadership]); every other unit takes up command points ([member UnitDef.command_points], 1
## for most, 2 for a knight). A player's army may hold troops worth as many points as its commanders' leadership
## together. Summons and transferred troops join only where there is room; recruits and hired mercenaries
## nobody there can lead stand guard on the tile instead ([method station]); troops a
## world event brings to a full army are left on its tile as leaderless troops. An army over its limit (a
## second commander in it fell) keeps its troops but takes in no more. Neutral armies and leaderless troops
## have no limit.


## The leadership of [param army]'s commanders together.
static func of(content: ContentDB, army: ArmyState) -> int:
	var total: int = 0
	for unit: UnitState in army.units:
		var def: UnitDef = content.get_unit(unit.def_id)
		if def != null and def.commander:
			total += def.leadership
	return total


## The command points [param army]'s troops take up.
static func used(content: ContentDB, army: ArmyState) -> int:
	var total: int = 0
	for unit: UnitState in army.units:
		total += points_of(content.get_unit(unit.def_id))
	return total


## The command points one [param def] takes up (none for commanders).
static func points_of(def: UnitDef) -> int:
	return 0 if def == null or def.commander else def.command_points


## Command points [param army] can still take in (never below 0).
static func room(content: ContentDB, army: ArmyState) -> int:
	return maxi(of(content, army) - used(content, army), 0)


## Whether [param army] has a limit: a player's army with a commander.
static func limited(army: ArmyState) -> bool:
	return army.owner >= 0 and not army.leaderless()


## The player's first army on [param pos] led by a commander with room for [param points] more, or null.
static func army_with_room(content: ContentDB, state: GameState, pos: WorldPos, player_id: int, points: int) -> ArmyState:
	for army: ArmyState in state.armies_at(pos):
		if army.owner == player_id and not army.leaderless() and room(content, army) >= points:
			return army
	return null


## The army new troops of [param points] command points join on [param pos]: [param chosen] when it is the player's,
## stands there and has room, else their first army there with room; null: none, they stand guard.
static func takes(content: ContentDB, state: GameState, pos: WorldPos, player_id: int, points: int, chosen: int) -> ArmyState:
	var army: ArmyState = state.get_army(chosen)
	if army != null and army.owner == player_id and army.pos.equals(pos) and not army.leaderless() and room(content, army) >= points:
		return army
	return army_with_room(content, state, pos, player_id, points)


## [param player_id]'s troops without a commander on [param pos], made when there are none: they stand guard until a
## commander takes them in ([method ArmyState.leaderless]).
static func guard_on(state: GameState, pos: WorldPos, player_id: int) -> ArmyState:
	for army: ArmyState in state.armies_at(pos):
		if army.owner == player_id and army.leaderless() and army.band == null:
			return army
	var band: ArmyState = ArmyState.new()
	band.id = state.new_id()
	band.owner = player_id
	band.pos = pos.duplicate_pos()
	state.armies[band.id] = band
	return band


## Puts [param count] new [param unit] on [param pos]: into the army [param chosen] when it stands there and can lead
## them, else into the player's first army there that can, else they stand guard. Returns the army they are in.
static func station(content: ContentDB, state: GameState, pos: WorldPos, player_id: int, unit: UnitDef, count: int, chosen: int = -1) -> ArmyState:
	var army: ArmyState = takes(content, state, pos, player_id, points_of(unit) * count, chosen)
	var fresh: bool = false
	if army == null:
		army = guard_on(state, pos, player_id)
		fresh = army.is_empty()
	for _i: int in count:
		army.units.append(UnitState.create(state.new_id(), unit))
	if fresh:
		# They have not walked: whoever takes them in this month is not slowed by it.
		army.rest(content)
	return army


## A new army on [param giver]'s tile for [param leader], one of its units who moves there next, with as much movement left.
static func own_army(state: GameState, giver: ArmyState, leader: UnitState) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = giver.owner
	army.pos = giver.pos.duplicate_pos()
	army.leader_id = leader.id
	army.ap = giver.ap
	army.acts = giver.ap
	state.armies[army.id] = army
	return army


## Lets the commander with the most leadership in [param army] take the lead when nobody leads it: a commander never stands
## among leaderless troops. False when nobody there can (a builder only when alone).
static func take_lead(content: ContentDB, army: ArmyState) -> bool:
	if army.owner < 0 or not army.leaderless():
		return false
	var best: UnitDef = null
	for unit: UnitState in army.units:
		var def: UnitDef = content.get_unit(unit.def_id)
		if def != null and def.commander and (not def.builder or army.size() == 1) and (best == null or def.leadership > best.leadership):
			best = def
			army.leader_id = unit.id
	return best != null


## How far over its limit [param army] would be with [param gained] units added and [param lost] ones gone
## (0 when within it).
static func overload_after(content: ContentDB, army: ArmyState, gained: Array[UnitState], lost: Array[UnitState]) -> int:
	var lead: int = of(content, army)
	var points: int = used(content, army)
	for unit: UnitState in gained:
		var def: UnitDef = content.get_unit(unit.def_id)
		points += points_of(def)
		lead += def.leadership if def != null and def.commander else 0
	for unit: UnitState in lost:
		var def: UnitDef = content.get_unit(unit.def_id)
		points -= points_of(def)
		lead -= def.leadership if def != null and def.commander else 0
	return maxi(points - lead, 0)

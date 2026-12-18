class_name Leadership
extends RefCounted
## How many troops an army's commanders can lead. Every commander has leadership points
## ([member UnitDef.leadership]); every other unit takes up command points ([member UnitDef.command_points], 1
## for most, 2 for a knight). A player's army may hold troops worth as many points as its commanders' leadership
## together. Recruits, hired mercenaries, summons and transferred troops join only where there is room; troops a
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

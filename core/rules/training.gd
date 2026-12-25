class_name Training
extends RefCounted
## Turning raw units into trained ones: the training rituals ([constant RitualDef.TRAIN], the Senator's slaves
## into legionaries, slingers or gladiators) and promotion by experience ([member UnitDef.promotes_into]: a slave
## who reaches veteran becomes a trained unit at random, free, and stays a veteran).
##
## A trained or promoted unit keeps its experience, wounds and items. A trained one keeps its hit points' share
## of the whole; a promoted one gains what its new kind adds.
##
## Responsible for: training and promotion. Paying and the conditions are [CastRitualCommand]'s.


## Trains every unit [param ritual] names in [param army]: [member RitualDef.deaths] percent of them (rolled; at
## least one when the roll is above 0) die, the rest become [member RitualDef.unit]. Returns [trained, died].
static func train(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef) -> Array[int]:
	var trainees: Array[UnitState] = ritual.trainees(army)
	var into: UnitDef = content.get_unit(ritual.unit)
	if into == null or trainees.is_empty():
		return [0, 0]
	var percent: int = state.rng.range_int(ritual.deaths.x, maxi(ritual.deaths.x, ritual.deaths.y))
	var dying: int = 0
	if percent > 0:
		dying = clampi(roundi(trainees.size() * percent / 100.0), 1, trainees.size())
	for _i: int in dying:
		var unit_state: UnitState = trainees[state.rng.range_int(0, trainees.size() - 1)]
		trainees.erase(unit_state)
		army.units.erase(unit_state)
	Items.drop_from_dead(army)
	for unit_state: UnitState in trainees:
		become(content, unit_state, into)
	return [trainees.size(), dying]


## Promotes the units of [param army] that have reached the level their kind is promoted at, each into one of
## its [member UnitDef.promotes_into] at random. Returns how many.
static func promote(content: ContentDB, state: GameState, army: ArmyState) -> int:
	var promoted: int = 0
	for unit_state: UnitState in army.units:
		var def: UnitDef = content.get_unit(unit_state.def_id)
		if def == null or def.promotes_into.is_empty():
			continue
		var level: int = Experience.level_of(content, unit_state)
		if level < content.experience_level_index(def.promotes_at):
			continue
		var into: UnitDef = content.get_unit(def.promotes_into[state.rng.range_int(0, def.promotes_into.size() - 1)])
		if into == null:
			continue
		# Its hit points rise by what the new kind adds ([method Traits.fit_hp], after experience).
		unit_state.def_id = into.id
		# Stronger units need more experience for a level: it stays at the level it reached.
		unit_state.xp = maxi(unit_state.xp, Experience.needed(content, into, level))
		promoted += 1
	return promoted


## [param unit_state] becomes a unit of [param into], its hit points the same share of the whole.
static func become(content: ContentDB, unit_state: UnitState, into: UnitDef) -> void:
	var was: UnitDef = content.get_unit(unit_state.def_id)
	var share: float = float(unit_state.hp) / float(maxi(was.hp if was != null else 1, 1))
	unit_state.def_id = into.id
	unit_state.hp = clampi(roundi(into.hp * share), 1, into.hp)

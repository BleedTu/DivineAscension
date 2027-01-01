class_name PlaceUnitsCommand
extends Command
## Places some of a player's units for battle: each gets a saved spot ([member UnitState.spot]), or loses it
## ([constant UnitState.NO_SPOT]: the battle places it again). One command for any number of units, so moving a
## whole army is one step in saves and replays. Costs nothing. Like [SetFormationCommand], an attacker may
## place its units until the battle; a defender only before an attack on it is ordered.

const TYPE: String = "place_units"
## How far a spot may lie from the middle of the field (the battle keeps every unit on the field anyway).
const MAX_SPOT: int = 400

var unit_ids: Array[int] = []
var spots: Array[Vector2i] = []


static func create(player_id: int, units: Array[int], places: Array[Vector2i]) -> PlaceUnitsCommand:
	var command: PlaceUnitsCommand = PlaceUnitsCommand.new()
	command.player = player_id
	command.unit_ids = units.duplicate()
	command.spots = places.duplicate()
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	if unit_ids.is_empty() or unit_ids.size() != spots.size():
		return CommandResult.refused(Lang.t("No units chosen."))
	var holders: Dictionary[int, ArmyState] = _holders(state)
	var seen: Dictionary[int, bool] = {}
	for index: int in unit_ids.size():
		var unit_id: int = unit_ids[index]
		var place: Vector2i = spots[index]
		if not holders.has(unit_id):
			return CommandResult.refused(Lang.t("That unit is not yours."))
		if seen.has(unit_id):
			return CommandResult.refused(Lang.t("A unit can stand in one place only."))
		seen[unit_id] = true
		if place != UnitState.NO_SPOT and (not (place.x >= 0 and place.x <= MAX_SPOT or absi(place.x - UnitState.AT_SEA) <= MAX_SPOT) or absi(place.y) > MAX_SPOT):
			return CommandResult.refused(Lang.t("That place is off the field."))
		if SetFormationCommand.under_attack(state, holders[unit_id]):
			return CommandResult.refused(Lang.t("An attack on this army is ordered: too late to change its line."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var holders: Dictionary[int, ArmyState] = _holders(state)
	for index: int in unit_ids.size():
		for unit: UnitState in holders[unit_ids[index]].units:
			if unit.id == unit_ids[index]:
				unit.spot = spots[index]
	return [GameEvent.make(GameEvent.UNITS_PLACED, {"player": player, "count": unit_ids.size()})]


## The player's armies holding each of its units, by unit id.
func _holders(state: GameState) -> Dictionary[int, ArmyState]:
	var found: Dictionary[int, ArmyState] = {}
	for army: ArmyState in state.armies_of(player, true):
		for unit: UnitState in army.units:
			found[unit.id] = army
	return found


func _fields() -> Dictionary:
	var flat: Array[int] = []
	for place: Vector2i in spots:
		flat.append_array([place.x, place.y])
	return {"units": unit_ids, "spots": flat}


static func from_fields(data: Dictionary) -> PlaceUnitsCommand:
	var units: Array[int] = []
	for value: Variant in DictRead.get_array(data, "units"):
		units.append(roundi(DictRead.to_float(value)))
	var flat: Array = DictRead.get_array(data, "spots")
	var places: Array[Vector2i] = []
	for index: int in range(0, flat.size() - 1, 2):
		places.append(Vector2i(roundi(DictRead.to_float(flat[index], -1.0)), roundi(DictRead.to_float(flat[index + 1]))))
	return PlaceUnitsCommand.create(DictRead.get_int(data, "player"), units, places)

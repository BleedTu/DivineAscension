class_name DismissUnitsCommand
extends Command
## Sends troops of a player's army home for good: crippled ones that only slow it down, or any others. The
## army's leading commander cannot be dismissed (it is the army; but a builder can, [Builders]), nor can troops of an army waiting to attack.
## Items a dismissed unit wore go to the army's baggage. The units join the people of the region they stand in
## ([method Population.settle]).

const TYPE: String = "dismiss_units"

var army_id: int = 0
var unit_ids: Array[int] = []


static func create(player_id: int, army: int, units: Array[int]) -> DismissUnitsCommand:
	var command: DismissUnitsCommand = DismissUnitsCommand.new()
	command.player = player_id
	command.army_id = army
	command.unit_ids = units.duplicate()
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if army.band != null:
		return CommandResult.refused(Lang.t("A caravan goes its own way."))
	if army.attack_target != null:
		return CommandResult.refused(Lang.t("An army waiting to attack cannot dismiss troops."))
	if unit_ids.is_empty():
		return CommandResult.refused(Lang.t("No units chosen."))
	for unit_id: int in unit_ids:
		if not army.has_unit(unit_id):
			return CommandResult.refused(Lang.t("That unit is not in the army."))
		if unit_id == army.leader_id and Builders.leads(content, army):
			if not army.items.is_empty():
				return CommandResult.refused(Lang.t("The builder carries items: give them to an army first."))
		elif unit_id == army.leader_id:
			return CommandResult.refused(Lang.t("A commander cannot leave the army it leads."))
	if Ships.on_water(content, state, army.pos):
		var places: int = 0
		for unit: UnitState in army.units:
			if unit_ids.has(unit.id):
				places += content.get_unit(unit.def_id).carries - Ships.room_for(content, army, unit)
		if places > 0 and Ships.spare_at(content, state, army.pos, player) < places:
			return CommandResult.refused(Lang.t("Those aboard need that ship."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var gone: Dictionary[int, bool] = {}
	for unit_id: int in unit_ids:
		gone[unit_id] = true
	var kept: Array[UnitState] = []
	var sent: Array[UnitState] = []
	for unit: UnitState in army.units:
		if not gone.has(unit.id):
			kept.append(unit)
		else:
			sent.append(unit)
	army.units = kept
	Population.settle(content, state, army.pos, sent)
	# A tower may lack soldiers now ([Garrisons]): what it sees is worked out again.
	ArmyState.moves += 1
	# What those sent home wore stays with the army, or on the ground when nobody is left.
	Items.drop_from_dead(army)
	if army.is_empty():
		state.remove_army(army.id)
	return [GameEvent.make(GameEvent.UNITS_DISMISSED, {"player": player, "army": army_id, "units": unit_ids.duplicate()})]


func _fields() -> Dictionary:
	return {"army": army_id, "units": unit_ids.duplicate()}


static func from_fields(data: Dictionary) -> DismissUnitsCommand:
	var units: Array[int] = []
	for value: Variant in DictRead.get_array(data, "units"):
		units.append(roundi(DictRead.to_float(value, -1.0)))
	return DismissUnitsCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), units)

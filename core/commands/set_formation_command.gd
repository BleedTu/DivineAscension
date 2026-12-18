class_name SetFormationCommand
extends Command
## Sets where one of a player's armies stands in its next battles ([member ArmyState.band_order],
## [member ArmyState.band_line], [member ArmyState.merged]): its place among its side's bands from the top (-1:
## the battle picks), the line it stands in (0 the front line, 1 behind it) and whether it stands merged with
## its side's other merged armies. Costs nothing. Battles are fought at the end of the month, so a choice made
## during the month counts for them. An attacker may change its place until the battle; a defender only
## beforehand: once an enemy has ordered an attack on its tile, its line stands ([method under_attack]).

const TYPE: String = "set_formation"
## The highest place among the bands that can be set.
const MAX_ORDER: int = 99

var army_id: int = 0
var band_order: int = -1
var band_line: int = 0
var merged: bool = false


static func create(player_id: int, army: int, order: int, line: int, merge: bool) -> SetFormationCommand:
	var command: SetFormationCommand = SetFormationCommand.new()
	command.player = player_id
	command.army_id = army
	command.band_order = order
	command.band_line = line
	command.merged = merge
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if band_order < -1 or band_order > MAX_ORDER:
		return CommandResult.refused(Lang.t("No such place in the line."))
	if band_line < 0 or band_line > 1:
		return CommandResult.refused(Lang.t("An army stands in the front line or behind it."))
	if under_attack(state, army):
		return CommandResult.refused(Lang.t("An attack on this army is ordered: too late to change its line."))
	return CommandResult.accepted()


## Whether an enemy has ordered an attack on [param army]'s tile while it waits there (not attacking itself):
## then it defends in the line it was given beforehand.
static func under_attack(state: GameState, army: ArmyState) -> bool:
	if army.attack_target != null:
		return false
	for other_id: int in state.army_ids_sorted():
		var other: ArmyState = state.armies[other_id]
		if other.owner != army.owner and other.attack_target != null and other.attack_target.equals(army.pos):
			return true
	return false


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	army.band_order = band_order
	army.band_line = band_line
	army.merged = merged
	return [GameEvent.make(GameEvent.FORMATION_SET, {"player": player, "army": army_id, "order": band_order,
		"line": band_line, "merged": merged})]


func _fields() -> Dictionary:
	return {"army": army_id, "order": band_order, "line": band_line, "merged": merged}


static func from_fields(data: Dictionary) -> SetFormationCommand:
	return SetFormationCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"),
		DictRead.get_int(data, "order", -1), DictRead.get_int(data, "line"), DictRead.get_bool(data, "merged", false))

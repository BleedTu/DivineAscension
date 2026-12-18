class_name SetFormationCommand
extends Command
## Sets where one of a player's armies stands in its next battles ([member ArmyState.band_order],
## [member ArmyState.band_line], [member ArmyState.merged]): its place among its side's bands from the top (-1:
## the battle picks), the line it stands in (0 the front line, 1 behind it) and whether it stands merged with
## its side's other merged armies. Costs nothing. Battles are fought at the end of the month, so a choice made
## during the month counts for them; an army attacked keeps the place set beforehand.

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
		return CommandResult.refused("That army is not yours.")
	if band_order < -1 or band_order > MAX_ORDER:
		return CommandResult.refused("No such place in the line.")
	if band_line < 0 or band_line > 1:
		return CommandResult.refused("An army stands in the front line or behind it.")
	return CommandResult.accepted()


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

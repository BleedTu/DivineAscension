class_name SetHotkeysCommand
extends Command
## Gives a player's commanders number keys ([Hotkeys]): each army of [member army_ids] its number (1 to 9, 0 for none) and its group (0
## for none; commanders with the same group share their number). It changes nothing else about them.

const TYPE: String = "set_hotkeys"

var army_ids: Array[int] = []
var keys: Array[int] = []
var groups: Array[int] = []


## [param given]: army id -> number and group, as [method Hotkeys.assigned] returns it.
static func create(player_id: int, given: Dictionary[int, Vector2i]) -> SetHotkeysCommand:
	var command: SetHotkeysCommand = SetHotkeysCommand.new()
	command.player = player_id
	for army_id: int in given:
		command.army_ids.append(army_id)
		command.keys.append(given[army_id].x)
		command.groups.append(given[army_id].y)
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	if army_ids.is_empty() or keys.size() != army_ids.size() or groups.size() != army_ids.size():
		return CommandResult.refused(Lang.t("No commander chosen."))
	for index: int in army_ids.size():
		var army: ArmyState = state.get_army(army_ids[index])
		if army == null or army.owner != player:
			return CommandResult.refused(Lang.t("That army is not yours."))
		if keys[index] < 0 or keys[index] > Hotkeys.MOST or groups[index] < 0:
			return CommandResult.refused(Lang.t("Commanders have the numbers 1 to 9."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	for index: int in army_ids.size():
		var army: ArmyState = state.get_army(army_ids[index])
		army.hotkey = keys[index]
		army.group = groups[index]
	return []


func _fields() -> Dictionary:
	return {"armies": army_ids.duplicate(), "keys": keys.duplicate(), "groups": groups.duplicate()}


static func from_fields(data: Dictionary) -> SetHotkeysCommand:
	var command: SetHotkeysCommand = SetHotkeysCommand.new()
	command.player = DictRead.get_int(data, "player")
	for value: Variant in DictRead.get_array(data, "armies"):
		command.army_ids.append(roundi(DictRead.to_float(value, -1.0)))
	for value: Variant in DictRead.get_array(data, "keys"):
		command.keys.append(roundi(DictRead.to_float(value)))
	for value: Variant in DictRead.get_array(data, "groups"):
		command.groups.append(roundi(DictRead.to_float(value)))
	return command

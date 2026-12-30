class_name StopRiteCommand
extends Command
## A commander stops the ritual he is in the middle of ([Rites]). Blood and movement he gave so far are lost, and nobody dies.

const TYPE: String = "stop_rite"

var army_id: int = 0


static func create(player_id: int, army: int) -> StopRiteCommand:
	var command: StopRiteCommand = StopRiteCommand.new()
	command.player = player_id
	command.army_id = army
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if army.rite == null:
		return CommandResult.refused(Lang.t("He is not in the middle of a ritual."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	state.get_army(army_id).rite = null
	return []


func _fields() -> Dictionary:
	return {"army": army_id}


static func from_fields(data: Dictionary) -> StopRiteCommand:
	return StopRiteCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"))

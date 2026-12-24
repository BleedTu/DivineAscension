class_name UndoTransferCommand
extends Command
## Takes back the player's last [TransferUnitsCommand]: everybody is in the army they were in before, with the movement it had
## ([Swaps]). Refused once one of the armies did something else.

const TYPE: String = "undo_transfer"


static func create(player_id: int) -> UndoTransferCommand:
	var command: UndoTransferCommand = UndoTransferCommand.new()
	command.player = player_id
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	if not Swaps.can_undo(state, player):
		return CommandResult.refused(Lang.t("Too late to take that back."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	Swaps.undo(state)
	return [GameEvent.make(GameEvent.UNITS_TRANSFERRED, {"player": player, "from": 0, "to": 0, "units": []})]


func _fields() -> Dictionary:
	return {}


static func from_fields(data: Dictionary) -> UndoTransferCommand:
	return UndoTransferCommand.create(DictRead.get_int(data, "player"))

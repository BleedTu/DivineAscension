class_name EndTurnCommand
extends Command
## Ends the current player's turn: first their armies and builders do what is planned ([Orders]). When the last player ends theirs, the month is resolved.

const TYPE: String = "end_turn"


static func create(player_id: int) -> EndTurnCommand:
	var command: EndTurnCommand = EndTurnCommand.new()
	command.player = player_id
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, _state: GameState) -> CommandResult:
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = Orders.carry_out(content, state, player)
	events.append_array(TurnResolver.end_player_turn(content, state))
	return events


static func from_fields(data: Dictionary) -> EndTurnCommand:
	return EndTurnCommand.create(DictRead.get_int(data, "player"))

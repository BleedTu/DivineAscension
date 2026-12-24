class_name EndReignCommand
extends Command
## The player's ruler was overthrown ([method Usurpers.crown]) and they do not go on as the usurper: the game is over.

const TYPE: String = "end_reign"


static func create(player_id: int) -> EndReignCommand:
	var command: EndReignCommand = EndReignCommand.new()
	command.player = player_id
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var usurped: int = state.players[player].usurped
	if usurped <= 0 or state.turn > usurped:
		return CommandResult.refused(Lang.t("Nobody took your throne this month."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	state.players[player].is_ai = true
	state.winner = player
	state.victory = Usurpers.VICTORY
	return [GameEvent.make(GameEvent.GAME_WON, {"player": player, "victory": Usurpers.VICTORY})]


static func from_fields(data: Dictionary) -> EndReignCommand:
	return EndReignCommand.create(DictRead.get_int(data, "player"))

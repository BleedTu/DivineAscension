class_name SetCaravansCommand
extends Command
## Whether the towns of another race that a player rules send caravans for kelp ([Caravans]). Without them those people live on the player's
## store alone; the gatherers go home and are common people again.

const TYPE: String = "set_caravans"

var on: bool = true


static func create(player_id: int, send: bool) -> SetCaravansCommand:
	var command: SetCaravansCommand = SetCaravansCommand.new()
	command.player = player_id
	command.on = send
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	if state.players[player].npc or Caravans.served(content, state, state.players[player]) == null:
		return CommandResult.refused(Lang.t("Nobody you rule sends caravans."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	state.players[player].no_caravans = not on
	return [GameEvent.make(GameEvent.CARAVANS_SET, {"player": player, "on": on})]


func _fields() -> Dictionary:
	return {"on": on}


static func from_fields(data: Dictionary) -> SetCaravansCommand:
	return SetCaravansCommand.create(DictRead.get_int(data, "player"), DictRead.get_bool(data, "on", true))

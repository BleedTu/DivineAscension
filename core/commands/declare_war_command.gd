class_name DeclareWarCommand
extends Command
## A player declares war on another player it is not yet at war with ([Relations]): their relation falls to
## hostile, so each may attack the other. Costs nothing; breaking a friendship or an alliance this way is a
## hostile act like a battle.

const TYPE: String = "declare_war"

var target: int = 0


static func create(player_id: int, other: int) -> DeclareWarCommand:
	var command: DeclareWarCommand = DeclareWarCommand.new()
	command.player = player_id
	command.target = other
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	if not Relations.is_pair(state, player, target):
		return CommandResult.refused(Lang.t("There is no such player to declare war on."))
	if Relations.at_war(content, state, player, target):
		return CommandResult.refused(Lang.t("You are already at war with them."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var turned: GameEvent = Relations.hostile_act(content, state, player, target, 0, "war")
	if turned != null:
		events.append(turned)
	return events


func _fields() -> Dictionary:
	return {"target": target}


static func from_fields(data: Dictionary) -> DeclareWarCommand:
	return DeclareWarCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "target"))

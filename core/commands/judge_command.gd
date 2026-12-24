class_name JudgeCommand
extends Command
## The player decides about a leader who rebelled and gave up ([member PlayerState.prisoners], [method Usurpers.judge]): execution, which
## makes all other leaders less loyal, or mercy: they serve again, loyal for good or a traitor.

const TYPE: String = "judge"

var unit_id: int = 0
var spare: bool = false


static func create(player_id: int, unit: int, mercy: bool) -> JudgeCommand:
	var command: JudgeCommand = JudgeCommand.new()
	command.player = player_id
	command.unit_id = unit
	command.spare = mercy
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	for unit: UnitState in state.players[player].prisoners:
		if unit.id == unit_id:
			if spare and Usurpers.court_of(content, state, player) == null:
				return CommandResult.refused(Lang.t("You have no place where they could serve."))
			return CommandResult.accepted()
	return CommandResult.refused(Lang.t("They are not your prisoner."))


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	return Usurpers.judge(content, state, player, unit_id, spare)


func _fields() -> Dictionary:
	return {"unit": unit_id, "spare": spare}


static func from_fields(data: Dictionary) -> JudgeCommand:
	return JudgeCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "unit"), DictRead.get_bool(data, "spare", false))

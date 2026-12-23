class_name ChooseRulerCommand
extends Command
## Makes one of a player's leaders the ruler, when the old one is dead ([Classes]). They stay the commander they were:
## what the hero of the faction could do, they cannot.

const TYPE: String = "choose_ruler"

var unit_id: int = 0


static func create(player_id: int, unit: int) -> ChooseRulerCommand:
	var command: ChooseRulerCommand = ChooseRulerCommand.new()
	command.player = player_id
	command.unit_id = unit
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	if not state.regions or state.players[player].ruler != 0:
		return CommandResult.refused(Lang.t("Your people have a ruler."))
	for unit: UnitState in Classes.leaders_of(content, state, player):
		if unit.id == unit_id:
			return CommandResult.accepted()
	return CommandResult.refused(Lang.t("Only one of your commanders can become the ruler."))


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	state.players[player].ruler = unit_id
	return [GameEvent.make(GameEvent.RULER_CHOSEN, {"player": player, "unit": unit_id})]


func _fields() -> Dictionary:
	return {"unit": unit_id}


static func from_fields(data: Dictionary) -> ChooseRulerCommand:
	return ChooseRulerCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "unit"))

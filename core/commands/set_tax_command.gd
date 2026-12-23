class_name SetTaxCommand
extends Command
## Sets how much of a class's share of the gold its player takes; for soldiers, of their wages ([Classes]).

const TYPE: String = "set_tax"

## One of [constant ClassesDef.TAXED].
var class_id: String = ""
var percent: int = 0


static func create(player_id: int, of_class: String, to_percent: int) -> SetTaxCommand:
	var command: SetTaxCommand = SetTaxCommand.new()
	command.player = player_id
	command.class_id = of_class
	command.percent = to_percent
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	if not state.regions or not ClassesDef.TAXED.has(class_id):
		return CommandResult.refused(Lang.t("They cannot be taxed."))
	if percent < 0 or percent > 100:
		return CommandResult.refused(Lang.t("That cannot be set."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	state.players[player].taxes[class_id] = percent
	return [GameEvent.make(GameEvent.TAX_SET, {"player": player, "class": class_id, "percent": percent})]


func _fields() -> Dictionary:
	return {"class": class_id, "percent": percent}


static func from_fields(data: Dictionary) -> SetTaxCommand:
	return SetTaxCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "class"), DictRead.get_int(data, "percent"))

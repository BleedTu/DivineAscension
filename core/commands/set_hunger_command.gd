class_name SetHungerCommand
extends Command
## Whether an army with Deep Ones eats the people of the region where it stands when the month ends, and whether it drags them off ([Hunger]). Costs
## nothing and holds until it is told otherwise.

const TYPE: String = "set_hunger"

var army_id: int = 0
var eats: bool = false
var takes: bool = false


static func create(player_id: int, army: int, to_eat: bool, to_take: bool) -> SetHungerCommand:
	var command: SetHungerCommand = SetHungerCommand.new()
	command.player = player_id
	command.army_id = army
	command.eats = to_eat
	command.takes = to_take
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if (eats and not Hunger.can_eat(content, army)) or (takes and not Hunger.can_take(content, state, army)):
		return CommandResult.refused(Lang.t("There are no Deep Ones in this army."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	army.eats = eats
	army.takes = takes
	return [GameEvent.make(GameEvent.HUNGER_SET, {"player": player, "army": army_id, "eats": eats, "takes": takes})]


func _fields() -> Dictionary:
	return {"army": army_id, "eats": eats, "takes": takes}


static func from_fields(data: Dictionary) -> SetHungerCommand:
	return SetHungerCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_bool(data, "eats"), DictRead.get_bool(data, "takes"))

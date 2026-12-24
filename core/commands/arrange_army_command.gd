class_name ArrangeArmyCommand
extends Command
## Puts one of a player's armies in a formation ([member ArmyState.shape], see [Formations]): it stands in it from
## then on, and units placed by hand give up their places ([member UnitState.spot]). Costs nothing. Like
## [SetFormationCommand], a defender can change it only before an attack on it is ordered.

const TYPE: String = "arrange_army"

var army_id: int = 0
var shape: String = ArmyState.SHAPE_LINE


static func create(player_id: int, army: int, formation: String) -> ArrangeArmyCommand:
	var command: ArrangeArmyCommand = ArrangeArmyCommand.new()
	command.player = player_id
	command.army_id = army
	command.shape = formation
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if not ArmyState.SHAPES.has(shape):
		return CommandResult.refused(Lang.t("No such formation."))
	if SetFormationCommand.under_attack(state, army):
		return CommandResult.refused(Lang.t("An attack on this army is ordered: too late to change its line."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	army.shape = shape
	for unit: UnitState in army.units:
		unit.spot = UnitState.NO_SPOT
	return [GameEvent.make(GameEvent.FORMATION_SET, {"player": player, "army": army_id, "shape": shape})]


func _fields() -> Dictionary:
	return {"army": army_id, "shape": shape}


static func from_fields(data: Dictionary) -> ArrangeArmyCommand:
	return ArrangeArmyCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"),
		DictRead.get_string(data, "shape", ArmyState.SHAPE_LINE))

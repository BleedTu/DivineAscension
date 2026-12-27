class_name SetBattleOrderCommand
extends Command
## Sets what one of a player's armies does in its next battles ([member ArmyState.battle_order]) and the kind
## of enemy it prefers ([member ArmyState.battle_focus]), and for a battle at sea the side it comes from ([member ArmyState.flank]). Costs nothing. Like the battle line, an attacker may
## change them until the battle and a defender only before an attack on it is ordered
## ([method SetFormationCommand.under_attack]).

const TYPE: String = "set_battle_order"

var army_id: int = 0
var order: String = ArmyState.ORDER_AUTO
var focus: String = ""
var flank: String = ""


static func create(player_id: int, army: int, battle_order: String, battle_focus: String, from_side: String = "") -> SetBattleOrderCommand:
	var command: SetBattleOrderCommand = SetBattleOrderCommand.new()
	command.player = player_id
	command.army_id = army
	command.order = battle_order
	command.focus = battle_focus
	command.flank = from_side
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if not ArmyState.ORDERS.has(order):
		return CommandResult.refused(Lang.t("No such order."))
	if not ArmyState.FOCUSES.has(focus):
		return CommandResult.refused(Lang.t("No such kind of enemy."))
	if not ArmyState.FLANKS.has(flank):
		return CommandResult.refused(Lang.t("No such side."))
	if SetFormationCommand.under_attack(state, army):
		return CommandResult.refused(Lang.t("An attack on this army is ordered: too late to change its orders."))
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	army.battle_order = order
	army.battle_focus = focus
	army.flank = flank
	return [GameEvent.make(GameEvent.BATTLE_ORDER_SET, {"player": player, "army": army_id, "order": order,
		"focus": focus})]


func _fields() -> Dictionary:
	return {"army": army_id, "order": order, "focus": focus, "flank": flank}


static func from_fields(data: Dictionary) -> SetBattleOrderCommand:
	return SetBattleOrderCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"),
		DictRead.get_string(data, "order", ArmyState.ORDER_AUTO), DictRead.get_string(data, "focus"),
		DictRead.get_string(data, "flank"))

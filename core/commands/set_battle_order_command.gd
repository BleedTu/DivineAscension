class_name SetBattleOrderCommand
extends Command
## Sets what one of a player's armies does in its next battles: advance or hold
## ([member ArmyState.battle_order]), and the enemy army it goes for ([member ArmyState.battle_target], -1: the
## nearest). Costs nothing. Like the battle line, an attacker may change it until the battle and a defender
## only before an attack on it is ordered ([method SetFormationCommand.under_attack]).

const TYPE: String = "set_battle_order"

var army_id: int = 0
var order: int = ArmyState.ORDER_ADVANCE
var target: int = -1


static func create(player_id: int, army: int, battle_order: int, target_army: int) -> SetBattleOrderCommand:
	var command: SetBattleOrderCommand = SetBattleOrderCommand.new()
	command.player = player_id
	command.army_id = army
	command.order = battle_order
	command.target = target_army
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused("That army is not yours.")
	if order < ArmyState.ORDER_ADVANCE or order > ArmyState.ORDER_HOLD:
		return CommandResult.refused("No such order.")
	if target >= 0:
		var foe: ArmyState = state.get_army(target)
		if foe == null or foe.owner == player:
			return CommandResult.refused("Only an enemy army can be the target.")
	elif target != -1:
		return CommandResult.refused("No such army.")
	if SetFormationCommand.under_attack(state, army):
		return CommandResult.refused("An attack on this army is ordered: too late to change its orders.")
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	army.battle_order = order
	army.battle_target = target
	return [GameEvent.make(GameEvent.BATTLE_ORDER_SET, {"player": player, "army": army_id, "order": order,
		"target": target})]


func _fields() -> Dictionary:
	return {"army": army_id, "order": order, "target": target}


static func from_fields(data: Dictionary) -> SetBattleOrderCommand:
	return SetBattleOrderCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"),
		DictRead.get_int(data, "order"), DictRead.get_int(data, "target", -1))

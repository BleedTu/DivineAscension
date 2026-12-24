class_name PlanWayCommand
extends Command
## Plans the way of one of the player's armies to a tile ([member ArmyState.goal]), or drops it. The army goes there by itself when
## its player ends the turn ([Orders]), month after month. Costs nothing.

const TYPE: String = "plan_way"

var army_id: int = 0
## Null: the way is dropped.
var target: WorldPos = null


static func create(player_id: int, army: int, to: WorldPos) -> PlanWayCommand:
	var command: PlanWayCommand = PlanWayCommand.new()
	command.player = player_id
	command.army_id = army
	command.target = to.duplicate_pos() if to != null else null
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if army.leaderless():
		return CommandResult.refused(Lang.t("These troops have no commander to lead them."))
	if target != null and (target.world < 0 or target.world >= state.worlds.size() or not state.worlds[target.world].in_bounds(target.cell)):
		return CommandResult.refused(Lang.t("That tile is off the map."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	army.goal = target.duplicate_pos() if target != null and not target.equals(army.pos) else null
	# A builder sent somewhere by hand waits there with their plans.
	army.waits = not army.works.is_empty() and (army.goal != null or army.waits)
	army.told = Orders.known_near(content, state, army) if army.goal != null else ([] as Array[int])
	return [GameEvent.make(GameEvent.WAY_PLANNED, {"player": player, "army": army_id})]


func _fields() -> Dictionary:
	return {"army": army_id, "to": target.to_dict() if target != null else {}}


static func from_fields(data: Dictionary) -> PlanWayCommand:
	var to: Dictionary = DictRead.get_dict(data, "to")
	return PlanWayCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), WorldPos.from_dict(to) if not to.is_empty() else null)

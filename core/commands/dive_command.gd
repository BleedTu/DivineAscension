class_name DiveCommand
extends Command
## An army dives from the sea into the world beneath it, or comes up again: to the same tile there, for the whole month's movement
## ([method Depths.refusal] says who can). Entering a site takes it, as after any other step.

const TYPE: String = "dive"

var army_id: int = 0


static func create(player_id: int, army: int) -> DiveCommand:
	var command: DiveCommand = DiveCommand.new()
	command.player = player_id
	command.army_id = army
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null:
		return CommandResult.refused(Lang.t("That army no longer exists."))
	if army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if army.attack_target != null:
		return CommandResult.refused(Lang.t("That army is waiting to attack at the end of the month."))
	if army.leaderless():
		return CommandResult.refused(Lang.t("These troops have no commander to lead them."))
	var why: String = Depths.refusal(content, state, army)
	return CommandResult.accepted() if why.is_empty() else CommandResult.refused(why)


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var from: WorldPos = army.pos.duplicate_pos()
	# Ships stay on the water, and wait.
	Ships.leave(content, state, army)
	army.pos = Depths.other_side(content, state, army.pos)
	army.spend_all()
	army.goal = null
	army.waits = not army.works.is_empty()
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.ARMY_MOVED, {"army": army_id, "from": from.to_dict(), "to": army.pos.to_dict(),
		"path": [[army.pos.cell.x, army.pos.cell.y, army.pos.world]]}), ConquestRules.gate_crossed(army, from.world)]
	events.append_array(Ships.board(content, state, army))
	events.append_array(ConquestRules.enter(content, state, army))
	return events


func _fields() -> Dictionary:
	return {"army": army_id}


static func from_fields(data: Dictionary) -> DiveCommand:
	return DiveCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"))

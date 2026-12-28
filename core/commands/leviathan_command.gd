class_name LeviathanCommand
extends Command
## What players do with the Leviathan ([Leviathan]): an army feeds it or goes on or off at the coast, its owner lets it swim, come up or go down.

const TYPE: String = "leviathan"
const FEED: String = "feed"
const CROSS: String = "cross"
const SWIM: String = "swim"
const TURN: String = "turn"

var action: String = ""
## Feeding and crossing: the army.
var army_id: int = -1
## Swimming: where to, on the world it is on.
var cell: Vector2i = Vector2i.ZERO


static func create(player_id: int, what: String, army: int = -1, to: Vector2i = Vector2i.ZERO) -> LeviathanCommand:
	var command: LeviathanCommand = LeviathanCommand.new()
	command.player = player_id
	command.action = what
	command.army_id = army
	command.cell = to
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	if state.leviathan == null:
		return CommandResult.refused(Lang.t("No such order."))
	var why: String = ""
	if action == FEED or action == CROSS:
		var army: ArmyState = state.get_army(army_id)
		if army == null or army.owner != player:
			return CommandResult.refused(Lang.t("That army is not yours."))
		if army.leaderless():
			return CommandResult.refused(Lang.t("These troops have no commander to lead them."))
		why = Leviathan.feed_refusal(content, state, army) if action == FEED else Leviathan.cross_refusal(content, state, army)
	elif state.leviathan.owner != player:
		why = Lang.t("The Leviathan does not obey you.")
	elif action == TURN:
		why = Leviathan.turn_refusal(content, state)
	elif action == SWIM:
		if Leviathan.steps_left(content, state) <= 0:
			why = Lang.t("It has swum enough this month.")
		elif not Leviathan.reach(content, state).has(cell):
			why = Lang.t("It cannot swim there this month.")
	else:
		why = Lang.t("No such order.")
	return CommandResult.accepted() if why.is_empty() else CommandResult.refused(why)


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	match action:
		FEED:
			return Leviathan.feed(content, state, state.get_army(army_id))
		CROSS:
			return Leviathan.cross(content, state, state.get_army(army_id))
		TURN:
			return Leviathan.turn_over(content, state)
	return Leviathan.swim(content, state, WorldPos.at(Leviathan.place(state).world, cell))


func _fields() -> Dictionary:
	return {"action": action, "army": army_id, "x": cell.x, "y": cell.y}


static func from_fields(data: Dictionary) -> LeviathanCommand:
	return LeviathanCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "action"), DictRead.get_int(data, "army", -1),
		Vector2i(DictRead.get_int(data, "x"), DictRead.get_int(data, "y")))

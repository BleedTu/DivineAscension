class_name GroupMoveCommand
extends Command
## Moves several armies to the same tile together (selected with Shift). All or nothing: if any of them cannot
## get there this month (or attack it), none moves. Each army then moves as a [MoveCommand] would, in the
## order given; armies sent against the same hostile tile all wait to attack it together at the end of the
## month.

const TYPE: String = "group_move"

var army_ids: Array[int] = []
var target: WorldPos = WorldPos.new()


static func create(player_id: int, armies: Array[int], to: WorldPos) -> GroupMoveCommand:
	var command: GroupMoveCommand = GroupMoveCommand.new()
	command.player = player_id
	command.army_ids = armies.duplicate()
	command.target = to
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	if army_ids.is_empty():
		return CommandResult.refused(Lang.t("No army selected."))
	var seen: Dictionary[int, bool] = {}
	for army_id: int in army_ids:
		if seen.has(army_id):
			return CommandResult.refused(Lang.t("An army is listed twice."))
		seen[army_id] = true
		var result: CommandResult = _single(army_id).validate(content, state)
		if not result.ok:
			var army: ArmyState = state.get_army(army_id)
			var leader: UnitState = army.commander() if army != null else null
			var def: UnitDef = content.get_unit(leader.def_id) if leader != null else null
			var who: String = def.name if def != null else Lang.t("One army")
			return CommandResult.refused(Lang.t("%s cannot go there, so the armies stay together: %s") % [who, result.reason])
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army_id: int in army_ids:
		var single: MoveCommand = _single(army_id)
		# The earlier armies' moves can change the way (a site taken, a gate crossed); skip any that no longer fit.
		if state.get_army(army_id) != null and single.validate(content, state).ok:
			var happened: Array[GameEvent] = single.apply(content, state)
			events.append_array(happened)
			# Walking into a hidden enemy stops them all: what to do about it is the player's choice.
			for event: GameEvent in happened:
				if event.type == GameEvent.ARMY_HALTED:
					return events
	return events


func _single(army_id: int) -> MoveCommand:
	return MoveCommand.create(player, army_id, target)


func _fields() -> Dictionary:
	return {"armies": army_ids.duplicate(), "to": target.to_dict()}


static func from_fields(data: Dictionary) -> GroupMoveCommand:
	var armies: Array[int] = []
	for value: Variant in DictRead.get_array(data, "armies"):
		armies.append(roundi(DictRead.to_float(value, -1.0)))
	return GroupMoveCommand.create(DictRead.get_int(data, "player"), armies, WorldPos.from_dict(DictRead.get_dict(data, "to")))

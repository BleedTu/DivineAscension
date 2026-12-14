class_name MoveCommand
extends Command
## Moves an army to a tile on its world along the cheapest path, if it has the action points.

const TYPE: String = "move"

var army_id: int = 0
var target: WorldPos = WorldPos.new()


static func create(player_id: int, army: int, to: WorldPos) -> MoveCommand:
	var command: MoveCommand = MoveCommand.new()
	command.player = player_id
	command.army_id = army
	command.target = to
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null:
		return CommandResult.refused("That army no longer exists.")
	if army.owner != player:
		return CommandResult.refused("That army is not yours.")
	if target.world != army.pos.world:
		return CommandResult.refused("Armies can only reach other worlds through gates.")
	if target.world < 0 or target.world >= state.worlds.size():
		return CommandResult.refused("No such world.")
	var map: WorldMap = state.worlds[target.world]
	if not map.in_bounds(target.cell):
		return CommandResult.refused("That tile is off the map.")
	var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
	if not reach.can_reach(target.cell):
		var terrain: TerrainDef = content.get_terrain(map.terrain_at(target.cell))
		if terrain != null and not terrain.passable:
			return CommandResult.refused("%s cannot be entered." % terrain.name)
		return CommandResult.refused("Not enough movement points to get there this month.")
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
	var path: Array[Vector2i] = reach.path_to(target.cell)
	var from: WorldPos = army.pos.duplicate_pos()
	army.ap -= reach.cost_to(target.cell)
	army.pos = target.duplicate_pos()
	var path_data: Array[Array] = []
	for cell: Vector2i in path:
		path_data.append([cell.x, cell.y])
	return [GameEvent.make(GameEvent.ARMY_MOVED, {"army": army_id, "from": from.to_dict(), "to": target.to_dict(), "path": path_data})]


func _fields() -> Dictionary:
	return {"army": army_id, "to": target.to_dict()}


static func from_fields(data: Dictionary) -> MoveCommand:
	return MoveCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), WorldPos.from_dict(DictRead.get_dict(data, "to")))

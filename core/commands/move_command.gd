class_name MoveCommand
extends Command
## Moves an army along the cheapest path to a tile, if it has the action points. The path may pass through
## gates to other worlds. When the target holds hostile armies, the army moves next to it (or to the other end
## of its gate), stops there for the month and is ordered to attack: the battle is fought at the end of the
## month (see [method ConquestRules.resolve_attacks]). Entering a site takes it. Clearing the last wild guard
## or lair of a world tames it.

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
		return CommandResult.refused(Lang.t("That army no longer exists."))
	if army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if army.attack_target != null:
		return CommandResult.refused(Lang.t("That army is waiting to attack at the end of the month."))
	if army.leaderless():
		return CommandResult.refused(Lang.t("These troops have no commander to lead them."))
	if target.world < 0 or target.world >= state.worlds.size():
		return CommandResult.refused(Lang.t("No such world."))
	var map: WorldMap = state.worlds[target.world]
	if not map.in_bounds(target.cell):
		return CommandResult.refused(Lang.t("That tile is off the map."))
	var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
	var goal: Vector3i = Pathfinder.node(target)
	if not reach.can_reach(goal) and not reach.can_attack(goal):
		var spot: MovementRules.Area = MovementRules.Area.new()
		spot.world = target.world
		spot.tiles = Rect2i(target.cell, Vector2i.ONE)
		if MovementRules.closed_for(content, state, army, [spot]).has(goal):
			var site_def: SiteDef = content.get_site(state.site_at(target).def_id)
			if site_def.forbidden and site_def.open_from_rank > 0 and not Imperium.may_enter(content, state, player, site_def):
				return CommandResult.refused(Lang.t("%s is open only to senators of rank %d or higher.") % [site_def.name, site_def.open_from_rank])
			if site_def.forbidden and not Imperium.may_enter(content, state, player, site_def):
				return CommandResult.refused(Lang.t("%s is forbidden to you.") % site_def.name)
			return CommandResult.refused(Lang.t("Only a small escort may enter %s: at most %d units.") % [site_def.name, site_def.escort])
		var terrain: TerrainDef = content.get_terrain(map.terrain_at(target.cell))
		if terrain != null and not terrain.passable:
			return CommandResult.refused(Lang.t("%s cannot be entered.") % terrain.name)
		if target.world != army.pos.world and not reach.costs.has(goal):
			return CommandResult.refused(Lang.t("No gate leads there within this month's movement."))
		return CommandResult.refused(Lang.t("Not enough movement points to get there this month."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
	var goal: Vector3i = Pathfinder.node(target)
	var attacking: bool = reach.can_attack(goal)
	var path: Array[Vector3i] = reach.path_to(goal)
	var wild_before: int = ConquestRules.wild_left(content, state, target.world)
	var events: Array[GameEvent] = []
	army.ap -= reach.cost_to(goal)
	var stop: Vector3i = reach.attack_from[goal] if attacking else goal
	if stop != Pathfinder.node(army.pos):
		var from: WorldPos = army.pos.duplicate_pos()
		army.pos = Pathfinder.pos_of(stop)
		var walked: Array[Array] = []
		for step: Vector3i in path:
			if attacking and step == goal:
				break
			walked.append([step.x, step.y, step.z])
		events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army_id, "from": from.to_dict(), "to": army.pos.to_dict(), "path": walked}))
		if from.world != army.pos.world:
			events.append(ConquestRules.gate_crossed(army, from.world))
	if attacking:
		army.attack_target = target.duplicate_pos()
		army.attack_order = state.new_id()
		army.ap = 0
		events.append(GameEvent.make(GameEvent.ATTACK_ORDERED, {"army": army_id, "owner": army.owner, "target": target.to_dict(),
			"from": army.pos.to_dict()}))
		return events
	events.append_array(ConquestRules.enter(content, state, army))
	if wild_before > 0 and ConquestRules.wild_left(content, state, target.world) == 0:
		events.append(GameEvent.make(GameEvent.WORLD_TAMED, {"world": target.world, "player": player}))
	return events


func _fields() -> Dictionary:
	return {"army": army_id, "to": target.to_dict()}


static func from_fields(data: Dictionary) -> MoveCommand:
	return MoveCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), WorldPos.from_dict(DictRead.get_dict(data, "to")))

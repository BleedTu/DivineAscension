class_name MoveCommand
extends Command
## Moves an army along the cheapest path to a tile, if it has the action points. The path may pass through
## gates to other worlds. When the target holds hostile armies, the army moves next to it (or to the other end
## of its gate), stops there for the month and is ordered to attack: the battle is fought at the end of the
## month (see [method ConquestRules.resolve_attacks]). An enemy hidden on the way ([Stealth]) stops the army in
## front of it. Entering a site takes it. Clearing the last wild guard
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
	_checked = reach
	_checked_key = _key_of(state, army)
	var goal: Vector3i = Pathfinder.node(target)
	if Builders.leads(content, army) and (not ConquestRules.hostile_armies_at(content, state, target, player).is_empty() \
			or ConquestRules.garrisoned_against(content, state, state.site_at(target), player)):
		return CommandResult.refused(Lang.t("Builders attack nobody."))
	if not reach.can_reach(goal) and not reach.can_attack(goal):
		var barred: String = barred_from(content, state, army, target)
		if not barred.is_empty():
			return CommandResult.refused(barred)
		if target.world != army.pos.world and not reach.costs.has(goal):
			return CommandResult.refused(Lang.t("No gate leads there within this month's movement."))
		return CommandResult.refused(Lang.t("Not enough movement points to get there this month."))
	return CommandResult.accepted()


## Why [param army] may never enter [param to] ("" when nothing on that tile itself keeps it out): a site closed to it
## or ground nobody walks on.
static func barred_from(content: ContentDB, state: GameState, army: ArmyState, to: WorldPos) -> String:
	var spot: MovementRules.Area = MovementRules.Area.new()
	spot.world = to.world
	spot.tiles = Rect2i(to.cell, Vector2i.ONE)
	if MovementRules.closed_for(content, state, army, [spot]).has(Pathfinder.node(to)):
		var site_def: SiteDef = content.get_site(state.site_at(to).def_id)
		if site_def.forbidden and site_def.open_from_rank > 0 and not Imperium.may_enter(content, state, army.owner, site_def):
			return Lang.t("%s is open only to senators of rank %d or higher.") % [site_def.name, site_def.open_from_rank]
		if site_def.forbidden and not Imperium.may_enter(content, state, army.owner, site_def):
			return Lang.t("%s is forbidden to you.") % site_def.name
		return Lang.t("Only a small escort may enter %s: at most %d units.") % [site_def.name, site_def.escort]
	var terrain: TerrainDef = content.get_terrain(state.worlds[to.world].terrain_at(to.cell))
	if Ships.is_water(terrain):
		return Lang.t("%s: only by ship. Ships wait on the water; go aboard from the coast beside them, with a place for everyone.") % terrain.name
	if terrain != null and not terrain.passable:
		return Lang.t("%s cannot be entered.") % terrain.name
	return ""


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	# Checked just before, as every order is: nothing moved since, so where it can go is the same.
	var reach: Pathfinder.Reach = _checked if _checked != null and _checked_key == _key_of(state, army) \
		else MovementRules.reach_of(content, state, army)
	_checked = null
	var goal: Vector3i = Pathfinder.node(target)
	var attacking: bool = reach.can_attack(goal)
	var path: Array[Vector3i] = reach.path_to(goal)
	var lurking: ArmyState = null
	var found: Array[GameEvent] = []
	for index: int in path.size():
		if attacking and path[index] == goal:
			break
		var hostile: Array[ArmyState] = ConquestRules.hostile_armies_at(content, state, Pathfinder.pos_of(path[index]), army.owner)
		if not hostile.is_empty():
			lurking = hostile[0]
			for foe: ArmyState in hostile:
				if Veil.hides(content, state, foe):
					# Now they see who stands there.
					foe.bared = state.turn
					found.append(GameEvent.make(GameEvent.VEIL_PIERCED, {"player": foe.owner, "army": foe.id, "by": army.owner, "pos": foe.pos.to_dict()}))
			attacking = false
			goal = path[index - 1] if index > 0 else Pathfinder.node(army.pos)
			path = path.slice(0, index)
			break
		if reach.can_reach(path[index]):
			found.append_array(Veil.found_from(state, army.owner, Pathfinder.pos_of(path[index])))
			if not found.is_empty():
				# A hidden dock beside it: they stop and look.
				attacking = false
				goal = path[index]
				path = path.slice(0, index + 1)
				break
	# There, or on to a battle: the planned way is over. A builder sent somewhere by hand waits with their plans.
	if army.goal != null and (attacking or army.goal.equals(target)):
		army.goal = null
	army.waits = not army.works.is_empty()
	var events: Array[GameEvent] = []
	army.walk(maxi(reach.cost_to(goal), 0))
	var stop: Vector3i = reach.attack_from[goal] if attacking else goal
	if reach.ends_at(goal):
		# Aboard, or ashore: that was the month.
		army.spend_all()
	if stop != Pathfinder.node(army.pos):
		var from: WorldPos = army.pos.duplicate_pos()
		if not Ships.on_water(content, state, Pathfinder.pos_of(stop)):
			Ships.leave(content, state, army, Pathfinder.pos_of(reach.last_from[stop]) if reach.ends_at(stop) else null)
		army.pos = Pathfinder.pos_of(stop)
		var walked: Array[Array] = []
		for step: Vector3i in path:
			if attacking and step == goal:
				break
			walked.append([step.x, step.y, step.z])
		events.append(GameEvent.make(GameEvent.ARMY_MOVED, {"army": army_id, "from": from.to_dict(), "to": army.pos.to_dict(), "path": walked}))
		if from.world != army.pos.world:
			events.append(ConquestRules.gate_crossed(army, from.world))
		events.append_array(Ships.board(content, state, army))
	if attacking:
		events.append_array(_take_on_the_way(content, state, army))
		army.attack_target = target.duplicate_pos()
		army.attack_order = state.new_id()
		army.spend_all()
		events.append(GameEvent.make(GameEvent.ATTACK_ORDERED, {"army": army_id, "owner": army.owner, "target": target.to_dict(),
			"from": army.pos.to_dict()}))
		return events
	events.append_array(found)
	if lurking != null:
		events.append(GameEvent.make(GameEvent.ARMY_HALTED, {"army": army_id, "owner": army.owner, "by": lurking.owner,
			"pos": lurking.pos.to_dict()}))
	var entered: Array[GameEvent] = ConquestRules.enter(content, state, army)
	events.append_array(entered)
	# Only clearing a lair takes something wild away here: battles wait for the month's end.
	var cleared: bool = false
	for event: GameEvent in entered:
		cleared = cleared or event.type == GameEvent.LAIR_CLEARED
	if cleared and army.pos.world == target.world:
		events.append_array(ConquestRules.tame(content, state, target.world, player))
	return events


## Takes the site from which [param army] will attack, as if it had walked only that far. Not one of a player who is neither attacked nor at war
## with it: that would be a war nobody ordered.
func _take_on_the_way(content: ContentDB, state: GameState, army: ArmyState) -> Array[GameEvent]:
	var site: SiteState = state.site_at(army.pos)
	if site == null or site.owner == army.owner:
		return []
	var attacked: bool = ConquestRules.hostile_armies_at(content, state, target, army.owner).any(func(foe: ArmyState) -> bool: return foe.owner == site.owner)
	var there: SiteState = state.site_at(target)
	if site.owner >= 0 and not attacked and (there == null or there.owner != site.owner) and not Relations.at_war(content, state, army.owner, site.owner):
		return []
	return ConquestRules.enter(content, state, army)


# Where the army can go, as [method validate] found it, and the state it found it in, for [method apply].
var _checked: Pathfinder.Reach = null
var _checked_key: Array[int] = []


static func _key_of(state: GameState, army: ArmyState) -> Array[int]:
	return [state.get_instance_id(), ArmyState.moves, SiteState.changes, state.turn, army.id, army.ap, army.size()]


func _fields() -> Dictionary:
	return {"army": army_id, "to": target.to_dict()}


static func from_fields(data: Dictionary) -> MoveCommand:
	return MoveCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), WorldPos.from_dict(DictRead.get_dict(data, "to")))

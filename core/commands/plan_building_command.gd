class_name PlanBuildingCommand
extends Command
## Plans what a builder is to build and where ([member ArmyState.works]): the builder goes there and builds it by themself ([Orders]).
## It is paid for when the work begins. A builder who stands there begins at once.

const TYPE: String = "plan_building"
# What to do with the plan.
## In place of all plans but the building they are at.
const SET: String = "set"
## After all others.
const ADD: String = "add"
## Drops the plan on that tile.
const REMOVE: String = "remove"
## Sends a waiting builder on with their plans.
const RESUME: String = "resume"
const MODES: PackedStringArray = [SET, ADD, REMOVE, RESUME]
const MOST: int = 12

var army_id: int = 0
var def_id: String = ""
var pos: WorldPos = WorldPos.new()
var mode: String = SET


static func create(player_id: int, army: int, building: String, at: WorldPos, how: String = SET) -> PlanBuildingCommand:
	var command: PlanBuildingCommand = PlanBuildingCommand.new()
	command.player = player_id
	command.army_id = army
	command.def_id = building
	command.pos = at.duplicate_pos()
	command.mode = how
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if not Builders.leads(content, army):
		return CommandResult.refused(Lang.t("Only a builder can build."))
	if not MODES.has(mode):
		return CommandResult.refused(Lang.t("No such order."))
	if mode == RESUME:
		return CommandResult.accepted()
	if mode == REMOVE:
		return CommandResult.accepted() if plan_at(army, pos) >= 0 else CommandResult.refused(Lang.t("Nothing is planned there."))
	if pos.world < 0 or pos.world >= state.worlds.size() or not state.worlds[pos.world].in_bounds(pos.cell):
		return CommandResult.refused(Lang.t("That tile is off the map."))
	if not Sight.explored(state, player, pos):
		return CommandResult.refused(Lang.t("That land is unexplored."))
	if mode == ADD and army.works.size() >= MOST:
		return CommandResult.refused(Lang.t("A builder can remember at most %d plans.") % MOST)
	for other: ArmyState in state.armies_of(player):
		if plan_at(other, pos) >= 0 and (other != army or mode == ADD):
			return CommandResult.refused(Lang.t("Something is planned there already."))
	var refusal: String = BuildCommand.refusal_at(content, state, player, pos, content.get_site(def_id))
	return CommandResult.accepted() if refusal.is_empty() else CommandResult.refused(refusal)


## The number of the plan of [param army] on [param at], or -1.
static func plan_at(army: ArmyState, at: WorldPos) -> int:
	for index: int in army.works.size():
		if army.works[index].pos.equals(at):
			return index
	return -1


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	match mode:
		REMOVE:
			army.works.remove_at(plan_at(army, pos))
		SET, ADD:
			if mode == SET:
				army.works = army.works.filter(func(plan: BuildPlan) -> bool:
					var site: SiteState = state.site_at(plan.pos)
					return site != null and site.owner == player and site.building > 0)
			army.works.append(BuildPlan.make(def_id, pos))
	army.waits = false
	if mode != REMOVE:
		army.goal = null
		army.told = Orders.known_near(content, state, army)
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.WAY_PLANNED, {"player": player, "army": army_id})]
	events.append_array(Orders.start_here(content, state, army))
	return events


func _fields() -> Dictionary:
	return {"army": army_id, "def": def_id, "pos": pos.to_dict(), "mode": mode}


static func from_fields(data: Dictionary) -> PlanBuildingCommand:
	return PlanBuildingCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_string(data, "def"),
		WorldPos.from_dict(DictRead.get_dict(data, "pos")), DictRead.get_string(data, "mode", SET))

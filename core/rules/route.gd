class_name Route
extends RefCounted
## The way of an army to a tile, however far: the cheapest path, what it costs and in which month it takes each
## step. Beyond what it can do this month the way leads only over land its player has explored, around the enemies
## and closed sites they know of, so a route tells nothing they could not know. Reads the game, never changes it.

## Enough action points to search every world.
const FAR: int = 100000

var start: Vector3i = Vector3i.ZERO
var target: Vector3i = Vector3i.ZERO
## Every tile entered, the target last (the start not included), and the month each is entered in: 1 is this month.
var steps: Array[Vector3i] = []
var months: PackedInt32Array = PackedInt32Array()
## Action points for the whole way.
var cost: int = 0
## Whether it ends in an attack.
var attacking: bool = false


## How many months the way takes: 1 when the army gets there this month.
func length() -> int:
	return months[months.size() - 1]


## The way of [param army] to [param to], or null when none is known.
static func find(content: ContentDB, state: GameState, army: ArmyState, to: WorldPos) -> Route:
	var goal: Vector3i = Pathfinder.node(to)
	if goal == Pathfinder.node(army.pos):
		return null
	var reach: Pathfinder.Reach = MovementRules.reach_of(content, state, army)
	var near: bool = reach.can_reach(goal) or reach.can_attack(goal)
	if not near:
		if not Sight.explored(state, army.owner, to):
			return null
		reach = _far_reach(content, state, army, goal)
		if not reach.can_reach(goal) and not reach.can_attack(goal):
			return null
	var route: Route = Route.new()
	route.start = reach.start
	route.target = goal
	route.steps = reach.path_to(goal)
	route.cost = reach.cost_to(goal)
	route.attacking = reach.can_attack(goal)
	# Each month the army goes on until the next step costs more than it has left.
	var most: int = army.max_ap(content)
	var left: int = army.ap
	var month: int = 1
	var before: int = 0
	for step: Vector3i in route.steps:
		var total: int = reach.cost_to(step)
		if not near and total - before > left:
			month += 1
			left = most
		left -= total - before
		before = total
		route.months.append(month)
	return route


## The way of [param army] to [param goal] in any number of months, as far as its player knows the land. The search ends when it is found: nothing
## may be asked about but the goal and what lies on the way.
static func _far_reach(content: ContentDB, state: GameState, army: ArmyState, goal: Vector3i) -> Pathfinder.Reach:
	var graph: Pathfinder.Graph = MovementRules.graph_of(content, state)
	graph.costs = MovementRules.walk_costs(content, state, army)
	# What costs more than a whole month's movement is never entered.
	var most: int = army.max_ap(content)
	for terrain: TerrainDef in content.terrain.values():
		if graph.step_cost(terrain) > most:
			graph.costs[terrain.id] = -1
	graph.closed = MovementRules.closed_for(content, state, army)
	var blocked: Dictionary[Vector3i, bool] = MovementRules.blocked_for(content, state, army.owner)
	if Sight.fogged(state, army.owner):
		for world: int in state.worlds.size():
			graph.known.append(Sight.explored_mask(state, army.owner, world))
		for at: Vector3i in blocked.keys():
			var pos: WorldPos = Pathfinder.pos_of(at)
			if not Sight.sees(content, state, army.owner, pos) and state.site_at(pos) == null:
				blocked.erase(at)
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), FAR, blocked, goal)
	if not reach.can_reach(goal) and not reach.can_attack(goal):
		Ships.add_steps(content, state, army, reach, graph, blocked, FAR, [], goal)
	return reach

class_name Pathfinder
extends RefCounted
## Finds where an army can go within its action points, and the cheapest path there, across every world.
##
## Responsible for: movement costs and routes. A place is a node Vector3i(x, y, world). Entering a tile costs
## its terrain's move_cost; impassable terrain cannot be entered. A gate joins a tile to a tile on another
## world: stepping through costs [member Graph.gate_cost]. Blocked tiles (hostile armies) cannot be passed
## through, but one can be attacked as the last step from a neighbouring tile or from the other end of a gate.

## What movement sees: the worlds' maps and the gates between them.
class Graph:
	var content: ContentDB
	var worlds: Array[WorldMap] = []
	## Each gate end and the node at its other end.
	var gates: Dictionary[Vector3i, Vector3i] = {}
	var gate_cost: int = 2
	## Action points a step by terrain id (-1: cannot enter) for the army moving, when its traits change them
	## ([method Traits.move_costs]); empty: every terrain costs its move_cost.
	var costs: Dictionary[String, int] = {}
	## Nodes the army moving may not enter at all (a friend's site closed to it, [method MovementRules.closed_for]).
	var closed: Dictionary[Vector3i, bool] = {}

	## A graph of one map (world 0) with no gates, for tools and tests.
	static func single(db: ContentDB, map: WorldMap) -> Graph:
		var graph: Graph = Graph.new()
		graph.content = db
		graph.worlds.append(map)
		graph.gate_cost = db.gate_cost
		return graph

	func in_bounds(node: Vector3i) -> bool:
		return node.z >= 0 and node.z < worlds.size() and worlds[node.z].in_bounds(Vector2i(node.x, node.y))

	## The terrain of [param node], or null when it is off every map or unknown.
	func terrain_at(node: Vector3i) -> TerrainDef:
		if not in_bounds(node):
			return null
		return content.get_terrain(worlds[node.z].terrain_at(Vector2i(node.x, node.y)))

	## Action points to enter [param terrain]; -1 when it cannot be entered.
	func step_cost(terrain: TerrainDef) -> int:
		if terrain == null:
			return -1
		if costs.has(terrain.id):
			return costs[terrain.id]
		return terrain.move_cost if terrain.passable else -1

## The result of a search: every node reachable within the budget, with its cost and the step before it.
class Reach:
	var start: Vector3i = Vector3i.ZERO
	## Action points needed to reach each node.
	var costs: Dictionary[Vector3i, int] = {}
	## For each reached node, the node it was entered from.
	var came_from: Dictionary[Vector3i, Vector3i] = {}
	## Blocked nodes that can be attacked: the node the attack is made from...
	var attack_from: Dictionary[Vector3i, Vector3i] = {}
	## ...and the total action points to get there and attack.
	var attack_costs: Dictionary[Vector3i, int] = {}

	func can_reach(node: Vector3i) -> bool:
		return costs.has(node) and node != start

	func can_attack(node: Vector3i) -> bool:
		return attack_from.has(node)

	## Action points to reach (or attack) [param node]; -1 when neither is possible.
	func cost_to(node: Vector3i) -> int:
		if attack_costs.has(node):
			return attack_costs[node]
		return costs[node] if costs.has(node) else -1

	## Nodes from the first step to [param node] (the start not included); empty when unreachable.
	## For an attack, the path ends with the attacked node.
	func path_to(node: Vector3i) -> Array[Vector3i]:
		var path: Array[Vector3i] = []
		if can_attack(node):
			path = path_to(attack_from[node])
			path.append(node)
			return path
		if not can_reach(node):
			return path
		var step: Vector3i = node
		while step != start:
			path.push_front(step)
			step = came_from[step]
		return path

const STRAIGHT: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIAGONAL: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


## The node of a place.
static func node(pos: WorldPos) -> Vector3i:
	return Vector3i(pos.cell.x, pos.cell.y, pos.world)


## The place of a node.
static func pos_of(at: Vector3i) -> WorldPos:
	return WorldPos.at(at.z, Vector2i(at.x, at.y))


## Every node reachable from [param start] for at most [param budget] action points.
## [param blocked] nodes cannot be passed; those next to a reached node become attack options.
## Ties are broken the same way every run.
static func reachable(graph: Graph, start: Vector3i, budget: int, blocked: Dictionary[Vector3i, bool]) -> Reach:
	budget = maxi(budget, 0)
	var reach: Reach = Reach.new()
	reach.start = start
	reach.costs[start] = 0
	var directions: Array[Vector2i] = _directions(graph)
	# Costs are small whole numbers, so a list of buckets per cost is a fast, ordered priority queue.
	# Buckets are added only as costs are reached, so a huge budget (a whole-map search) stays cheap.
	var buckets: Array[Array] = [[start]]
	var cost: int = 0
	while cost < buckets.size():
		var bucket: Array = buckets[cost]
		var index: int = 0
		while index < bucket.size():
			var here: Vector3i = bucket[index]
			index += 1
			if reach.costs[here] != cost:
				continue
			for direction: Vector2i in directions:
				var next: Vector3i = here + Vector3i(direction.x, direction.y, 0)
				if blocked.has(next) or graph.closed.has(next):
					continue
				var step: int = graph.step_cost(graph.terrain_at(next))
				if step < 0:
					continue
				_relax(reach, buckets, here, next, cost + step, budget)
			if graph.gates.has(here):
				var far_end: Vector3i = graph.gates[here]
				if not blocked.has(far_end) and not graph.closed.has(far_end) and graph.in_bounds(far_end):
					_relax(reach, buckets, here, far_end, cost + graph.gate_cost, budget)
		cost += 1
	_find_attacks(graph, reach, directions, budget, blocked)
	return reach


static func _directions(graph: Graph) -> Array[Vector2i]:
	var directions: Array[Vector2i] = STRAIGHT.duplicate()
	if graph.content.diagonal_movement:
		directions.append_array(DIAGONAL)
	return directions


static func _relax(reach: Reach, buckets: Array[Array], from: Vector3i, next: Vector3i, next_cost: int, budget: int) -> void:
	if next_cost > budget:
		return
	if reach.costs.has(next) and reach.costs[next] <= next_cost:
		return
	reach.costs[next] = next_cost
	reach.came_from[next] = from
	while buckets.size() <= next_cost:
		buckets.append([])
	buckets[next_cost].append(next)


static func _find_attacks(graph: Graph, reach: Reach, directions: Array[Vector2i], budget: int,
		blocked: Dictionary[Vector3i, bool]) -> void:
	# Only blocked nodes next to a reached one (or through a gate from one) can be attacked: find those from the
	# reached side, since big maps block thousands of nodes far away.
	var near: Dictionary[Vector3i, bool] = {}
	for here: Vector3i in reach.costs:
		for direction: Vector2i in directions:
			var next: Vector3i = here + Vector3i(direction.x, direction.y, 0)
			if blocked.has(next):
				near[next] = true
		if graph.gates.has(here) and blocked.has(graph.gates[here]):
			near[graph.gates[here]] = true
	var targets: Array[Vector3i] = []
	targets.assign(near.keys())
	targets.sort()
	for target: Vector3i in targets:
		var step: int = graph.step_cost(graph.terrain_at(target))
		if step < 0:
			continue
		for direction: Vector2i in directions:
			_offer_attack(reach, target, target + Vector3i(direction.x, direction.y, 0), step, budget)
		if graph.gates.has(target):
			_offer_attack(reach, target, graph.gates[target], graph.gate_cost, budget)


static func _offer_attack(reach: Reach, target: Vector3i, from: Vector3i, step_cost: int, budget: int) -> void:
	if not reach.costs.has(from):
		return
	var total: int = reach.costs[from] + step_cost
	if total <= budget and (not reach.attack_costs.has(target) or total < reach.attack_costs[target]):
		reach.attack_costs[target] = total
		reach.attack_from[target] = from

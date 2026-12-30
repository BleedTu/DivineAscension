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
	## The tiles of each world the search may use, row by row (0: not); empty: all of them ([Route]).
	var known: Array[PackedByteArray] = []

	## A graph of one map (world 0) with no gates, for tools and tests.
	static func single(db: ContentDB, map: WorldMap) -> Graph:
		var graph: Graph = Graph.new()
		graph.content = db
		graph.worlds.append(map)
		graph.gate_cost = db.gate_cost
		return graph

	## Whether the search may use [param node] ([member known]).
	func knows(node: Vector3i) -> bool:
		return known.is_empty() or known[node.z].is_empty() or known[node.z][node.y * worlds[node.z].width + node.x] != 0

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

## The result of a search: every node reachable within the budget, with its cost and the way there.
class Reach:
	var start: Vector3i = Vector3i.ZERO
	## Action points needed to reach each node, in the order they were found. Made when first asked for: most
	## searches only need [method cost_to] and [method path_to].
	var costs: Dictionary[Vector3i, int]:
		get:
			if costs.is_empty():
				for index: int in _found:
					costs[_node(index)] = _dist[index]
			return costs
	## Blocked nodes that can be attacked: the node the attack is made from...
	var attack_from: Dictionary[Vector3i, Vector3i] = {}
	## ...and the total action points to get there and attack.
	var attack_costs: Dictionary[Vector3i, int] = {}
	## Nodes that can only be entered as the last step of the month ([Ships]): the node it is taken from, and the total action points.
	var last_from: Dictionary[Vector3i, Vector3i] = {}
	var last_costs: Dictionary[Vector3i, int] = {}

	# The search itself works on plain numbers: every tile of every world has one index, world after world, row
	# by row. Per tile: the cost to get there ([constant FAR]: not reached, [constant CLOSED]: may not be
	# entered) and the tile it was entered from; and the tiles in the order they were found.
	var _dist: PackedInt32Array = PackedInt32Array()
	var _from: PackedInt32Array = PackedInt32Array()
	var _found: PackedInt32Array = PackedInt32Array()
	# Each world's first index and its size; one more first index than worlds: the number of tiles.
	var _first: PackedInt32Array = PackedInt32Array([0])
	var _widths: PackedInt32Array = PackedInt32Array()
	var _heights: PackedInt32Array = PackedInt32Array()

	func can_reach(node: Vector3i) -> bool:
		return node != start and (_cost(node) >= 0 or last_from.has(node))

	## Whether the way to [param node] ends there for this month ([member last_from]).
	func ends_at(node: Vector3i) -> bool:
		return last_from.has(node)

	## Adds a last step from [param from] to [param node] for [param cost] points together, with [param attack] an attack, if none is cheaper.
	func end_at(node: Vector3i, from: Vector3i, cost: int, attack: bool) -> void:
		var steps: Dictionary[Vector3i, Vector3i] = attack_from if attack else last_from
		var totals: Dictionary[Vector3i, int] = attack_costs if attack else last_costs
		if node == start or (not attack and _cost(node) >= 0) or (totals.has(node) and totals[node] <= cost):
			return
		steps[node] = from
		totals[node] = cost

	## Every node it can walk to, in the order they were found, the start first.
	func found() -> Array[Vector3i]:
		var nodes: Array[Vector3i] = []
		for index: int in _found:
			nodes.append(_node(index))
		return nodes

	func can_attack(node: Vector3i) -> bool:
		return attack_from.has(node)

	## Action points to reach (or attack) [param node]; -1 when neither is possible.
	func cost_to(node: Vector3i) -> int:
		if attack_costs.has(node):
			return attack_costs[node]
		return last_costs[node] if last_costs.has(node) else _cost(node)

	## Nodes from the first step to [param node] (the start not included); empty when unreachable.
	## For an attack, the path ends with the attacked node.
	func path_to(node: Vector3i) -> Array[Vector3i]:
		var path: Array[Vector3i] = []
		if can_attack(node):
			path = path_to(attack_from[node])
			path.append(node)
			return path
		if last_from.has(node):
			path = path_to(last_from[node])
			path.append(node)
			return path
		if not can_reach(node):
			return path
		var index: int = _index(node)
		var end: int = _index(start)
		while index != end:
			path.append(_node(index))
			index = _from[index]
		path.reverse()
		return path

	## Action points to walk to [param node]; -1 when it was not reached.
	func _cost(node: Vector3i) -> int:
		var index: int = _index(node)
		if index < 0:
			return -1
		var cost: int = _dist[index]
		return cost if cost < FAR else -1

	## The index of [param node], or -1 when it is off every map.
	func _index(node: Vector3i) -> int:
		if node.z < 0 or node.z >= _widths.size() or node.x < 0 or node.y < 0 or node.x >= _widths[node.z] or node.y >= _heights[node.z]:
			return -1
		return _first[node.z] + node.y * _widths[node.z] + node.x

	func _node(index: int) -> Vector3i:
		var world: int = 0
		while index >= _first[world + 1]:
			world += 1
		var tile: int = index - _first[world]
		var x: int = tile % _widths[world]
		@warning_ignore("integer_division")
		return Vector3i(x, (tile - x) / _widths[world], world)

## The cost of a tile no way was found to, and of one that may not be entered.
const FAR: int = 1 << 30
const CLOSED: int = -1
const ANYWHERE: Vector3i = Vector3i(-1, -1, -1)
const STRAIGHT: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIAGONAL: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
## [constant STRAIGHT] and [constant DIAGONAL] as separate x and y steps, for the fast search.
const STEP_X: PackedInt32Array = [1, -1, 0, 0, 1, 1, -1, -1]
const STEP_Y: PackedInt32Array = [0, 0, 1, -1, 1, -1, 1, -1]


## The node of a place.
static func node(pos: WorldPos) -> Vector3i:
	return Vector3i(pos.cell.x, pos.cell.y, pos.world)


## The place of a node.
static func pos_of(at: Vector3i) -> WorldPos:
	return WorldPos.at(at.z, Vector2i(at.x, at.y))


## Every node reachable from [param start] for at most [param budget] action points.
## [param blocked] nodes cannot be passed; those next to a reached node become attack options.
## Ties are broken the same way every run. With [param until] the search ends once the best way there is known: only that node may be asked
## about then, and what lies on the way.
static func reachable(graph: Graph, start: Vector3i, budget: int, blocked: Dictionary[Vector3i, bool], until: Vector3i = ANYWHERE) -> Reach:
	budget = maxi(budget, 0)
	var reach: Reach = _blank(graph, start, blocked)
	var first: int = reach._index(start)
	if first < 0:
		return reach
	var last: int = reach._index(until)
	# Local names for the arrays: the loop below runs for every tile of the map in a long search.
	var dist: PackedInt32Array = reach._dist
	var from: PackedInt32Array = reach._from
	var found: PackedInt32Array = PackedInt32Array([first])
	dist[first] = 0
	var gates: Dictionary[int, int] = {}
	for gate: Vector3i in graph.gates:
		var near_end: int = reach._index(gate)
		var far_end: int = reach._index(graph.gates[gate])
		if near_end >= 0 and far_end >= 0:
			gates[near_end] = far_end
	var steps: int = _directions(graph).size()
	var gate_cost: int = graph.gate_cost
	# The world of the tile being looked at: its tiles' indexes, its size, its terrain and what each costs.
	var world_start: int = 0
	var world_end: int = 0
	var width: int = 0
	var height: int = 0
	var tiles: PackedByteArray = PackedByteArray()
	var step_costs: PackedInt32Array = PackedInt32Array()
	var beside: PackedInt32Array = PackedInt32Array()
	# Costs are small whole numbers, so a list of buckets per cost is a fast, ordered priority queue.
	# Buckets are added only as costs are reached, so a huge budget (a whole-map search) stays cheap.
	var buckets: Array[PackedInt32Array] = [PackedInt32Array([first])]
	var cost: int = 0
	while cost < buckets.size():
		var index: int = 0
		while cost < buckets.size() and index < buckets[cost].size():
			var here: int = buckets[cost][index]
			index += 1
			if dist[here] != cost:
				continue
			if here == last:
				buckets.clear()
				break
			if here < world_start or here >= world_end:
				var world: int = 0
				while here >= reach._first[world + 1]:
					world += 1
				world_start = reach._first[world]
				world_end = reach._first[world + 1]
				width = reach._widths[world]
				height = reach._heights[world]
				tiles = graph.worlds[world].tiles
				step_costs = _palette_costs(graph, graph.worlds[world])
				beside = PackedInt32Array([1, -1, width, -width, width + 1, 1 - width, width - 1, -width - 1])
			var tile: int = here - world_start
			var x: int = tile % width
			var inside: bool = x > 0 and x < width - 1 and tile >= width and tile < width * (height - 1)
			for direction: int in steps:
				if not inside:
					var next_x: int = x + STEP_X[direction]
					var next_tile: int = tile + beside[direction]
					if next_x < 0 or next_x >= width or next_tile < 0 or next_tile >= width * height:
						continue
				var next: int = here + beside[direction]
				var known: int = dist[next]
				if known <= cost:
					continue
				var step: int = step_costs[tiles[next - world_start]]
				var total: int = cost + step
				if step < 0 or total >= known or total > budget:
					continue
				if known == FAR:
					found.append(next)
				dist[next] = total
				from[next] = here
				while buckets.size() <= total:
					buckets.append(PackedInt32Array())
				buckets[total].append(next)
			if gates.has(here):
				var far_end: int = gates[here]
				var total: int = cost + gate_cost
				if total < dist[far_end] and total <= budget:
					if dist[far_end] == FAR:
						found.append(far_end)
					dist[far_end] = total
					from[far_end] = here
					while buckets.size() <= total:
						buckets.append(PackedInt32Array())
					buckets[total].append(far_end)
		cost += 1
	reach._dist = dist
	reach._from = from
	reach._found = found
	_find_attacks(graph, reach, budget, blocked)
	return reach


## A result with nothing reached yet, [param blocked] and [member Graph.closed] nodes marked as such.
static func _blank(graph: Graph, start: Vector3i, blocked: Dictionary[Vector3i, bool]) -> Reach:
	var reach: Reach = Reach.new()
	reach.start = start
	# Only the worlds it can get to by gates: all others count as empty, so their tiles need no place in the tables.
	var near: Dictionary[int, bool] = {start.z: true}
	var more: bool = not graph.gates.is_empty()
	while more:
		more = false
		for gate: Vector3i in graph.gates:
			if near.has(gate.z) and not near.has(graph.gates[gate].z):
				near[graph.gates[gate].z] = true
				more = true
	var total: int = 0
	for world: int in graph.worlds.size():
		var size: Vector2i = Vector2i(graph.worlds[world].width, graph.worlds[world].height) if near.has(world) else Vector2i.ZERO
		total += size.x * size.y
		reach._first.append(total)
		reach._widths.append(size.x)
		reach._heights.append(size.y)
	reach._dist.resize(total)
	reach._dist.fill(FAR)
	reach._from.resize(total)
	for world: int in graph.known.size():
		if not near.has(world):
			continue
		var tiles: PackedByteArray = graph.known[world]
		var first: int = reach._first[world]
		for tile: int in tiles.size():
			if tiles[tile] == 0:
				reach._dist[first + tile] = CLOSED
	for nodes: Dictionary[Vector3i, bool] in [blocked, graph.closed]:
		for at: Vector3i in nodes:
			var index: int = reach._index(at)
			if index >= 0:
				reach._dist[index] = CLOSED
	return reach


## Action points to enter each terrain of [param map]'s palette (-1: cannot be entered).
static func _palette_costs(graph: Graph, map: WorldMap) -> PackedInt32Array:
	var costs: PackedInt32Array = PackedInt32Array()
	for terrain_id: String in map.palette:
		costs.append(graph.step_cost(graph.content.get_terrain(terrain_id)))
	return costs


static func _directions(graph: Graph) -> Array[Vector2i]:
	var directions: Array[Vector2i] = STRAIGHT.duplicate()
	if graph.content.diagonal_movement:
		directions.append_array(DIAGONAL)
	return directions


## The attacks on [param blocked] nodes next to a reached one or through a gate from one, each from where it
## costs least (the first of equals, in the order of the directions).
static func _find_attacks(graph: Graph, reach: Reach, budget: int, blocked: Dictionary[Vector3i, bool]) -> void:
	var dist: PackedInt32Array = reach._dist
	var steps: int = _directions(graph).size()
	var step_costs: Array[PackedInt32Array] = []
	for map: WorldMap in graph.worlds:
		step_costs.append(_palette_costs(graph, map))
	# What each attack costs and the tile it is made from.
	var totals: Dictionary[Vector3i, int] = {}
	var from: Dictionary[Vector3i, int] = {}
	for target: Vector3i in blocked:
		var index: int = reach._index(target)
		if index < 0:
			continue
		var width: int = reach._widths[target.z]
		var height: int = reach._heights[target.z]
		var least: int = FAR
		var least_at: int = -1
		for direction: int in steps:
			var x: int = target.x + STEP_X[direction]
			var y: int = target.y + STEP_Y[direction]
			if x < 0 or y < 0 or x >= width or y >= height:
				continue
			var beside: int = index + STEP_Y[direction] * width + STEP_X[direction]
			var cost: int = dist[beside]
			if cost >= 0 and cost < least:
				least = cost
				least_at = beside
		var gate: int = reach._index(graph.gates[target]) if graph.gates.has(target) else -1
		if gate >= 0 and (dist[gate] < 0 or dist[gate] == FAR):
			gate = -1
		if least_at < 0 and gate < 0:
			continue
		var step: int = step_costs[target.z][graph.worlds[target.z].tiles[index - reach._first[target.z]]]
		if step < 0:
			continue
		if least_at >= 0 and least + step <= budget:
			totals[target] = least + step
			from[target] = least_at
		if gate >= 0:
			var through: int = dist[gate] + graph.gate_cost
			if through <= budget and (not totals.has(target) or through < totals[target]):
				totals[target] = through
				from[target] = gate
	var targets: Array[Vector3i] = totals.keys()
	targets.sort()
	for target: Vector3i in targets:
		reach.attack_costs[target] = totals[target]
		reach.attack_from[target] = reach._node(from[target])

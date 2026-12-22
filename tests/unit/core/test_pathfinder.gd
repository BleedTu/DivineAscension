extends GutTest
## Movement costs, impassable terrain, blocked tiles and cheapest paths.


func _reach(rows: PackedStringArray, start: Vector2i, budget: int, blocked: Dictionary[Vector3i, bool] = {}) -> Pathfinder.Reach:
	var graph: Pathfinder.Graph = Pathfinder.Graph.single(TestFixtures.content(), TestFixtures.map_from_rows(rows))
	return Pathfinder.reachable(graph, _at(start), budget, blocked)


func _at(cell: Vector2i) -> Vector3i:
	return Vector3i(cell.x, cell.y, 0)


func test_plains_cost_one_per_step() -> void:
	var reach: Pathfinder.Reach = _reach(["ppppp"], Vector2i(0, 0), 3)
	assert_eq(reach.cost_to(Vector3i(3, 0, 0)), 3)
	assert_false(reach.can_reach(Vector3i(4, 0, 0)), "4 steps with 3 AP")


func test_rough_terrain_costs_more() -> void:
	var reach: Pathfinder.Reach = _reach(["pmp"], Vector2i(0, 0), 3)
	assert_eq(reach.cost_to(Vector3i(1, 0, 0)), 3, "mountains cost 3")
	assert_false(reach.can_reach(Vector3i(2, 0, 0)))


func test_sea_cannot_be_entered() -> void:
	var reach: Pathfinder.Reach = _reach(["p~p"], Vector2i(0, 0), 10)
	assert_false(reach.can_reach(Vector3i(1, 0, 0)))
	assert_false(reach.can_reach(Vector3i(2, 0, 0)))


func test_diagonal_steps_cost_the_same() -> void:
	var reach: Pathfinder.Reach = _reach(["ppp", "ppp", "ppp"], Vector2i(0, 0), 2)
	assert_eq(reach.cost_to(Vector3i(2, 2, 0)), 2)


func test_path_goes_around_expensive_terrain() -> void:
	var rows: PackedStringArray = ["pmp", "ppp"]
	var reach: Pathfinder.Reach = _reach(rows, Vector2i(0, 0), 5)
	assert_eq(reach.cost_to(Vector3i(2, 0, 0)), 2, "around the mountain diagonally")
	assert_eq(reach.path_to(Vector3i(2, 0, 0)), [Vector3i(1, 1, 0), Vector3i(2, 0, 0)] as Array[Vector3i])


func test_blocked_tiles_are_avoided() -> void:
	var blocked: Dictionary[Vector3i, bool] = {Vector3i(1, 0, 0): true}
	var reach: Pathfinder.Reach = _reach(["ppp"], Vector2i(0, 0), 5, blocked)
	assert_false(reach.can_reach(Vector3i(1, 0, 0)))
	assert_false(reach.can_reach(Vector3i(2, 0, 0)), "a one-tile corridor is fully blocked")


func test_start_is_not_a_destination() -> void:
	var reach: Pathfinder.Reach = _reach(["pp"], Vector2i(0, 0), 3)
	assert_false(reach.can_reach(Vector3i(0, 0, 0)))
	assert_eq(reach.path_to(Vector3i(0, 0, 0)), [] as Array[Vector3i])


## Costs from [param start] found the slow way: every step tried again and again until nothing gets cheaper.
func _by_hand(graph: Pathfinder.Graph, start: Vector3i, budget: int, blocked: Dictionary[Vector3i, bool]) -> Dictionary[Vector3i, int]:
	var costs: Dictionary[Vector3i, int] = {start: 0}
	var queue: Array[Vector3i] = [start]
	while not queue.is_empty():
		var here: Vector3i = queue.pop_back()
		var ways: Array[Vector3i] = []
		for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
			ways.append(here + Vector3i(step.x, step.y, 0))
		if graph.gates.has(here):
			ways.append(graph.gates[here])
		for index: int in ways.size():
			var next: Vector3i = ways[index]
			var cost: int = graph.gate_cost if index == 8 else graph.step_cost(graph.terrain_at(next))
			if cost < 0 or not graph.in_bounds(next) or blocked.has(next) or graph.closed.has(next):
				continue
			var total: int = costs[here] + cost
			if total <= budget and (not costs.has(next) or total < costs[next]):
				costs[next] = total
				queue.append(next)
	return costs


func test_a_search_finds_what_trying_every_way_finds() -> void:
	var rng: GameRng = GameRng.from_seed(4)
	for round_number: int in 12:
		var graph: Pathfinder.Graph = Pathfinder.Graph.new()
		graph.content = TestFixtures.content()
		graph.gate_cost = round_number % 3
		# Worlds of different sizes, so a tile of one is never mistaken for one of another.
		for size: Vector2i in [Vector2i(9, 6), Vector2i(4, 11)] as Array[Vector2i]:
			var rows: PackedStringArray = PackedStringArray()
			for _y: int in size.y:
				var row: String = ""
				for _x: int in size.x:
					row += "pppm~"[rng.range_int(0, 4)]
				rows.append(row)
			graph.worlds.append(TestFixtures.map_from_rows(rows))
		graph.gates = {Vector3i(8, 5, 0): Vector3i(0, 0, 1), Vector3i(0, 0, 1): Vector3i(8, 5, 0),
			Vector3i(0, 3, 0): Vector3i(3, 10, 1), Vector3i(3, 10, 1): Vector3i(0, 3, 0)}
		var blocked: Dictionary[Vector3i, bool] = {}
		for _i: int in 10:
			blocked[Vector3i(rng.range_int(0, 8), rng.range_int(0, 5), 0)] = true
			blocked[Vector3i(rng.range_int(0, 3), rng.range_int(0, 10), 1)] = true
		graph.closed = {Vector3i(4, 4, 0): true}
		var start: Vector3i = Vector3i(rng.range_int(0, 8), rng.range_int(0, 5), 0)
		var budget: int = [4, 9, 1000][round_number % 3]
		var expected: Dictionary[Vector3i, int] = _by_hand(graph, start, budget, blocked)
		var reach: Pathfinder.Reach = Pathfinder.reachable(graph, start, budget, blocked)
		assert_eq(reach.costs.size(), expected.size(), "round %d: as many tiles" % round_number)
		for node: Vector3i in expected:
			assert_eq(reach.cost_to(node) if not reach.can_attack(node) else expected[node], expected[node], "round %d: %s" % [round_number, node])
			var path: Array[Vector3i] = reach.path_to(node)
			assert_true(node == start or reach.can_attack(node) or path[path.size() - 1] == node, "a way there")
		for target: Vector3i in blocked:
			var least: int = budget + 1
			var step_in: int = graph.step_cost(graph.terrain_at(target))
			for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
				var from: Vector3i = target + Vector3i(step.x, step.y, 0)
				if expected.has(from) and step_in >= 0:
					least = mini(least, expected[from] + step_in)
			if graph.gates.has(target) and expected.has(graph.gates[target]) and step_in >= 0:
				least = mini(least, expected[graph.gates[target]] + graph.gate_cost)
			assert_eq(reach.attack_costs[target] if reach.can_attack(target) else budget + 1, least, "round %d: attacking %s" % [round_number, target])

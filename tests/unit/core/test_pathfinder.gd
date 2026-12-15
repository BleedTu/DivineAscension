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

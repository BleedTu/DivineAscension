extends GutTest
## Battles are fought on a grid built from the overworld tile: terrain obstacles, site walls, deployment by
## rank, movement, breaking obstacles, and a log the replay can follow square by square.

const DAWN: Dictionary[String, int] = {"dawn_herald": 1, "dawn_spearman": 10, "dawn_archer": 4}


func _ranks(ids_by_rank: Dictionary) -> Dictionary[String, PackedInt32Array]:
	var typed: Dictionary[String, PackedInt32Array] = {}
	for rank: Variant in ids_by_rank.keys():
		var ids: PackedInt32Array = PackedInt32Array()
		for unit_id: Variant in ids_by_rank[rank]:
			ids.append(roundi(DictRead.to_float(unit_id)))
		typed[str(rank)] = ids
	return typed


func _field(terrain: String, layout: String, attackers: Dictionary, defenders: Dictionary, game_seed: int = 1) -> Battlefield:
	return Battlefield.build(TestFixtures.content(), GameRng.from_seed(game_seed), terrain, layout, _ranks(attackers), _ranks(defenders))


func _fight(game_seed: int, attackers: Dictionary[String, int], defenders: Dictionary[String, int], setting: Battle.Setting) -> Array:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), game_seed)
	var attacker: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), attackers)
	var defender: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), defenders)
	return [Battle.fight(core.content, core.state.rng, [attacker], [defender], setting), attacker, defender]


func _objects_of(field: Battlefield, def_id: String) -> int:
	var total: int = 0
	for cell: Vector2i in field.obstacles:
		if field.obstacles[cell].def.id == def_id:
			total += 1
	return total


func test_forests_are_full_of_trees_and_plains_are_open() -> void:
	var forest: Battlefield = _field("forest", "", {"front": [1, 2, 3]}, {"front": [4, 5]})
	var plains: Battlefield = _field("plains", "", {"front": [1, 2, 3]}, {"front": [4, 5]})
	assert_gt(_objects_of(forest, "tree"), 20)
	assert_lt(plains.obstacles.size() * 3, forest.obstacles.size())


func test_same_seed_builds_the_same_field() -> void:
	var a: Battlefield = _field("forest", "village_houses", {"front": [1, 2]}, {"front": [3]}, 7)
	var b: Battlefield = _field("forest", "village_houses", {"front": [1, 2]}, {"front": [3]}, 7)
	assert_eq(a.to_dict(), b.to_dict())


func test_sides_deploy_by_rank_from_their_own_edge() -> void:
	var field: Battlefield = _field("plains", "", {"back": [1], "mid": [2], "front": [3]}, {"front": [4], "back": [5]})
	var back: Vector2i = field.deployment[1]
	var mid: Vector2i = field.deployment[2]
	var front: Vector2i = field.deployment[3]
	assert_lt(back.x, mid.x)
	assert_lt(mid.x, front.x)
	assert_gt(field.deployment[5].x, field.deployment[4].x, "the defender's back rank is nearer its own edge")
	assert_gt(field.deployment[4].x - front.x, TestFixtures.content().middle_gap, "a gap between the armies")


func test_big_armies_widen_the_field() -> void:
	var many: Array[int] = []
	for unit_id: int in range(1, 301):
		many.append(unit_id)
	var field: Battlefield = _field("plains", "", {"front": many}, {"front": [1000]})
	assert_gt(field.width, TestFixtures.content().min_field_width)
	var cells: Dictionary[Vector2i, bool] = {}
	for unit_id: int in field.deployment:
		assert_true(field.in_bounds(field.deployment[unit_id]))
		cells[field.deployment[unit_id]] = true
	assert_eq(cells.size(), 301, "every unit has its own square")


func _ids(from: int, count: int) -> Array[int]:
	var ids: Array[int] = []
	for unit_id: int in range(from, from + count):
		ids.append(unit_id)
	return ids


func test_big_armies_meet_on_a_broad_front() -> void:
	var content: ContentDB = TestFixtures.content()
	var small: Battlefield = _field("plains", "", {"front": _ids(1, 100)}, {"front": _ids(1000, 100)})
	assert_eq(small.height, content.field_height, "armies of up to 100 squares keep the usual field")
	var big: Battlefield = _field("plains", "", {"front": _ids(1, 2000)}, {"front": _ids(5000, 500)})
	assert_eq(big.height, ceili(content.field_tallness * sqrt(2000.0)), "taller with the bigger side")
	assert_lt(big.width, big.height * 2, "not a long thin strip")
	# A huge being counts every square it covers.
	var huge: Dictionary[int, int] = {}
	for unit_id: int in range(1, 31):
		huge[unit_id] = 4
	var giants: Battlefield = Battlefield.build(content, GameRng.from_seed(1), "plains", "", _ranks({"front": _ids(1, 30)}),
		_ranks({"front": [1000]}), huge)
	assert_eq(giants.height, ceili(content.field_tallness * sqrt(30.0 * 16.0)))


func test_walled_sites_put_a_wall_with_a_gate_in_front_of_the_defender() -> void:
	var field: Battlefield = _field("plains", "citadel_walls", {"front": [1, 2]}, {"front": [3, 4]})
	assert_gt(field.wall_x, field.deployment[1].x)
	assert_lt(field.wall_x, field.deployment[3].x)
	var gates: int = 0
	for y: int in field.height:
		var piece: Battlefield.Obstacle = field.obstacle_at(Vector2i(field.wall_x, y))
		assert_not_null(piece, "the wall closes the whole column")
		assert_true(piece.def.wall)
		if piece.def.id == "iron_gate":
			gates += 1
	assert_eq(gates, TestFixtures.content().get_battle_layout("citadel_walls").gate_size)


func test_battles_on_the_map_use_the_tiles_terrain_and_site() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pf"]))
	TestFixtures.add_site(core, "town", Vector2i(1, 0))
	var setting: Battle.Setting = Battle.Setting.at(core.content, core.state, WorldPos.at(0, Vector2i(1, 0)))
	assert_eq(setting.terrain_id, "forest")
	assert_eq(setting.layout_id, "town_palisade")


func test_units_close_in_and_fight() -> void:
	var result: Array = _fight(3, DAWN, {"militia": 6}, Battle.Setting.of("plains"))
	var report: Battle.Report = result[0]
	var kinds: Dictionary[String, int] = {}
	for action: Dictionary in report.actions:
		var kind: String = DictRead.get_string(action, "kind")
		kinds[kind] = (kinds[kind] if kinds.has(kind) else 0) + 1
	assert_gt(kinds["move"] if kinds.has("move") else 0, 0)
	assert_gt(kinds["strike"] if kinds.has("strike") else 0, 0)
	assert_eq(report.winner, Battle.ATTACKER)


## The squares a unit covers with its top-left square on [param anchor].
func _block(anchor: Vector2i, footprint: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dy: int in footprint:
		for dx: int in footprint:
			cells.append(anchor + Vector2i(dx, dy))
	return cells


## Steps between the nearest squares of two blocks (1 = touching).
func _gap(a: Vector2i, a_size: int, b: Vector2i, b_size: int) -> int:
	var gap_x: int = maxi(maxi(b.x - (a.x + a_size - 1), a.x - (b.x + b_size - 1)), 0)
	var gap_y: int = maxi(maxi(b.y - (a.y + a_size - 1), a.y - (b.y + b_size - 1)), 0)
	return maxi(gap_x, gap_y)


## Follows a battle log square by square and checks every move: no further than the unit's speed, on the
## field, never onto an obstacle (fliers excepted) or another unit (large beings by every square they cover), and every melee
## strike between touching units.
func _check_log(report: Battle.Report) -> void:
	var where: Dictionary[int, Vector2i] = {}
	var sizes: Dictionary[int, int] = {}
	var speed: Dictionary[int, int] = {}
	var defs: Dictionary[int, String] = {}
	var fliers: Dictionary[int, bool] = {}
	for entry: Dictionary in report.units:
		var unit_id: int = DictRead.get_int(entry, "uid")
		defs[unit_id] = DictRead.get_string(entry, "def")
		where[unit_id] = Vector2i(DictRead.get_int(entry, "x"), DictRead.get_int(entry, "y"))
		sizes[unit_id] = DictRead.get_int(entry, "size", 1)
		speed[unit_id] = TestFixtures.content().get_unit(DictRead.get_string(entry, "def")).battle_move
		if DictRead.get_string_array(entry, "traits").has("flying"):
			fliers[unit_id] = true
	var width: int = DictRead.get_int(report.field, "width")
	var height: int = DictRead.get_int(report.field, "height")
	var objects: Dictionary[Vector2i, bool] = {}
	var object_cells: Dictionary[int, Vector2i] = {}
	for entry: Dictionary in DictRead.get_dict_array(report.field, "objects"):
		var cell: Vector2i = Vector2i(DictRead.get_int(entry, "x"), DictRead.get_int(entry, "y"))
		objects[cell] = true
		object_cells[DictRead.get_int(entry, "oid")] = cell
	var gone: Dictionary[int, bool] = {}
	for action: Dictionary in report.actions:
		match DictRead.get_string(action, "kind"):
			"move":
				var unit_id: int = DictRead.get_int(action, "unit")
				var to: Vector2i = Vector2i(DictRead.get_int(action, "x"), DictRead.get_int(action, "y"))
				var step: Vector2i = (to - where[unit_id]).abs()
				assert_lte(maxi(step.x, step.y), speed[unit_id], "unit %d moved too far" % unit_id)
				for cell: Vector2i in _block(to, sizes[unit_id]):
					assert_true(cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height, "unit %d left the field" % unit_id)
					assert_false(objects.has(cell) and not fliers.has(unit_id), "unit %d walked into an obstacle" % unit_id)
				for other: int in where:
					if other != unit_id and not gone.has(other):
						assert_gt(_gap(where[other], sizes[other], to, sizes[unit_id]), 0,
							"units %d and %d share a square" % [unit_id, other])
				where[unit_id] = to
			"strike":
				var actor: int = DictRead.get_int(action, "actor")
				var target: int = DictRead.get_int(action, "target")
				if not DictRead.get_bool(action, "ranged"):
					var def: UnitDef = TestFixtures.content().get_unit(defs[actor])
					assert_between(_gap(where[actor], sizes[actor], where[target], sizes[target]), 1, def.melee_reach(),
						"melee needs an enemy within the weapon's reach")
				if DictRead.get_bool(action, "killed"):
					gone[target] = true
			"tick":
				if DictRead.get_bool(action, "killed"):
					gone[DictRead.get_int(action, "unit")] = true
			"flee":
				gone[DictRead.get_int(action, "unit")] = true
			"break":
				if DictRead.get_bool(action, "destroyed"):
					objects.erase(object_cells[DictRead.get_int(action, "object")])


func test_moves_are_one_square_at_a_time_and_never_share_a_square() -> void:
	var result: Array = _fight(5, DAWN, {"wolf": 6, "brute": 1}, Battle.Setting.of("forest", "village_houses"))
	var report: Battle.Report = result[0]
	_check_log(report)


func test_melee_strikes_are_between_neighbours() -> void:
	var result: Array = _fight(4, {"dawn_herald": 1, "dawn_spearman": 8}, {"bandit": 8}, Battle.Setting.of("hills"))
	var report: Battle.Report = result[0]
	_check_log(report)


func test_large_beings_cover_a_block_of_squares() -> void:
	var field: Battlefield = Battlefield.build(TestFixtures.content(), GameRng.from_seed(1), "plains", "",
		_ranks({"front": [1, 2, 3, 4]}), _ranks({"front": [5, 6]}), {2: 2, 3: 3, 5: 3})
	var covered: Dictionary[Vector2i, int] = {}
	for unit_id: int in field.deployment:
		for cell: Vector2i in _block(field.deployment[unit_id], field.size_of(unit_id)):
			assert_true(field.in_bounds(cell), "unit %d deploys off the field" % unit_id)
			assert_false(covered.has(cell), "units %d and %d deploy on the same square" % [unit_id, covered.get(cell, 0)])
			covered[cell] = unit_id
	assert_eq(covered.size(), 1 + 4 + 9 + 1 + 9 + 1, "each unit covers size x size squares")
	assert_gt(field.deployment[3].x, field.deployment[1].x, "the biggest stand nearest the enemy")
	assert_lt(field.deployment[5].x, field.deployment[6].x, "for the defender too")


func test_a_dragon_fights_as_one_huge_body() -> void:
	for game_seed: int in [1, 2, 3]:
		var result: Array = _fight(game_seed, {"dawn_herald": 1, "dawn_spearman": 15, "dawn_archer": 4, "sunguard": 3},
			{"red_dragon": 1, "brute": 2}, Battle.Setting.of("hills"))
		var report: Battle.Report = result[0]
		_check_log(report)
		var dragon_size: int = 0
		var attackers_on_it: Dictionary[int, bool] = {}
		for entry: Dictionary in report.units:
			if DictRead.get_string(entry, "def") == "red_dragon":
				dragon_size = DictRead.get_int(entry, "size")
				for action: Dictionary in report.actions:
					if DictRead.get_string(action, "kind") == "strike" and not DictRead.get_bool(action, "ranged") \
							and DictRead.get_int(action, "target") == DictRead.get_int(entry, "uid"):
						attackers_on_it[DictRead.get_int(action, "actor")] = true
		assert_eq(dragon_size, 3)
		assert_gt(attackers_on_it.size(), 1, "several units can surround a large being at once")


func test_an_enormous_being_covers_four_by_four_squares_and_fights_as_one_body() -> void:
	var field: Battlefield = Battlefield.build(TestFixtures.content(), GameRng.from_seed(1), "plains", "",
		_ranks({"front": [1, 2, 3]}), _ranks({"front": [4, 5]}), {2: 4, 4: 4})
	var covered: Dictionary[Vector2i, int] = {}
	for unit_id: int in field.deployment:
		for cell: Vector2i in _block(field.deployment[unit_id], field.size_of(unit_id)):
			assert_true(field.in_bounds(cell), "unit %d deploys off the field" % unit_id)
			assert_false(covered.has(cell), "two units deploy on one square")
			covered[cell] = unit_id
	assert_eq(covered.size(), 1 + 16 + 1 + 16 + 1, "a size 4 being covers 16 squares")
	# A dragon made enormous, in a content of its own (the shared one stays as it is).
	var content: ContentDB = ContentDB.load_from_dir()
	content.get_unit("red_dragon").size = 4
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 2)
	core.content = content
	var attacker: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 15, "sunguard": 3})
	var defender: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), {"red_dragon": 1, "brute": 1})
	var report: Battle.Report = Battle.fight(content, core.state.rng, [attacker], [defender], Battle.Setting.of("hills"))
	_check_log(report)
	var sizes: Array[int] = []
	for entry: Dictionary in report.units:
		if DictRead.get_string(entry, "def") == "red_dragon":
			sizes.append(DictRead.get_int(entry, "size"))
	assert_eq(sizes, [4] as Array[int])


func test_attackers_break_through_a_palisade_to_win() -> void:
	var result: Array = _fight(2, {"dawn_herald": 1, "dawn_spearman": 15}, {"militia": 4}, Battle.Setting.of("plains", "town_palisade"))
	var report: Battle.Report = result[0]
	var broke: int = 0
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "break" and DictRead.get_bool(action, "destroyed"):
			broke += 1
	assert_gt(broke, 0, "a way through the wall was broken open")
	assert_eq(report.winner, Battle.ATTACKER)


func test_defenders_never_break_their_own_walls() -> void:
	var result: Array = _fight(6, {"dawn_herald": 1, "dawn_archer": 8}, {"militia": 8}, Battle.Setting.of("plains", "citadel_walls"))
	var report: Battle.Report = result[0]
	var defenders: Dictionary[int, bool] = {}
	for entry: Dictionary in report.units:
		if DictRead.get_int(entry, "side") == Battle.DEFENDER:
			defenders[DictRead.get_int(entry, "uid")] = true
	assert_eq(defenders.size(), 8)
	var walls: Dictionary[int, bool] = {}
	for entry: Dictionary in DictRead.get_dict_array(report.field, "objects"):
		if TestFixtures.content().get_battle_object(DictRead.get_string(entry, "def")).wall:
			walls[DictRead.get_int(entry, "oid")] = true
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "break" and defenders.has(DictRead.get_int(action, "actor")):
			assert_false(walls.has(DictRead.get_int(action, "object")), "a defender hit its own wall")


func test_distances_go_around_walls_for_the_defender() -> void:
	var field: Battlefield = _field("plains", "citadel_walls", {"front": [1]}, {"front": [2]})
	var attacker_cell: Vector2i = field.deployment[1]
	var defender_cell: Vector2i = field.deployment[2]
	var for_defender: PackedInt32Array = field.distances([attacker_cell], Battle.DEFENDER, {})
	assert_eq(for_defender[defender_cell.y * field.width + defender_cell.x], Battlefield.BLOCKED, "walled in")
	var for_attacker: PackedInt32Array = field.distances([defender_cell], Battle.ATTACKER, {})
	assert_lt(for_attacker[attacker_cell.y * field.width + attacker_cell.x], Battlefield.BLOCKED, "the attacker can break in")


func test_content_links_battle_objects_layouts_and_terrain() -> void:
	var db: ContentDB = TestFixtures.content()
	for site_id: String in db.sites:
		var layout: String = db.get_site(site_id).battle_layout
		if not layout.is_empty():
			assert_not_null(db.get_battle_layout(layout), site_id)
	for terrain_id: String in db.terrain_order:
		for scatter: BattleLayoutDef.Scatter in db.get_terrain(terrain_id).battle:
			assert_not_null(db.get_battle_object(scatter.object), terrain_id)

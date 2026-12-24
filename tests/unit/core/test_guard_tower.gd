extends GutTest
## The Guard Tower ([Garrisons], [Battlefield]): built by a builder, it does something only with its soldiers; its battle map with
## a walled room in the defender's zone; and the AI's towers.

const TOWER: String = "guard_tower"

var core: GameCore


## A strip of 12 x 5 plains, one region that obeys player 0, whose citadel stands at its left end.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _row: int in 5:
		rows.append("pppppppppppp")
	core = TestFixtures.arena(rows)
	var map: RegionMap = RegionMap.new()
	map.width = 12
	map.tiles.resize(60)
	var region: RegionMap.Region = RegionMap.Region.new()
	region.centre = Vector2i(0, 2)
	region.middle = Vector2i(5, 2)
	region.land = 60
	region.obeys = 0
	map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	core.state.armies.clear()
	Population.start(core.content, core.state)
	region.free = {"human": 400}
	region.start = 400
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(60)
		levels.fill(100 if id == 0 else 0)
		map.set_strength(id, levels)
	for resource_id: String in core.content.resource_order:
		core.state.players[0].resources[resource_id] = 1000
	core.state.players[0].home_site = TestFixtures.add_site(core, "citadel", Vector2i(0, 2), 0).id
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)


func _army(player: int, cell: Vector2i, units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, player, cell, units)


func _reason(command: Command) -> String:
	return command.validate(core.content, core.state).reason


func _fort(cell: Vector2i) -> int:
	return RegionControl.parts_at(core.content, core.state, 0, 0, cell, null, false).fort


func _muster(units: Dictionary[String, int], spots: Dictionary[int, Vector2i] = {}) -> Battle.Report:
	var defenders: ArmyState = _army(0, Vector2i(9, 2), units)
	for index: int in spots:
		defenders.units[index].spot = spots[index]
	return Battle.muster(core.content, GameRng.from_seed(1), [_army(1, Vector2i(10, 2), {"militia": 5})] as Array[ArmyState],
		[defenders] as Array[ArmyState], Battle.Setting.of("plains", TOWER))


## Those of the defenders of [param report] who stand in the tower.
func _inside(report: Battle.Report) -> Array[Dictionary]:
	var room: Rect2i = Battlefield.frame_of(report.field).tower
	return report.units.filter(func(shown: Dictionary) -> bool:
		return DictRead.get_int(shown, "side") == Battle.DEFENDER and room.has_point(Vector2i(DictRead.get_int(shown, "x"), DictRead.get_int(shown, "y"))))


func test_a_builder_puts_it_up_in_five_months_without_workers() -> void:
	var builder: ArmyState = _army(0, Vector2i(9, 2), {"builder": 1})
	assert_true(core.submit(BuildCommand.create(0, builder.id, TOWER)).ok)
	assert_eq(core.state.players[0].resources["stone"], 1000 - 120)
	assert_eq(core.state.worlds[0].regions.list[0].free["human"], 400, "nobody has to work there")
	var tower: SiteState = core.state.site_at(WorldPos.at(0, Vector2i(9, 2)))
	assert_eq(Battle.Setting.at(core.content, core.state, tower.pos).layout_id, "", "no walls while it is built")
	assert_eq(ConquestRules.wall_factor(core.content, tower), 1.0)
	for _count: int in 5:
		assert_gt(tower.building, 0)
		Population.month_passed(core.content, core.state)
	assert_eq(tower.building, 0)
	assert_eq(Battle.Setting.at(core.content, core.state, tower.pos).layout_id, TOWER)


func test_it_does_something_only_with_ten_soldiers() -> void:
	core.state.fog = true
	core.state.players[0].is_ai = false
	var tower: SiteState = TestFixtures.add_site(core, TOWER, Vector2i(10, 2), 0)
	var far: WorldPos = WorldPos.at(0, Vector2i(5, 2))
	var recruit: RecruitCommand = RecruitCommand.create(0, tower.id, "dawn_archer")
	var builder: ArmyState = _army(0, Vector2i(10, 2), {"builder": 1})
	var without: int = _fort(Vector2i(10, 2))
	assert_string_contains(_reason(recruit), "10 of your soldiers must stand here")
	assert_eq(Garrisons.at(core.content, core.state, tower), 0, "a builder is no soldier")
	core.state.remove_army(builder.id)
	assert_false(Sight.sees(core.content, core.state, 0, far))
	var army: ArmyState = _army(0, Vector2i(10, 2), {"captain": 1, "dawn_archer": 12})
	assert_true(Garrisons.mans(core.content, core.state, tower))
	assert_eq(_fort(Vector2i(10, 2)), 40)
	assert_lt(without, 40)
	assert_gt(_fort(Vector2i(8, 2)), 20, "it fades with distance")
	assert_true(Sight.sees(core.content, core.state, 0, far), "seven tiles")
	var ids: Array[int] = []
	for index: int in range(1, 11):
		ids.append(army.units[index].id)
	assert_true(core.submit(TransferUnitsCommand.create(0, army.id, TransferUnitsCommand.LEAVE, ids)).ok)
	assert_eq(Garrisons.staying(core.state, tower), 10)
	army.pos = WorldPos.at(0, Vector2i(9, 2))
	assert_true(core.submit(recruit).ok, "the ten who stay are enough")
	assert_eq(_reason(recruit), "This site has recruited all it can this month.", "one group a month")
	assert_eq(_reason(RecruitCommand.create(0, tower.id, "chronomancer")), "This site has recruited all it can this month.")
	var left: ArmyState = Leadership.guard_on(core.state, tower.pos, 0)
	var sent: Array[int] = []
	for index: int in left.units.size() - 9:
		sent.append(left.units[index].id)
	assert_true(core.submit(DismissUnitsCommand.create(0, left.id, sent)).ok)
	assert_eq(_fort(Vector2i(10, 2)), without, "nine are too few")
	assert_false(Sight.sees(core.content, core.state, 0, WorldPos.at(0, Vector2i(4, 2))))


func test_its_battle_map_is_a_square_walled_room_for_sixty_four() -> void:
	var report: Battle.Report = _muster({"captain": 1, "dawn_swordsman": 70, "dawn_archer": 9})
	var field: Battlefield = Battlefield.frame_of(report.field)
	assert_eq(field.tower.grow(1).size, Vector2i(10, 10), "with its walls")
	assert_gt(field.tower.position.x - 1, field.zones[1].x - 1, "inside the defender's zone")
	var gates: int = 0
	for cell_x: int in range(field.tower.position.x - 1, field.tower.end.x + 1):
		for cell_y: int in range(field.tower.position.y - 1, field.tower.end.y + 1):
			var cell: Vector2i = Vector2i(cell_x, cell_y)
			assert_eq(field.obstacles.has(cell), not field.tower.has_point(cell), "walls all around %s" % cell)
	for object: Dictionary in DictRead.get_dict_array(report.field, "objects"):
		if DictRead.get_string(object, "def") == "iron_gate":
			gates += 1
			assert_eq(DictRead.get_int(object, "x"), field.tower.position.x - 1, "toward the attacker")
	assert_eq(gates, 2)
	var inside: Array[Dictionary] = _inside(report)
	assert_eq(inside.size(), 64, "full, the others stand around it")
	var archers: int = 0
	var captains: int = 0
	for shown: Dictionary in inside:
		archers += 1 if DictRead.get_string(shown, "def") == "dawn_archer" else 0
		captains += 1 if DictRead.get_string(shown, "def") == "captain" else 0
	assert_eq([archers, captains], [9, 1], "archers and commanders first")


func test_units_can_be_placed_inside_and_outside_but_not_on_the_walls() -> void:
	var report: Battle.Report = _muster({"captain": 1, "dawn_archer": 3}, {0: Vector2i(3, 0), 1: Vector2i(0, 5), 2: Vector2i(1, 0), 3: Vector2i(4, 1)})
	var field: Battlefield = Battlefield.frame_of(report.field)
	for shown: Dictionary in report.units:
		if DictRead.get_int(shown, "side") == Battle.DEFENDER:
			assert_false(field.obstacles.has(Vector2i(DictRead.get_int(shown, "x"), DictRead.get_int(shown, "y"))))
	assert_between(_inside(report).size(), 2, 3)
	assert_true(field.fits(field.tower.position, 2, Battle.DEFENDER, {}))
	assert_false(field.fits(field.tower.position - Vector2i.ONE, 1, Battle.DEFENDER, {}), "a wall")


func test_everyone_inside_is_raised_and_no_melee_through_the_walls() -> void:
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = core.content
	strike.field = Battlefield.build(core.content, GameRng.from_seed(1), "plains", TOWER, {"front": PackedInt32Array([1])}, {"front": PackedInt32Array([2])})
	var room: Rect2i = strike.field.tower
	var made: Array[Battle.Fighter] = []
	for spot: Array in [["dawn_swordsman", 1, room.position], ["dawn_archer", 0, room.position - Vector2i(2, 0)], ["dawn_archer", 1, room.position + Vector2i(1, 0)],
			["dawn_archer", 0, room.position + Vector2i(3, 3)]]:
		var fighter: Battle.Fighter = Battle.Fighter.new()
		var named: String = spot[0]
		fighter.unit = UnitState.create(core.state.new_id(), core.content.get_unit(named))
		fighter.def = core.content.get_unit(named)
		fighter.hp = fighter.def.hp
		fighter.side = spot[1]
		fighter.cell = spot[2]
		made.append(fighter)
	assert_almost_eq(Battle._shot_bonus(strike, made[1], made[0]), -0.25, 0.001, "also a swordsman")
	assert_almost_eq(Battle._shot_bonus(strike, made[2], made[1]), 0.1, 0.001, "down")
	assert_almost_eq(Battle._shot_bonus(strike, made[3], made[0]), 0.0, 0.001, "an attacker who is inside too")
	var crowd: BattleCrowd = BattleCrowd.of(strike.field, made)
	assert_true(Battle.struck_over(strike.field, crowd, made[1], 2).is_empty(), "the wall is between them")
	strike.field.obstacles.erase(room.position - Vector2i(1, 0))
	assert_false(Battle.struck_over(strike.field, crowd, made[1], 2).is_empty(), "through a breach")


func test_a_tower_makes_few_strong() -> void:
	var held: Dictionary[String, int] = {"": 0, TOWER: 0}
	for layout: String in held:
		for game_seed: int in 8:
			var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(game_seed + 1),
				[_army(1, Vector2i(10, 2), {"captain": 1, "dawn_swordsman": 20, "dawn_archer": 8})] as Array[ArmyState],
				[_army(0, Vector2i(9, 2), {"captain": 1, "dawn_swordsman": 18, "dawn_archer": 8})] as Array[ArmyState], Battle.Setting.of("plains", layout))
			held[layout] += 1 if report.winner == Battle.DEFENDER else 0
	assert_gt(held[TOWER], held[""] + 1)


func test_men_charge_from_the_tower_and_those_around_it_wait() -> void:
	var defenders: ArmyState = _army(0, Vector2i(9, 2), {"captain": 1, "dawn_swordsman": 70, "dawn_archer": 8})
	defenders.battle_order = ArmyState.ORDER_SORTIE
	var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(3), [_army(1, Vector2i(10, 2), {"captain": 1, "dawn_swordsman": 60, "dawn_archer": 20})] as Array[ArmyState],
		[defenders] as Array[ArmyState], Battle.Setting.of("plains", TOWER))
	var first_gate: int = 0
	var first_move: int = 0
	var mine: Dictionary[int, bool] = {}
	for unit: UnitState in defenders.units:
		mine[unit.id] = true
	for shown: Dictionary in report.units:
		if DictRead.get_int(shown, "side") == Battle.DEFENDER:
			mine[DictRead.get_int(shown, "uid")] = true
	for action: Dictionary in report.actions:
		if first_gate == 0 and DictRead.get_string(action, "kind") == "gate":
			first_gate = DictRead.get_int(action, "round")
		if first_move == 0 and DictRead.get_string(action, "kind") == "move" and mine.has(DictRead.get_int(action, "unit")):
			first_move = DictRead.get_int(action, "round")
	assert_gt(first_gate, 1, "not at once")
	assert_gt(first_move, 1, "nor do those outside run off")


func test_the_ai_builds_a_tower_and_leaves_its_soldiers_there() -> void:
	core.state.players[0].is_ai = true
	_army(0, Vector2i(0, 2), {"captain": 1, "dawn_swordsman": 45})
	TestFixtures.add_site(core, "village", Vector2i(10, 2), 0)
	var wanted: Array[LandPlanner.Spot] = LandPlanner.spots(core, 0).filter(func(spot: LandPlanner.Spot) -> bool: return spot.building.id == TOWER)
	assert_eq(wanted.size(), 1)
	assert_gt(wanted[0].pos.cell.x, 6, "near the village, far from home")
	var tower: SiteState = TestFixtures.add_site(core, TOWER, Vector2i(4, 2), 0)
	assert_true(LandPlanner.spots(core, 0).filter(func(spot: LandPlanner.Spot) -> bool: return spot.building.id == TOWER).is_empty(), "one at a time")
	for _count: int in 6:
		for army: ArmyState in core.state.armies_of(0, true):
			army.rest(core.content)
		core.state.current_player = 0
		ConquestBot.play_turn(core, 0)
	assert_gte(Garrisons.staying(core.state, tower), 10)
	assert_true(Garrisons.mans(core.content, core.state, tower))

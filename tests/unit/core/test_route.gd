extends GutTest
## The way of an army over several months ([Route]), and recruits joining the commander chosen for them.


func test_a_way_within_the_month() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pfp", "ppp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var route: Route = Route.find(core.content, core.state, army, WorldPos.at(0, Vector2i(2, 0)))
	assert_eq(route.length(), 1)
	assert_eq(route.cost, core.reach_of(army.id).cost_to(Vector3i(2, 0, 0)))
	assert_eq(route.steps[route.steps.size() - 1], Vector3i(2, 0, 0))
	assert_false(route.attacking)
	assert_null(Route.find(core.content, core.state, army, army.pos), "it is there")


func test_a_long_way_counts_its_months() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppppppppp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var most: int = army.max_ap(core.content)
	army.ap = 1
	var route: Route = Route.find(core.content, core.state, army, WorldPos.at(0, Vector2i(11, 0)))
	assert_eq(route.cost, 11)
	assert_eq(route.months[0], 1)
	assert_eq(route.months[1], 2, "one step was left this month")
	assert_eq(route.length(), 1 + ceili(10.0 / most))
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(11, 0), {"wolf": 1})
	route = Route.find(core.content, core.state, army, WorldPos.at(0, Vector2i(11, 0)))
	assert_true(route.attacking)
	assert_eq(route.cost, 11)


func test_no_way_over_water_or_through_a_month_too_short() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["p~pp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	assert_null(Route.find(core.content, core.state, army, WorldPos.at(0, Vector2i(3, 0))))


func test_far_ways_keep_to_explored_land() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppppppppppppppppp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	core.state.fog = true
	var far: WorldPos = WorldPos.at(0, Vector2i(19, 0))
	assert_null(Route.find(core.content, core.state, army, far), "unexplored")
	Sight.explore(core.content, core.state, 0)
	var mask: PackedByteArray = Sight.explored_mask(core.state, 0, 0).duplicate()
	mask[19] = Sight.MARK
	core.state.players[0].explored[0] = mask
	assert_null(Route.find(core.content, core.state, army, far), "nobody knows the land between")
	mask.fill(Sight.MARK)
	core.state.players[0].explored[0] = mask
	assert_not_null(Route.find(core.content, core.state, army, far))
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(12, 0), {"wolf": 1})
	assert_not_null(Route.find(core.content, core.state, army, far), "an enemy out of sight is not given away")


func test_recruits_join_the_chosen_commander() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	var first: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var second: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	for resource_id: String in core.state.players[0].resources:
		core.state.players[0].resources[resource_id] = 1000
	var order: Command = CommandCodec.from_dict(RecruitCommand.create(0, citadel.id, "dawn_archer", second.id).to_dict())
	assert_true(core.submit(order).ok)
	assert_eq(first.units.size(), 1)
	assert_gt(second.units.size(), 1)
	core.state.players[0].offers = PackedStringArray(["silver_knight_2"])
	var before: int = second.units.size()
	assert_true(core.submit(HireMercenaryCommand.create(0, "silver_knight_2", citadel.id, second.id)).ok)
	assert_gt(second.units.size(), before)
	assert_eq(first.units.size(), 1)
	second.pos = WorldPos.at(0, Vector2i(2, 0))
	assert_true(core.submit(RecruitCommand.create(0, citadel.id, "dawn_archer", second.id)).ok)
	assert_gt(first.units.size(), 1, "the chosen one is elsewhere: another commander here takes them")


func test_a_slow_army_goes_around_ground_it_can_never_enter() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppmpp", "ppmpp", "ppmpp", "ppppp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "brute": 1})
	assert_lt(army.max_ap(core.content), core.content.get_terrain("mountains").move_cost)
	var route: Route = Route.find(core.content, core.state, army, WorldPos.at(0, Vector2i(3, 0)))
	for step: Vector3i in route.steps:
		assert_ne(core.state.worlds[0].terrain_at(Vector2i(step.x, step.y)), "mountains")
	assert_null(Route.find(core.content, core.state, army, WorldPos.at(0, Vector2i(2, 1))), "nor can it be sent there")

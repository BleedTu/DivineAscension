extends GutTest
## Elites who supervise buildings ([Supervisors]) and buildings that are enlarged ([GrowCommand]). Numbers:
## data/classes.json "work", data/sites.json.

const HERE: Vector2i = Vector2i.ZERO

var core: GameCore


## A strip of plains, one region that obeys player 0, with 400 free people and a farm of theirs that has its workers.
func before_each() -> void:
	TestFixtures.even_ground(true)
	core = TestFixtures.arena(PackedStringArray(["pppppp", "pppppp", "pppppp"]))
	var map: RegionMap = RegionMap.new()
	map.width = 6
	map.tiles.resize(18)
	var region: RegionMap.Region = RegionMap.Region.new()
	region.centre = Vector2i(2, 1)
	region.middle = region.centre
	region.land = 18
	region.obeys = 0
	map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	core.state.armies.clear()
	Population.start(core.content, core.state)
	region.elites.clear()
	region.free["human"] = 430
	region.start = 430
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(18)
		levels.fill(100 if id == 0 else 0)
		map.set_strength(id, levels)
	for resource_id: String in core.content.resource_order:
		core.state.players[0].resources[resource_id] = 1000
	_open("farm", Vector2i(1, 1))
	# On the farm, to enlarge it.
	TestFixtures.add_army(core, 0, Vector2i(1, 1), {"builder": 1})


func after_each() -> void:
	TestFixtures.even_ground(false)


func _open(def_id: String, cell: Vector2i) -> SiteState:
	var site: SiteState = TestFixtures.add_site(core, def_id, cell, 0)
	assert_true(Population.hire(core.content, core.state, site))
	return site


func _farm() -> SiteState:
	return core.state.site_at(WorldPos.at(0, Vector2i(1, 1)))


func _region() -> RegionMap.Region:
	return core.state.worlds[0].regions.list[0]


func _percent(site: SiteState) -> int:
	return Supervisors.percent(core.content, core.state, site)


func _months(count: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for _month: int in count:
		events.append_array(Population.month_passed(core.content, core.state))
	return events


func test_a_building_without_a_supervisor_makes_little() -> void:
	assert_eq(_percent(_farm()), 30)
	assert_eq(WorldRules.site_income(core.content, core.state, _farm())["food"], 2, "30 percent of 8")
	_region().elites["human"] = 1
	assert_eq(_percent(_farm()), 100)
	assert_eq(WorldRules.site_income(core.content, core.state, _farm())["food"], 8)
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(4, 1), 0)
	assert_eq(_percent(village), 100, "a settlement needs none")


func test_supervisors_go_where_they_bring_the_most() -> void:
	var great: SiteState = _open("farm_3", Vector2i(3, 1))
	_region().elites["human"] = 1
	assert_eq([_percent(_farm()), _percent(great)], [30, 65], "a great farm wants two")
	_region().elites["human"] = 4
	assert_eq([_percent(_farm()), _percent(great)], [100, 100])
	assert_eq(Supervisors.idle(core.content, core.state, HERE), 1)
	assert_eq(Supervisors.wanted(core.content, core.state, HERE), 3)
	_region().elites["human"] = 1
	great.owner = 1
	assert_eq([_percent(_farm()), _percent(great)], [100, 30], "whom the region obeys comes first")
	Population.release(core.state, _farm())
	assert_eq(_percent(great), 65, "nobody supervises a closed one")


func test_a_farm_is_enlarged_twice() -> void:
	var farm: SiteState = _farm()
	assert_false(GrowCommand.create(1, farm.id).validate(core.content, core.state).ok, "not theirs")
	assert_true(core.submit(CommandCodec.from_dict(GrowCommand.create(0, farm.id).to_dict())).ok)
	assert_eq([core.state.players[0].resources["gold"], core.state.players[0].resources["wood"], core.state.players[0].resources["stone"]], [850, 940, 970])
	assert_eq(farm.worker_count(), 60, "the new workers help to build")
	_region().elites["human"] = 3
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 8, "it goes on as it was")
	var events: Array[GameEvent] = _months(4)
	assert_eq(events.map(func(event: GameEvent) -> String: return event.type), [GameEvent.SITE_GREW])
	assert_eq(farm.def_id, "farm_2")
	assert_eq(WorldRules.site_income(core.content, core.state, farm), {"gold": 5, "food": 20} as Dictionary[String, int])
	assert_true(core.submit(GrowCommand.create(0, farm.id)).ok)
	_months(6)
	assert_eq([farm.def_id, farm.worker_count()], ["farm_3", 100])
	assert_eq(WorldRules.site_income(core.content, core.state, farm), {"gold": 10, "food": 40} as Dictionary[String, int])
	assert_eq(GrowCommand.create(0, farm.id).validate(core.content, core.state).reason, "It cannot grow.")


func test_enlarging_waits_for_its_workers() -> void:
	var farm: SiteState = _farm()
	_region().free["human"] = 29
	assert_string_contains(GrowCommand.create(0, farm.id).validate(core.content, core.state).reason, "30 more free people")
	_region().free["human"] = 30
	assert_true(core.submit(GrowCommand.create(0, farm.id)).ok)
	farm.workers["human"] = 40
	_region().free["human"] = 10
	assert_true(Population.works(core.content, core.state, farm), "enough for the old one")
	_months(1)
	assert_eq(farm.growing, 4, "too few to build")
	_region().free["human"] = 25
	_months(1)
	assert_eq([farm.growing, farm.worker_count()], [3, 60], "they come when there are enough")
	assert_true(core.submit(WorkCommand.create(0, farm.id, false)).ok)
	_months(1)
	assert_eq([farm.growing, farm.worker_count()], [3, 0], "closed, it stands still")
	_region().free["human"] = 35
	assert_true(core.submit(WorkCommand.create(0, farm.id, true)).ok)
	assert_eq(farm.worker_count(), 30, "it can at least work as it is")


func test_every_working_building_has_three_tiers() -> void:
	for id: String in ["farm", "mine", "quarry", "lumber_camp", "salt_works"]:
		var small: SiteDef = core.content.get_site(id)
		var large: SiteDef = core.content.get_site(small.grows.into)
		var great: SiteDef = core.content.get_site(large.grows.into)
		assert_eq([small.workers, large.workers, great.workers], [30, 60, 100], id)
		assert_eq([small.supervisors, large.supervisors, great.supervisors], [1, 1, 2], id)
		assert_null(great.grows)
		for resource_id: String in small.income:
			assert_eq(great.income[resource_id], small.income[resource_id] * 5, id)


func test_players_start_with_a_few_elites_at_home() -> void:
	var setup: GameSetup = GameSetup.create(5, core.content.world_order[0])
	setup.regions = true
	setup.map_size = 64
	setup.add_seat("A", core.content.faction_order[0], false).add_seat("B", core.content.faction_order[1], false)
	var game: GameCore = GameCore.new_game(core.content, setup)
	var all: int = 0
	for region: RegionMap.Region in game.state.worlds[0].regions.list:
		all += region.elite_people()
	var at_home: int = 0
	for id: int in 2:
		var region: RegionMap.Region = Population.region_at(game.state, game.state.get_site(game.state.players[id].home_site).pos)
		assert_between(region.elite_people(), 3, 5)
		at_home += region.elite_people()
	assert_eq(all, at_home, "nowhere else")


func test_the_ai_enlarges_what_it_can_supervise() -> void:
	TestFixtures.add_army(core, 0, Vector2i(5, 1), {"dawn_herald": 1, "dawn_spearman": 20})
	var enlarges: Callable = func(spot: LandPlanner.Spot) -> bool: return spot.site_id != 0
	assert_false(LandPlanner.spots(core, 0).any(enlarges), "no elites")
	_region().elites["human"] = 1
	var wanted: Array[LandPlanner.Spot] = LandPlanner.spots(core, 0).filter(enlarges)
	assert_eq(wanted.size(), 1)
	LandPlanner.direct_builders(core, 0, wanted)
	assert_eq(_farm().growing, 4)
	assert_false(LandPlanner.spots(core, 0).any(enlarges), "it grows already")

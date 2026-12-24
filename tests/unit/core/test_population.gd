extends GutTest
## The people of the regions ([Population]): growth, workers, recruits, building ([BuildCommand]) and closing sites
## ([WorkCommand]).


func before_each() -> void:
	TestFixtures.even_ground(true)


func after_each() -> void:
	TestFixtures.even_ground(false)


## A strip of 12 x 3 divided by hand into a left (region 0) and a right half (region 1), 200 people in each. Columns 0 to
## 5 are plains, 6 to 8 hills, the rest plains. Player 0 has strength 60 everywhere.
func _strip() -> GameCore:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppphhhppp", "pppppphhhppp", "pppppphhhppp"]))
	var map: RegionMap = RegionMap.new()
	map.width = 12
	for tile: int in 36:
		map.tiles.append(0 if tile % 12 < 6 else 1)
	for index: int in 2:
		var region: RegionMap.Region = RegionMap.Region.new()
		region.centre = Vector2i(2 + index * 6, 1)
		region.middle = region.centre
		region.land = 18
		map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	Population.start(core.content, core.state)
	for region: RegionMap.Region in map.list:
		region.free["human"] = 200
		region.start = 200
		# Enough to supervise what the tests build.
		region.elites["human"] = 1
	_hold(core, 0, 60)
	return core


func _hold(core: GameCore, player: int, level: int) -> void:
	var levels: PackedByteArray = PackedByteArray()
	levels.resize(36)
	levels.fill(level)
	core.state.worlds[0].regions.set_strength(player, levels)


func _region(core: GameCore, index: int = 0) -> RegionMap.Region:
	return core.state.worlds[0].regions.list[index]


func _rich(core: GameCore, player: int = 0) -> void:
	for resource_id: String in core.content.resource_order:
		core.state.players[player].resources[resource_id] = 1000


func _reason(core: GameCore, command: Command) -> String:
	return command.validate(core.content, core.state).reason


func _new_game(game_seed: int) -> GameCore:
	var setup: GameSetup = TestFixtures.two_humans(game_seed)
	setup.map_size = 64
	setup.regions = true
	return GameCore.new_game(TestFixtures.content(), setup)


func test_a_new_game_settles_every_region_and_staffs_its_sites() -> void:
	var core: GameCore = _new_game(11)
	var map: RegionMap = core.state.worlds[0].regions
	assert_true(map.peopled)
	var working: PackedInt32Array = Population.workers_by_region(core.state, map, 0)
	var people: PackedInt32Array = PackedInt32Array()
	people.resize(map.list.size())
	people.fill(40)
	for site: SiteState in core.state.sites_on(0):
		var def: SiteDef = core.content.get_site(site.def_id)
		people[map.region_at(site.pos.cell)] += def.people
		if def.workers > 0 and def.build != null:
			assert_true(def.build.terrain.has(core.state.worlds[0].terrain_at(site.pos.cell)), "%s on its own ground" % def.id)
	for region: int in map.list.size():
		if map.list[region].ocean:
			assert_eq(map.list[region].free_people(), 0)
			continue
		assert_eq(map.list[region].residents() + working[region], people[region], "nobody lost or counted twice")
		assert_eq(map.list[region].start, people[region])
	var home: SiteState = core.state.get_site(core.state.players[0].home_site)
	assert_gt(Population.region_at(core.state, home.pos).start, 289, "a home has 250 people and its land 40")


func test_free_people_multiply_and_parts_of_a_person_are_kept() -> void:
	var core: GameCore = _strip()
	for region: int in 2:
		TestFixtures.add_site(core, "town", core.state.worlds[0].regions.list[region].centre)
	_region(core).free["human"] = 110
	Population.month_passed(core.content, core.state)
	assert_eq(_region(core).free["human"], 112, "2.2 born")
	for _month: int in 4:
		Population.month_passed(core.content, core.state)
	assert_eq(_region(core).free["human"], 121, "the parts add up to another one")
	assert_eq(_region(core, 1).free["human"], 220)


func test_workers_add_nobody() -> void:
	var core: GameCore = _strip()
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(1, 1), 0)
	assert_true(Population.hire(core.content, core.state, farm))
	assert_eq(_region(core).free["human"], 170)
	assert_eq(Population.births(core.content, _region(core))["human"], 3, "2% of the 170 free ones")


func test_a_site_without_workers_pays_nothing() -> void:
	var core: GameCore = _strip()
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(1, 1), 0)
	assert_eq(WorldRules.site_income(core.content, core.state, farm), {} as Dictionary[String, int])
	assert_true(core.submit(WorkCommand.create(0, farm.id, true)).ok)
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 8)
	assert_eq(_reason(core, WorkCommand.create(0, farm.id, true)), "It is open already.")
	assert_true(core.submit(WorkCommand.create(0, farm.id, false)).ok)
	assert_eq(_region(core).free["human"], 200, "all free again")
	assert_true(WorldRules.site_income(core.content, core.state, farm).is_empty())
	_region(core).free["human"] = 29
	assert_string_contains(_reason(core, WorkCommand.create(0, farm.id, true)), "30 free people")
	core.state.regions = false
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 8, "without regions nobody is needed")


func test_building_takes_the_price_the_people_and_three_months() -> void:
	var core: GameCore = _strip()
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(7, 1), {"builder": 1})
	_rich(core)
	assert_string_contains(_reason(core, BuildCommand.create(0, army.id, "farm")), "Only on")
	assert_eq(_reason(core, BuildCommand.create(0, army.id, "village")), "That cannot be built.")
	army.walk(1)
	assert_true(core.submit(BuildCommand.create(0, army.id, "quarry")).ok)
	var quarry: SiteState = core.state.site_at(army.pos)
	assert_eq(quarry.owner, 0)
	assert_eq(army.ap, 0)
	assert_eq(core.state.players[0].resources["gold"], 960)
	assert_eq(core.state.players[0].resources["wood"], 985)
	assert_eq(_region(core, 1).free["human"], 170)
	assert_string_contains(_reason(core, BuildCommand.create(0, army.id, "quarry")), "a site on this tile")
	for _month: int in 2:
		assert_eq(Population.month_passed(core.content, core.state).size(), 0)
		assert_true(WorldRules.site_income(core.content, core.state, quarry).is_empty(), "not built yet")
	var events: Array[GameEvent] = Population.month_passed(core.content, core.state)
	assert_eq(events[0].type, GameEvent.BUILDING_DONE)
	assert_eq(WorldRules.site_income(core.content, core.state, quarry)["stone"], 6)


func test_a_building_site_without_workers_stands_still_and_an_enemy_finishes_it() -> void:
	var core: GameCore = _strip()
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"builder": 1})
	_rich(core)
	assert_true(core.submit(BuildCommand.create(0, army.id, "farm")).ok)
	var farm: SiteState = core.state.site_at(army.pos)
	core.submit(WorkCommand.create(0, farm.id, false))
	Population.month_passed(core.content, core.state)
	assert_eq(farm.building, 3)
	core.submit(WorkCommand.create(0, farm.id, true))
	farm.owner = 1
	Population.month_passed(core.content, core.state)
	assert_eq(farm.building, 3, "not with someone else's builder")
	army.owner = 1
	for _month: int in 3:
		Population.month_passed(core.content, core.state)
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 8, "it goes on for its new holder")


func test_the_people_obey_whoever_controls_their_region_most() -> void:
	var core: GameCore = _strip()
	var pos: WorldPos = WorldPos.at(0, Vector2i(1, 1))
	assert_eq(Population.commander_of(core.content, core.state, 0, 0), 0)
	_hold(core, 1, 60)
	assert_eq(Population.commander_of(core.content, core.state, 0, 0), GameState.NOBODY, "two as strong as each other")
	assert_false(Population.obey(core.content, core.state, 0, pos))
	_hold(core, 1, 70)
	assert_true(Population.obey(core.content, core.state, 1, pos))
	_hold(core, 0, 24)
	_hold(core, 1, 0)
	assert_eq(Population.commander_of(core.content, core.state, 0, 0), GameState.NOBODY, "24 is too little")
	assert_false(Population.obey(core.content, core.state, 0, pos))
	# Nobody commands the region, but player 1 controls this tile.
	var levels: PackedByteArray = PackedByteArray()
	levels.resize(36)
	levels[13] = 40
	core.state.worlds[0].regions.set_strength(1, levels)
	assert_true(Population.obey(core.content, core.state, 1, pos))
	assert_false(Population.obey(core.content, core.state, 1, WorldPos.at(0, Vector2i(3, 1))))


func test_recruits_come_from_the_free_people_and_dismissed_ones_settle() -> void:
	var core: GameCore = _strip()
	_rich(core)
	var home: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(2, 1), 0)
	core.state.players[0].home_site = home.id
	assert_true(core.submit(RecruitCommand.create(0, home.id, "dawn_spearman")).ok)
	assert_eq(_region(core).free["human"], 195)
	_region(core).free["human"] = 4
	assert_string_contains(_reason(core, RecruitCommand.create(0, home.id, "dawn_spearman")), "only 4 free people")
	assert_true(RecruitCommand.create(0, home.id, "dawn_archer").validate(core.content, core.state).ok)
	assert_true(RecruitCommand.create(0, home.id, "chronomancer").validate(core.content, core.state).ok, "a god is not one of the people")
	_hold(core, 0, 0)
	_hold(core, 1, 90)
	assert_true(RecruitCommand.create(0, home.id, "dawn_archer").validate(core.content, core.state).ok, "always at your own home")
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(8, 1), {"captain": 1, "militia": 3})
	var sent: Array[int] = []
	for unit: UnitState in army.units:
		if unit.id != army.leader_id:
			sent.append(unit.id)
	assert_true(core.submit(DismissUnitsCommand.create(0, army.id, sent)).ok)
	assert_eq(_region(core, 1).free["human"], 203)


func test_a_town_recruits_troops_where_the_people_obey() -> void:
	var core: GameCore = _strip()
	_rich(core)
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(2, 1), 0)
	assert_eq(_reason(core, RecruitCommand.create(0, town.id, "chronomancer")), "Commanders are recruited at your home only.")
	for _group: int in 2:
		assert_true(core.submit(RecruitCommand.create(0, town.id, "dawn_archer")).ok)
	assert_eq(_reason(core, RecruitCommand.create(0, town.id, "dawn_archer")), "This site has recruited all it can this month.")
	town.recruited_count = 0
	_hold(core, 1, 90)
	assert_string_contains(_reason(core, RecruitCommand.create(0, town.id, "dawn_archer")), "do not obey")
	core.state.regions = false
	assert_eq(_reason(core, RecruitCommand.create(0, town.id, "dawn_archer")), "Nobody can be recruited here.", "as it was without regions")


func test_levies_are_people_and_slaves_are_not() -> void:
	var core: GameCore = _strip()
	_rich(core)
	TestFixtures.add_site(core, "hamlet", Vector2i(2, 1), 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 1), {"captain": 1})
	army.rest(core.content)
	assert_true(core.submit(CastRitualCommand.create(0, army.id, "raise_levies")).ok)
	assert_eq(_region(core).free["human"], 196)
	army.rest(core.content)
	_region(core).free["human"] = 3
	assert_string_contains(_reason(core, CastRitualCommand.create(0, army.id, "raise_levies")), "only 3 free people")
	assert_eq(Population.race_of(core.content, core.content.get_unit("slave")), "")
	assert_eq(Population.race_of(core.content, core.content.get_unit("sellsword")), "human")


func test_a_region_remembers_how_many_lived_there() -> void:
	var core: GameCore = _new_game(5)
	var home: SiteState = core.state.get_site(core.state.players[0].home_site)
	var region: RegionMap.Region = Population.region_at(core.state, home.pos)
	var index: int = core.state.worlds[0].regions.region_at(home.pos.cell)
	assert_eq(region.history.size(), 1, "from the start")
	assert_eq(region.history[0], region.residents() + Population.workers_in(core.content, core.state, 0, index))
	Population.month_passed(core.content, core.state)
	assert_eq(region.history.size(), 2)
	assert_eq(region.history[1], region.residents() + Population.workers_in(core.content, core.state, 0, index))
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	var loaded: GameCore = GameCore.from_save_dict(core.content, parsed)
	assert_eq(loaded.state.worlds[0].regions.list[index].history, region.history)
	for _month: int in RegionMap.HISTORY:
		region.remember(7)
	assert_eq(region.history.size(), RegionMap.HISTORY, "the oldest months are forgotten")
	assert_eq(region.history[0], 7)


func test_a_save_keeps_the_people_and_their_work() -> void:
	var core: GameCore = _new_game(5)
	var army: ArmyState = core.state.armies_of(0)[0]
	TestFixtures.play_random_months(core, 2, GameRng.from_seed(3))
	var text: String = JSON.stringify(core.to_save_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	var loaded: GameCore = GameCore.from_save_dict(core.content, parsed)
	assert_not_null(army)
	assert_eq(loaded.state.checksum(), core.state.checksum())
	Population.month_passed(core.content, core.state)
	Population.month_passed(loaded.content, loaded.state)
	assert_eq(loaded.state.checksum(), core.state.checksum(), "the parts of a person too")
	# A save from before regions had people: they are settled when it loads.
	for region: RegionMap.Region in core.state.worlds[0].regions.list:
		region.free.clear()
	core.state.worlds[0].regions.peopled = false
	var old: GameCore = GameCore.from_save_dict(core.content, core.to_save_dict())
	assert_true(old.state.worlds[0].regions.peopled)
	assert_gt(Population.region_at(old.state, old.state.get_site(old.state.players[0].home_site).pos).free_people(), 200)


func test_the_ai_builds_and_leaves_people_free() -> void:
	var setup: GameSetup = GameSetup.create(3, TestFixtures.content().world_order[0])
	setup.add_seat("A", "dawn_covenant", true).add_seat("B", "dusk_conclave", true)
	setup.map_size = 64
	setup.regions = true
	var core: GameCore = GameCore.new_game(TestFixtures.content(), setup)
	var built: int = 0
	for _month: int in 18:
		for event: GameEvent in ConquestBot.run_ai_turns(core):
			built += 1 if event.type == GameEvent.BUILDING_STARTED else 0
	assert_gt(built, 0, "someone built something in a year and a half")

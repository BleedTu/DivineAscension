extends GutTest
## Builders ([Builders]): their crew, what they cannot do, the work that needs them, and the AI's. Numbers:
## data/units.json "builder".

var core: GameCore


## A strip of 8 x 3 plains, one region that obeys player 0, with 400 free people and player 0's citadel at its left end.
func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppppp", "pppppppp", "pppppppp"]))
	var map: RegionMap = RegionMap.new()
	map.width = 8
	map.tiles.resize(24)
	var region: RegionMap.Region = RegionMap.Region.new()
	region.centre = Vector2i(0, 1)
	region.middle = Vector2i(3, 1)
	region.land = 24
	region.obeys = 0
	map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	core.state.armies.clear()
	Population.start(core.content, core.state)
	region.free = {"human": 400}
	region.elites = {"human": 5}
	region.start = 400
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(24)
		levels.fill(100 if id == 0 else 0)
		map.set_strength(id, levels)
	for resource_id: String in core.content.resource_order:
		core.state.players[0].resources[resource_id] = 1000
	core.state.players[0].home_site = TestFixtures.add_site(core, "citadel", Vector2i(0, 1), 0).id
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)


func _region() -> RegionMap.Region:
	return core.state.worlds[0].regions.list[0]


func _builder(cell: Vector2i, player: int = 0) -> ArmyState:
	return TestFixtures.add_army(core, player, cell, {"builder": 1})


func _reason(command: Command) -> String:
	return command.validate(core.content, core.state).reason


func _month() -> void:
	Population.month_passed(core.content, core.state)


func test_a_builder_takes_a_crew_and_dismissed_they_settle() -> void:
	var home: int = core.state.players[0].home_site
	_region().free["human"] = 49
	assert_string_contains(_reason(RecruitCommand.create(0, home, "builder")), "only 49 free people")
	_region().free["human"] = 400
	assert_true(core.submit(RecruitCommand.create(0, home, "builder")).ok)
	assert_eq(_region().free["human"], 350)
	assert_eq([core.state.players[0].resources["gold"], core.state.players[0].resources["wood"]], [920, 970])
	var army: ArmyState = core.state.armies_of(0)[0]
	assert_true(Builders.leads(core.content, army))
	assert_true(core.submit(DismissUnitsCommand.create(0, army.id, [army.leader_id] as Array[int])).ok)
	assert_eq(_region().free["human"], 400)
	assert_null(core.state.get_army(army.id))


func test_other_commanders_cannot_be_dismissed_or_build() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 1), {"captain": 1})
	assert_false(DismissUnitsCommand.create(0, army.id, [army.leader_id] as Array[int]).validate(core.content, core.state).ok)
	assert_eq(_reason(BuildCommand.create(0, army.id, "farm")), "Only a builder can build.")


func test_builders_lead_no_troops_and_are_no_leaders() -> void:
	var army: ArmyState = _builder(Vector2i(3, 1))
	var other: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 1), {"captain": 1, "militia": 3})
	assert_eq(_reason(TransferUnitsCommand.create(0, other.id, army.id, [other.units[1].id] as Array[int])), "A builder cannot lead troops.")
	assert_eq(Classes.leaders_of(core.content, core.state, 0), [other.commander()] as Array[UnitState])


func test_builders_attack_nobody_and_take_nothing() -> void:
	var army: ArmyState = _builder(Vector2i(3, 1))
	var mine: SiteState = TestFixtures.add_site(core, "farm", Vector2i(4, 1), 1)
	TestFixtures.add_army(core, 1, Vector2i(3, 2), {"captain": 1})
	assert_eq(_reason(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(3, 2)))), "Builders attack nobody.")
	assert_true(core.reach_of(army.id).attack_from.is_empty())
	assert_true(core.submit(MoveCommand.create(0, army.id, mine.pos)).ok)
	assert_eq([army.pos.cell, mine.owner], [Vector2i(4, 1), 1])


func test_the_work_stops_while_the_builder_is_away() -> void:
	var army: ArmyState = _builder(Vector2i(3, 1))
	assert_true(core.submit(BuildCommand.create(0, army.id, "farm")).ok)
	assert_eq(army.ap, 0, "busy for this month")
	var farm: SiteState = core.state.site_at(army.pos)
	_month()
	assert_eq(farm.building, 2)
	army.pos = WorldPos.at(0, Vector2i(5, 1))
	assert_true(Builders.missing_at(core.content, core.state, farm))
	_month()
	assert_eq(farm.building, 2)
	TestFixtures.add_army(core, 0, Vector2i(3, 1), {"captain": 1})
	_month()
	assert_eq(farm.building, 2, "a captain does not help")
	army.pos = farm.pos.duplicate_pos()
	_month()
	_month()
	assert_eq(farm.building, 0)
	_region().elites["human"] = 5
	assert_true(core.submit(GrowCommand.create(0, farm.id)).ok)
	army.pos = WorldPos.at(0, Vector2i(5, 1))
	_month()
	assert_eq(farm.growing, 4, "enlarging too")
	farm.growing = 0
	assert_eq(_reason(GrowCommand.create(0, farm.id)), "A builder must stand there.")


func test_settlements_grow_without_one() -> void:
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(3, 1), 0)
	assert_true(core.submit(GrowCommand.create(0, village.id)).ok)
	var months: int = village.growing
	_month()
	assert_eq(village.growing, months - 1)


func test_whoever_has_only_builders_left_is_beaten() -> void:
	_builder(Vector2i(3, 1), 1)
	var lost: Array[GameEvent] = [GameEvent.make(GameEvent.ARMY_DESTROYED, {"owner": 1})]
	VictoryRules.check(core.content, core.state, lost)
	assert_true(core.state.players[1].eliminated)


func test_players_start_with_a_builder_but_npc_factions_do_not() -> void:
	var setup: GameSetup = GameSetup.create(5, core.content.world_order[0])
	setup.regions = true
	setup.map_size = 64
	for faction_id: String in ["dawn_covenant", "dusk_conclave", "senator"]:
		setup.add_seat(faction_id, faction_id, false)
	var game: GameCore = GameCore.new_game(core.content, setup)
	for player: PlayerState in game.state.players:
		var builders: int = game.state.armies_of(player.id).filter(func(army: ArmyState) -> bool: return Builders.leads(game.content, army)).size()
		assert_eq(builders, 0 if player.npc else 1, player.name)
	setup.regions = false
	var plain: GameCore = GameCore.new_game(core.content, setup)
	assert_eq(plain.state.armies_of(0).size(), 1, "without regions there is nothing to build")
	assert_false(RecruitCommand.create(0, plain.state.players[0].home_site, "builder").validate(plain.content, plain.state).ok)


func test_the_ai_sends_its_builder_and_keeps_them_at_work() -> void:
	var army: ArmyState = _builder(Vector2i(0, 1))
	for _count: int in 3:
		LandPlanner.direct_builders(core, 0, LandPlanner.spots(core, 0))
		army.rest(core.content)
	var site: SiteState = core.state.site_at(army.pos)
	assert_not_null(site)
	assert_eq(site.building, 3)
	var at: Vector2i = army.pos.cell
	for _count: int in 2:
		LandPlanner.direct_builders(core, 0, LandPlanner.spots(core, 0))
		army.rest(core.content)
	assert_eq(army.pos.cell, at, "it stays")
	TestFixtures.add_army(core, 1, at + Vector2i(1, 0), {"captain": 1, "militia": 20})
	LandPlanner.direct_builders(core, 0, LandPlanner.spots(core, 0))
	assert_ne(army.pos.cell, at, "away from enemies")


func test_the_ai_recruits_the_builder_it_lacks() -> void:
	var home: SiteState = core.state.get_site(core.state.players[0].home_site)
	LandPlanner.raise_builder(core, 0, home, LandPlanner.spots(core, 0))
	assert_eq(core.state.armies_of(0).size(), 1)
	home.recruited_count = 0
	LandPlanner.raise_builder(core, 0, home, LandPlanner.spots(core, 0))
	assert_eq(core.state.armies_of(0).size(), 1, "one is enough for one region")

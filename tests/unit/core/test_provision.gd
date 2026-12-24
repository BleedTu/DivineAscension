extends GutTest
## What people, soldiers and buildings take from the stores, and what comes of too little ([Provision]).


func before_each() -> void:
	TestFixtures.even_ground(true)


func after_each() -> void:
	TestFixtures.even_ground(false)


## A strip of plains, one region with 200 people who obey player 0, who has a farm there with its workers.
func _land() -> GameCore:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppp", "pppppp", "pppppp"]))
	var map: RegionMap = RegionMap.new()
	map.width = 6
	map.tiles.resize(18)
	var region: RegionMap.Region = RegionMap.Region.new()
	region.centre = Vector2i(2, 1)
	region.middle = region.centre
	region.land = 18
	map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	Population.start(core.content, core.state)
	Classes.start(core.content, core.state)
	region.free["human"] = 200
	region.start = 200
	_obey(core, 0)
	for player: PlayerState in core.state.players:
		player.resources.clear()
		player.resources["gold"] = 1000
	core.state.armies.clear()
	return core


func _obey(core: GameCore, player: int) -> void:
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(18)
		levels.fill(80 if id == player else 0)
		core.state.worlds[0].regions.set_strength(id, levels)


func _region(core: GameCore) -> RegionMap.Region:
	return core.state.worlds[0].regions.list[0]


func _army(core: GameCore, size: int, unit: String = "militia", player: int = 0) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = core.state.new_id()
	army.owner = player
	army.pos = WorldPos.at(0, Vector2i(0, 0))
	for _count: int in size:
		army.units.append(UnitState.create(core.state.new_id(), core.content.get_unit(unit)))
	core.state.armies[army.id] = army
	return army


func _month(core: GameCore) -> Array[GameEvent]:
	return Provision.apply(core.content, core.state, Provision.plans(core.content, core.state))


func _food(core: GameCore) -> int:
	return core.state.players[0].resources["food"]


func _share(core: GameCore, key: String, percent: int, rank: int = Provision.EQUAL) -> void:
	core.state.players[0].shares[key] = Vector2i(percent, rank)


func test_the_land_feeds_those_it_started_with() -> void:
	var core: GameCore = _land()
	core.state.players[0].resources["food"] = 100
	_month(core)
	assert_eq(_food(core), 100, "nobody more than at the start")
	_region(core).free["human"] = 300
	_month(core)
	assert_eq(_food(core), 95, "100 more eat 5")
	assert_eq(_region(core).fed, 100)
	_army(core, 12)
	_month(core)
	assert_eq(_food(core), 88, "5 and 1.2, rounded up")
	_army(core, 30, "nightmare")
	_month(core)
	assert_eq(_food(core), 81, "spirits need no food")


func test_hunger_comes_and_goes_step_by_step() -> void:
	var core: GameCore = _land()
	_region(core).free["human"] = 300
	var army: ArmyState = _army(core, 10)
	var events: Array[GameEvent] = _month(core)
	assert_eq(events.map(func(event: GameEvent) -> String: return event.type), [GameEvent.FOOD_SHORT])
	assert_eq(events[0].data, {"player": 0, "armies": 1, "regions": 1})
	assert_eq(_region(core).fed, 65)
	assert_eq(army.units[0].fed, 65)
	_month(core)
	_month(core)
	assert_eq(_region(core).fed, 0)
	core.state.players[0].resources["food"] = 1000
	for expected: int in [35, 70, 100]:
		_month(core)
		assert_eq(_region(core).fed, expected)


func test_what_hunger_does() -> void:
	assert_eq([Provision.growth_percent(130), Provision.growth_percent(100), Provision.growth_percent(75), Provision.growth_percent(50), Provision.growth_percent(10)],
		[130, 100, 50, 0, 0])
	assert_eq([Provision.work_percent(100), Provision.work_percent(50), Provision.work_percent(20), Provision.work_percent(0)], [100, 100, 70, 50])
	assert_eq([Provision.damage_percent(105), Provision.damage_percent(100), Provision.damage_percent(40), Provision.damage_percent(0)], [105, 100, 85, 75])
	var core: GameCore = _land()
	_region(core).free["human"] = 500
	assert_eq(Population.births(core.content, _region(core))["human"], 10)
	_region(core).fed = 130
	assert_eq(Population.births(core.content, _region(core))["human"], 13)
	_region(core).fed = 40
	assert_eq(Population.births(core.content, _region(core))["human"], 0, "nobody is born, nobody dies")
	var army: ArmyState = _army(core, 2)
	army.units[0].hp = 1
	army.units[1].hp = 1
	army.units[1].fed = 99
	Economy.heal_units(core.content, core.state)
	assert_gt(army.units[0].hp, 1)
	assert_eq(army.units[1].hp, 1, "the hungry do not heal")


func test_hungry_soldiers_deal_less_damage() -> void:
	var dealt: Dictionary[int, float] = {}
	for fed: int in [0, 100]:
		var damage: int = 0
		var hits: int = 0
		for seed_of: int in 12:
			var core: GameCore = _land()
			var mine: ArmyState = _army(core, 20)
			var other: ArmyState = _army(core, 20, "militia", 1)
			for unit: UnitState in mine.units:
				unit.fed = fed
			var setting: Battle.Setting = Battle.Setting.new()
			var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(seed_of), [mine], [other], setting)
			var own: Array = mine.units.map(func(unit: UnitState) -> int: return unit.id)
			for action: Dictionary in report.actions:
				if action["kind"] == "strike" and own.has(action["actor"]) and DictRead.get_bool(action, "hit"):
					hits += 1
					damage += DictRead.get_int(action, "damage")
		assert_gt(hits, 50)
		dealt[fed] = damage / float(maxi(hits, 1))
	assert_lt(dealt[0], dealt[100])


func test_who_comes_first_when_there_is_too_little() -> void:
	var core: GameCore = _land()
	_region(core).free["human"] = 400
	_army(core, 100)
	core.state.players[0].resources["food"] = 10
	var plan: Provision.Plan = Provision.plans(core.content, core.state)[0]
	assert_eq(plan.food.map(func(claim: Provision.Claim) -> int: return claim.got()), [50, 50], "all the same: 10 of 20")
	_share(core, Provision.ARMIES, 100, Provision.FIRST)
	plan = Provision.plans(core.content, core.state)[0]
	assert_eq(plan.food.map(func(claim: Provision.Claim) -> int: return claim.got()), [100, 0])
	assert_eq(plan.taken["food"], 10)
	_share(core, Provision.region_key(0, 0), Provision.AS_ALL, Provision.FIRST)
	plan = Provision.plans(core.content, core.state)[0]
	assert_eq(plan.food.map(func(claim: Provision.Claim) -> int: return claim.got()), [50, 50], "one region set apart")


func test_more_or_less_than_they_need() -> void:
	var core: GameCore = _land()
	_region(core).free["human"] = 300
	var army: ArmyState = _army(core, 100)
	core.state.players[0].resources["food"] = 1000
	_share(core, Provision.REGIONS, 130)
	_share(core, Provision.army_key(army.id), 105)
	_month(core)
	assert_eq(_food(core), 1000 - 5 - 3 - 15, "1 more for every 100 people; half as much again for soldiers")
	assert_eq(_region(core).fed, 130)
	assert_eq(army.units[0].fed, 105)
	_share(core, Provision.REGIONS, 40)
	_share(core, Provision.army_key(army.id), 50)
	_month(core)
	assert_eq(_food(core), 977 - 7)
	assert_eq(_region(core).fed, 95)
	core.state.players[0].resources["food"] = 5
	_share(core, Provision.REGIONS, 130)
	_share(core, Provision.army_key(army.id), 0)
	assert_eq(Provision.plans(core.content, core.state)[0].food[1].got(), 100, "without the extra it is just enough")


func test_nobody_feeds_those_who_obey_nobody() -> void:
	var core: GameCore = _land()
	_region(core).free["human"] = 400
	_obey(core, -1)
	core.state.players[0].resources["food"] = 1000
	assert_eq(Provision.own_food(core.content, core.state, 0, 0), 0)
	_month(core)
	assert_eq(_food(core), 1000)
	assert_eq(_region(core).fed, 65)
	_region(core).elites["human"] = 1
	_region(core).free["human"] -= 1
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(3, 1), 0)
	assert_true(Population.hire(core.content, core.state, farm))
	assert_eq(Provision.own_food(core.content, core.state, 0, 0), 80, "the farm feeds 160 of the 200")
	core.state.regions = false
	assert_eq(Provision.plans(core.content, core.state).size(), 0, "without regions nobody eats")


func test_a_building_without_its_upkeep_makes_half() -> void:
	var core: GameCore = _land()
	_region(core).elites["human"] = 2
	_region(core).free["human"] -= 2
	for column: int in 2:
		assert_true(Population.hire(core.content, core.state, TestFixtures.add_site(core, "farm", Vector2i(3 + column, 1), 0)))
	var farm: SiteState = core.state.site_at(WorldPos.at(0, Vector2i(3, 1)))
	core.state.players[0].resources["wood"] = 3
	_month(core)
	assert_eq(core.state.players[0].resources["wood"], 1, "1 for each")
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 8)
	var events: Array[GameEvent] = _month(core)
	assert_eq(events[0].data, {"player": 0, "good": "wood", "sites": 2})
	assert_eq(farm.kept, 50, "both get half of it")
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 6)
	_month(core)
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 4)
	_region(core).fed = 0
	assert_eq(WorldRules.site_income(core.content, core.state, farm)["food"], 2, "and hungry workers half of that")
	Population.release(core.state, farm)
	core.state.players[0].resources["wood"] = 3
	_month(core)
	assert_eq(core.state.players[0].resources["wood"], 2, "a closed one takes nothing")


func test_the_command_and_the_save() -> void:
	var core: GameCore = _land()
	var army: ArmyState = _army(core, 5)
	assert_true(core.submit(SetShareCommand.create(0, Provision.ARMIES, 105, Provision.FIRST)).ok)
	assert_eq(Provision.setting(core.state.players[0], Provision.army_key(army.id)), Vector2i(105, Provision.FIRST), "as set for all")
	var own: SetShareCommand = SetShareCommand.create(0, Provision.army_key(army.id), 60, Provision.AS_ALL)
	assert_true(core.submit(CommandCodec.from_dict(own.to_dict())).ok)
	assert_eq(Provision.setting(core.state.players[0], Provision.army_key(army.id)), Vector2i(60, Provision.FIRST))
	for wrong: SetShareCommand in [SetShareCommand.create(0, Provision.ARMIES, 130, 1), SetShareCommand.create(0, Provision.ARMIES, -1, 1),
			SetShareCommand.create(0, "army:999999", 50, 1), SetShareCommand.create(1, Provision.army_key(army.id), 50, 1),
			SetShareCommand.create(0, "region:0:7", 50, 1), SetShareCommand.create(0, "upkeep:town", 50, 1), SetShareCommand.create(0, "gifts", 50, 1)]:
		assert_false(wrong.validate(core.content, core.state).ok, wrong.key)
	army.units[0].fed = 30
	_region(core).fed = 65
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	var loaded: GameCore = GameCore.from_save_dict(core.content, parsed)
	assert_eq(loaded.state.checksum(), core.state.checksum())
	assert_eq(loaded.state.players[0].shares, core.state.players[0].shares)
	assert_eq(loaded.state.get_army(army.id).units[0].fed, 30)
	assert_eq([loaded.state.worlds[0].regions.list[0].fed, loaded.state.worlds[0].regions.list[0].start], [65, 200])
	assert_true(core.submit(SetShareCommand.create(0, Provision.army_key(army.id), Provision.AS_ALL, Provision.AS_ALL)).ok)
	assert_false(core.state.players[0].shares.has(Provision.army_key(army.id)))
	core.state.players[0].shares["army:999999"] = Vector2i(50, 1)
	_month(core)
	assert_false(core.state.players[0].shares.has("army:999999"), "armies that are gone are forgotten")

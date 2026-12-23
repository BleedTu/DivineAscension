extends GutTest
## The loyalty of commoners and elites ([method Classes.loyalty_reasons]) and people who move by themselves
## ([Migration]). Numbers: data/classes.json.


## A strip of 12 x 3 plains in three regions of 4 columns side by side, 200 free people in each, who all obey player 0.
func _strip() -> GameCore:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppppppppp", "pppppppppppp", "pppppppppppp"]))
	var map: RegionMap = RegionMap.new()
	map.width = 12
	for tile: int in 36:
		map.tiles.append(floori(tile % 12 / 4.0))
	for index: int in 3:
		var region: RegionMap.Region = RegionMap.Region.new()
		region.centre = Vector2i(1 + index * 4, 1)
		region.middle = region.centre
		region.land = 12
		map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	core.state.armies.clear()
	Population.start(core.content, core.state)
	for region: RegionMap.Region in map.list:
		region.free = {"human": 200}
		region.elites = {}
		region.start = 200
	_obey(core, [0, 0, 0])
	Classes.start(core.content, core.state)
	# Nobody mourns a ruler.
	for player: PlayerState in core.state.players:
		player.ruler = PlayerState.UNKNOWN_RULER
	return core


## Whom each region obeys.
func _obey(core: GameCore, masters: Array[int]) -> void:
	for player: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(36)
		for tile: int in 36:
			levels[tile] = 100 if masters[floori(tile % 12 / 4.0)] == player else 0
		core.state.worlds[0].regions.set_strength(player, levels)


func _region(core: GameCore, index: int) -> RegionMap.Region:
	return core.state.worlds[0].regions.list[index]


func _mood(core: GameCore, index: int, class_id: String = "commoners") -> ClassMood:
	return Classes.mood_of(core.content, core.state, core.state.players[0], class_id, Vector2i(0, index))


## Commoners of region [param index] as loyal as [param loyalty] says.
func _loyal(core: GameCore, index: int, loyalty: int, class_id: String = "commoners") -> void:
	_region(core, index).moods[class_id] = Classes.fresh(core.content, "", class_id)
	_region(core, index).moods[class_id].loyalty = loyalty


func _everyone(core: GameCore) -> int:
	var all: int = 0
	for index: int in 3:
		all += _region(core, index).residents() + Population.workers_in(core.content, core.state, 0, index)
	return all


func _month(core: GameCore) -> Array[GameEvent]:
	return Classes.month_passed(core.content, core.state, [])


func test_regions_know_their_neighbours() -> void:
	var map: RegionMap = _strip().state.worlds[0].regions
	assert_eq([Array(map.neighbours_of(0)), Array(map.neighbours_of(1)), Array(map.neighbours_of(2))], [[1], [0, 2], [1]])


func test_loyalty_grows_with_a_good_life_and_sinks_with_a_bad_one() -> void:
	var core: GameCore = _strip()
	assert_eq(_mood(core, 0).loyalty, 50)
	TestFixtures.add_site(core, "town", Vector2i(1, 1), 0)
	_loyal(core, 0, 50)
	_region(core, 0).moods["commoners"].wealth = 0
	_month(core)
	assert_eq(_mood(core, 0).loyalty, 52, "happy, fed and housed, and growing richer")
	_region(core, 0).fed = 0
	_region(core, 0).moods["commoners"].happiness = 30
	_month(core)
	assert_eq(_mood(core, 0).loyalty, 49, "unhappy and starving")
	_region(core, 0).fed = 100
	_region(core, 0).moods["commoners"].loyalty = 100
	_region(core, 0).moods["commoners"].happiness = 60
	_month(core)
	assert_eq(_mood(core, 0).loyalty, 100, "not more than all")


func test_the_loyal_rebel_more_slowly() -> void:
	var rebellion: Dictionary[int, int] = {}
	for loyalty: int in [0, 50, 100]:
		var core: GameCore = _strip()
		_loyal(core, 0, loyalty)
		_region(core, 0).moods["commoners"].happiness = 5
		_month(core)
		rebellion[loyalty] = _mood(core, 0).rebellion
	assert_eq(rebellion, {0: 1680, 50: 840, 100: 0} as Dictionary[int, int])


func test_a_new_master_starts_low_and_an_old_one_higher() -> void:
	var core: GameCore = _strip()
	_month(core)
	_obey(core, [1, 0, 0])
	_month(core)
	assert_eq(_mood(core, 0).loyalty, 20)
	_obey(core, [0, 0, 0])
	_month(core)
	assert_eq(_mood(core, 0).loyalty, 40, "they remember player 0")


func test_the_loyal_flee_a_lost_region() -> void:
	var core: GameCore = _strip()
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(1, 1), 0)
	Population.hire(core.content, core.state, farm)
	assert_eq(farm.worker_count(), 30)
	_region(core, 0).elites["human"] = 4
	_region(core, 0).free["slave"] = 50
	_month(core)
	_loyal(core, 0, 100)
	_loyal(core, 0, 100, "elites")
	var before: int = _everyone(core)
	_obey(core, [1, 0, 0])
	var fled: Array[GameEvent] = _month(core).filter(func(event: GameEvent) -> bool: return event.type == GameEvent.PEOPLE_FLED)
	assert_eq(fled.size(), 1)
	assert_eq([fled[0].data["player"], fled[0].data["to"], fled[0].data["people"], fled[0].data["elites"]], [0, 1, 151, 3], "three quarters of 170 free, 30 workers and 4 elites")
	assert_eq(farm.worker_count(), 7, "of its 30 workers")
	assert_eq(_region(core, 0).free["slave"], 50, "slaves cannot leave")
	assert_eq(_region(core, 0).elite_people(), 1)
	assert_eq(_region(core, 1).elite_people(), 3, "to the nearest")
	assert_eq(_everyone(core), before, "nobody lost or counted twice")


func test_the_disloyal_stay() -> void:
	var core: GameCore = _strip()
	_month(core)
	_loyal(core, 0, 60)
	_obey(core, [1, 0, 0])
	assert_eq(_month(core).filter(func(event: GameEvent) -> bool: return event.type == GameEvent.PEOPLE_FLED).size(), 0)
	assert_eq(_region(core, 0).free_people(), 200)
	var core_two: GameCore = _strip()
	_month(core_two)
	_loyal(core_two, 0, 100)
	_obey(core_two, [1, 1, 1])
	_month(core_two)
	assert_eq(_region(core_two, 0).free_people(), 200, "nowhere to go")
	assert_eq([Migration.flight_percent(core.content, 60), Migration.flight_percent(core.content, 80), Migration.flight_percent(core.content, 100)], [0, 50, 75])


func test_idle_elites_go_where_buildings_need_them() -> void:
	var core: GameCore = _strip()
	_region(core, 0).elites["human"] = 3
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(9, 1), 0)
	Population.hire(core.content, core.state, farm)
	assert_eq(Supervisors.percent(core.content, core.state, farm), 30)
	_obey(core, [0, 1, 0])
	Migration.month_passed(core.content, core.state)
	assert_eq(_region(core, 2).elite_people(), 0, "no way through someone else's land")
	_obey(core, [0, 0, 0])
	Migration.month_passed(core.content, core.state)
	assert_eq([_region(core, 0).elite_people(), _region(core, 2).elite_people()], [2, 1], "through their own")
	assert_eq(Supervisors.percent(core.content, core.state, farm), 100)
	Migration.month_passed(core.content, core.state)
	assert_eq(_region(core, 0).elite_people(), 2, "one is enough")


func test_free_people_move_to_a_better_life_and_stop() -> void:
	var core: GameCore = _strip()
	TestFixtures.add_site(core, "town", Vector2i(9, 1), 0)
	_region(core, 1).fed = 40
	var before: int = _everyone(core)
	Migration.month_passed(core.content, core.state)
	assert_eq(_region(core, 1).free_people(), 196, "2 percent")
	assert_eq([_region(core, 1).moved, _region(core, 2).moved], [-4, 4])
	assert_eq(_region(core, 0).free_people(), 200, "the town is not beside it")
	_region(core, 1).fed = 100
	for _count: int in 200:
		Migration.month_passed(core.content, core.state)
	var settled: Array[int] = [_region(core, 0).free_people(), _region(core, 1).free_people(), _region(core, 2).free_people()]
	for _count: int in 5:
		Migration.month_passed(core.content, core.state)
	assert_eq([_region(core, 0).free_people(), _region(core, 1).free_people(), _region(core, 2).free_people()], settled, "nobody wanders back and forth")
	assert_eq(_everyone(core), before)


func test_buildings_take_workers_once_there_are_enough() -> void:
	var core: GameCore = _strip()
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(1, 1), 0)
	_region(core, 0).free["human"] = 40
	Migration.month_passed(core.content, core.state)
	assert_eq(farm.worker_count(), 0, "not the last of them")
	_region(core, 0).free["human"] = 100
	WorkCommand.create(0, farm.id, false).apply(core.content, core.state)
	Migration.month_passed(core.content, core.state)
	assert_eq(farm.worker_count(), 0, "closed")
	WorkCommand.create(0, farm.id, true).apply(core.content, core.state)
	assert_eq(farm.worker_count(), 30)
	farm.workers.clear()
	Migration.month_passed(core.content, core.state)
	assert_eq(farm.worker_count(), 30)


func test_it_is_saved() -> void:
	var core: GameCore = _strip()
	_loyal(core, 0, 73)
	_region(core, 0).moods["commoners"].richer = true
	_region(core, 0).ruled = PackedInt32Array([1])
	_region(core, 0).moved = -4
	var data: Dictionary = JSON.parse_string(JSON.stringify(core.state.worlds[0].regions.to_dict()))
	var read: RegionMap.Region = RegionMap.from_dict(data, 36).list[0]
	assert_eq([read.moods["commoners"].loyalty, read.moods["commoners"].richer, Array(read.ruled), read.moved], [73, true, [1], -4])

extends GutTest
## Where people live ([Housing]) and how settlements grow ([GrowCommand]). Numbers: data/classes.json "housing",
## data/sites.json.

const HERE: Vector2i = Vector2i.ZERO


## A strip of plains, one region that obeys player 0, with [param people] and a hamlet of theirs: 90 places.
func _land(people: int) -> GameCore:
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
	core.state.armies.clear()
	Population.start(core.content, core.state)
	region.free["human"] = people
	region.start = people
	TestFixtures.add_site(core, "hamlet", Vector2i(2, 1), 0)
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(18)
		levels.fill(100 if id == 0 else 0)
		map.set_strength(id, levels)
	for player: PlayerState in core.state.players:
		for resource_id: String in ["gold", "wood", "stone", "iron", "food"]:
			player.resources[resource_id] = 5000
	return core


func _region(core: GameCore) -> RegionMap.Region:
	return core.state.worlds[0].regions.list[0]


func _hamlet(core: GameCore) -> SiteState:
	return core.state.site_at(WorldPos.at(0, Vector2i(2, 1)))


func _room(core: GameCore) -> Housing.Room:
	return Housing.of(core.content, core.state, HERE)


func test_each_class_takes_its_places() -> void:
	var core: GameCore = _land(60)
	assert_eq(_room(core).places, 9000, "50 of the land, 40 of the hamlet")
	_region(core).elites["human"] = 5
	_region(core).free["slave"] = 40
	var room: Housing.Room = _room(core)
	assert_eq([room.elites, room.commoners, room.slaves], [1500, 6000, 1000])
	assert_eq(room.percent(), 95)
	assert_eq(room.slaves_outside(), 0)
	_region(core).free["human"] = 70
	assert_eq(_room(core).slaves_outside(), 50, "slaves are housed last")
	assert_eq(_room(core).percent_for(ClassesDef.COMMONERS), 95)
	_region(core).free["human"] = 200
	assert_eq(_room(core).slaves_outside(), 100)
	assert_lt(_room(core).percent_for(ClassesDef.ELITES), 100, "elites first")


func test_crowding_costs_happiness_and_slows_births() -> void:
	var core: GameCore = _land(90)
	assert_eq(Housing.crowding(core.content, _room(core), "commoners"), 0)
	assert_eq(Housing.births_percent(core.content, _room(core)), 100)
	_region(core).free["human"] = 108
	assert_eq(Housing.crowding(core.content, _room(core), "commoners"), 10, "5 for every 10 percent")
	assert_eq(Housing.births_percent(core.content, _room(core)), 80)
	_region(core).free["human"] = 900
	assert_eq(Housing.crowding(core.content, _room(core), "commoners"), 40)
	assert_eq(Housing.births_percent(core.content, _room(core)), 50, "never none")
	var causes: Dictionary[String, int] = {}
	for reason: Classes.Reason in Classes.reasons(core.content, core.state, core.state.players[0], "commoners", HERE, Classes.threats(core.state)):
		causes[reason.cause] = reason.points
	assert_eq(causes[Classes.CROWDED], -40)
	Population.month_passed(core.content, core.state)
	assert_eq(_region(core).free["human"], 909, "half of the usual 18")


func test_a_hamlet_grows_into_a_village_and_a_town() -> void:
	var core: GameCore = _land(80)
	var site: SiteState = _hamlet(core)
	assert_false(GrowCommand.create(0, site.id).validate(core.content, core.state).ok, "too few people")
	_region(core).free["human"] = 90
	assert_false(GrowCommand.create(1, site.id).validate(core.content, core.state).ok, "not theirs")
	assert_true(core.submit(CommandCodec.from_dict(GrowCommand.create(0, site.id).to_dict())).ok)
	assert_eq(core.state.players[0].resources["gold"], 4850)
	assert_false(GrowCommand.create(0, site.id).validate(core.content, core.state).ok, "it grows already")
	assert_eq(_room(core).places, 9000, "not yet")
	assert_eq(_room(core).percent_later(), 45)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(site.to_dict()))
	var again: SiteState = SiteState.from_dict(parsed)
	assert_eq(again.growing, 5, "saved")
	for _month: int in 4:
		assert_eq(Population.month_passed(core.content, core.state).size(), 0)
	var events: Array[GameEvent] = Population.month_passed(core.content, core.state)
	assert_eq(events.map(func(event: GameEvent) -> String: return event.type), [GameEvent.SITE_GREW])
	assert_eq([site.def_id, site.growing], ["village", 0])
	assert_eq(_room(core).places, 20000)
	_region(core).free["human"] = 200
	assert_true(core.submit(GrowCommand.create(0, site.id)).ok)
	for _month: int in 8:
		Population.month_passed(core.content, core.state)
	assert_eq(site.def_id, "town")
	assert_true(Classes.can_rise(core.content, core.state, HERE), "elites can rise now")
	assert_eq(GrowCommand.create(0, site.id).validate(core.content, core.state).reason, "It cannot grow.")


func test_people_found_a_hamlet_when_their_region_is_full() -> void:
	var core: GameCore = _land(60)
	var hamlet: SiteDef = core.content.get_site("hamlet")
	var at: WorldPos = WorldPos.at(0, Vector2i(4, 1))
	assert_string_contains(BuildCommand.refusal_at(core.content, core.state, 0, at, hamlet), "room left")
	_region(core).free["human"] = 72
	assert_eq(BuildCommand.refusal_at(core.content, core.state, 0, at, hamlet), "")
	assert_eq(hamlet.build.terrain, PackedStringArray(["plains"]), "nowhere else")
	var second: SiteState = TestFixtures.add_site(core, "hamlet", Vector2i(5, 1), 0)
	second.building = 3
	assert_ne(BuildCommand.refusal_at(core.content, core.state, 0, at, hamlet), "", "one that is being built counts")
	assert_eq(_room(core).places, 9000, "though nobody lives there yet")


func test_the_ai_makes_room() -> void:
	var core: GameCore = _land(60)
	assert_eq(LandPlanner.make_room(core, 0).size(), 0)
	_region(core).free["human"] = 100
	assert_eq(LandPlanner.make_room(core, 0).size(), 1)
	assert_eq(_hamlet(core).growing, 5)
	assert_eq(LandPlanner.make_room(core, 0).size(), 0, "room enough is coming")
	assert_false(LandPlanner.spots(core, 0).any(func(spot: LandPlanner.Spot) -> bool: return spot.building.id == "hamlet"))

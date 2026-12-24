extends GutTest
## How the ground around a building decides what it makes ([Yields]). Numbers: data/rules.json "ground".

var core: GameCore


## Plains with a wood on the right, one region that obeys player 0.
func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["ppppfff", "ppppfff", "ppppfff", "ppppfff", "ppppfff"]))
	var map: RegionMap = RegionMap.new()
	map.width = 7
	map.tiles.resize(35)
	var region: RegionMap.Region = RegionMap.Region.new()
	region.centre = Vector2i(0, 4)
	region.middle = region.centre
	region.land = 35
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
		levels.resize(35)
		levels.fill(100 if id == 0 else 0)
		map.set_strength(id, levels)


func _percent(def_id: String, cell: Vector2i) -> int:
	return Yields.percent(core.content, core.state, WorldPos.at(0, cell), core.content.get_site(def_id))


func test_every_good_tile_around_it_adds_a_tenth() -> void:
	assert_eq(_percent("farm", Vector2i(1, 1)), 140, "plains all around")
	assert_eq(_percent("farm", Vector2i(3, 1)), 110, "five of plains, three of forest")
	assert_eq(_percent("farm", Vector2i(0, 0)), 90, "three in the corner of the map")
	assert_eq(_percent("lumber_camp", Vector2i(5, 1)), 140)
	assert_eq(_percent("lumber_camp", Vector2i(4, 1)), 110)
	assert_eq(_percent("quarry", Vector2i(1, 1)), 60, "no hills")


func test_buildings_side_by_side_take_ground_from_each_other() -> void:
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(1, 1), 0)
	assert_eq(Yields.losers(core.content, core.state, WorldPos.at(0, Vector2i(2, 1))), [farm] as Array[SiteState])
	assert_eq(Yields.losers(core.content, core.state, WorldPos.at(0, Vector2i(3, 1))).size(), 0, "too far")
	TestFixtures.add_site(core, "farm", Vector2i(2, 1), 0)
	assert_eq(_percent("farm", Vector2i(1, 1)), 130)
	assert_eq(_percent("farm", Vector2i(2, 1)), 130)


func test_larger_ones_and_found_ones_follow_the_same_rule() -> void:
	for def_id: String in ["farm", "farm_2", "farm_3"]:
		assert_eq(_percent(def_id, Vector2i(1, 1)), 140, def_id)
	for def_id: String in ["hamlet", "guard_tower", "salt_works", "citadel"]:
		assert_eq(_percent(def_id, Vector2i(3, 1)), 100, "%s: the ground does not matter" % def_id)


func test_it_changes_what_a_site_makes() -> void:
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(1, 1), 0)
	var base: Dictionary[String, int] = core.content.get_site("farm").income
	assert_eq(WorldRules.full_income(core.content, core.state, farm)["food"], roundi(base["food"] * 1.4))
	core.state.regions = false
	assert_eq(WorldRules.full_income(core.content, core.state, farm)["food"], base["food"], "only where people live in regions")


func test_a_player_counts_only_what_they_know() -> void:
	core.state.fog = true
	core.state.players[0].is_ai = false
	assert_eq(Yields.percent(core.content, core.state, WorldPos.at(0, Vector2i(1, 1)), core.content.get_site("farm"), 0), 60, "nothing explored")
	TestFixtures.add_army(core, 0, Vector2i(1, 1), {"militia": 1})
	Sight.explore_all(core.content, core.state)
	assert_eq(Yields.percent(core.content, core.state, WorldPos.at(0, Vector2i(1, 1)), core.content.get_site("farm"), 0), 140)


func test_the_ai_builds_where_the_ground_gives_most() -> void:
	for resource_id: String in core.content.resource_order:
		core.state.players[0].resources[resource_id] = 1000
	core.state.players[0].resources["wood"] = 0
	var best: LandPlanner.Spot = null
	for spot: LandPlanner.Spot in LandPlanner.spots(core, 0):
		if spot.building.id == "lumber_camp" and (best == null or spot.value > best.value):
			best = spot
	assert_not_null(best)
	assert_eq(best.pos.cell.x, 5, "in the middle of the wood")


func test_the_reach_of_a_tower_is_where_it_strengthens_control() -> void:
	var tower: SiteState = TestFixtures.add_site(core, "guard_tower", Vector2i(3, 2), 0)
	var force: Vector2i = RegionControl.force_at(core.content, core.state, tower)
	assert_eq(force, core.content.regions.force_of("guard_tower"))
	assert_true(RegionControl.reaches(force, Vector2i(force.y, 0)))
	assert_false(RegionControl.reaches(force, Vector2i(force.y + 1, 0)))
	var far: int = Sight.far_of(core.content, "guard_tower")
	assert_gt(far, core.content.sight_site)
	assert_true(Sight.reaches(far, Vector2i(far, 0)) and not Sight.reaches(far, Vector2i(far + 1, 0)) and not Sight.reaches(far, Vector2i(far, far)))
	core.state.players[0].home_site = tower.id
	assert_eq(RegionControl.force_at(core.content, core.state, tower), Vector2i(core.content.regions.seat, core.content.regions.seat_reach))

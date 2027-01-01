extends GutTest
## What lies beneath the sea shows above it, and docks fish above shoals and pearl beds ([Fishing]).

var core: GameCore
var state: GameState
var content: ContentDB


func before_each() -> void:
	# Land, twelve tiles of sea, land; the same beneath, where the sea is.
	core = TestFixtures.arena(PackedStringArray(["pp~~~~~~~~~~~~pp", "pp~~~~~~~~~~~~pp", "pp~~~~~~~~~~~~pp"]))
	state = core.state
	content = core.content
	var floor_of: WorldMap = WorldMap.create("underwater", 16, 3, "sand_shelf")
	floor_of.above = 0
	state.worlds.append(floor_of)


func _beneath(id: String, cell: Vector2i, holder: int = GameState.NOBODY) -> SiteState:
	return TestFixtures.add_site(core, id, cell, holder, 1)


func _makes(site: SiteState) -> Dictionary[String, int]:
	return WorldRules.site_income(content, state, site)


func test_a_dock_fishes_every_ground_in_its_reach() -> void:
	var dock: SiteState = TestFixtures.add_site(core, "dock", Vector2i(1, 1), 0)
	assert_eq(_makes(dock), {} as Dictionary[String, int], "no ground near it")
	_beneath("fish_shoals", Vector2i(6, 1))
	_beneath("pearl_beds", Vector2i(3, 2))
	_beneath("fish_shoals", Vector2i(7, 0))
	assert_eq(_makes(dock), {"food": 10, "gold": 6} as Dictionary[String, int], "the third is too far")
	dock.def_id = "harbour"
	SiteState.changes += 1
	assert_eq(_makes(dock)["food"], 20, "a harbour's boats go farther")
	dock.building = 2
	assert_eq(_makes(dock), {} as Dictionary[String, int], "not before it is finished")


func test_docks_share_a_ground_and_who_holds_the_floor_lowers_it() -> void:
	var shoal: SiteState = _beneath("fish_shoals", Vector2i(4, 1))
	var one: SiteState = TestFixtures.add_site(core, "dock", Vector2i(1, 0), 0)
	var other: SiteState = TestFixtures.add_site(core, "dock", Vector2i(1, 2), 1)
	assert_eq(_makes(one)["food"], 5)
	assert_eq(_makes(other)["food"], 5)
	shoal.owner = 1
	SiteState.changes += 1
	assert_eq(_makes(one)["food"], 2, "half of its half")
	assert_eq(_makes(other)["food"], 5, "its own floor")
	other.building = 1
	assert_eq(_makes(one)["food"], 5, "never nothing")
	assert_eq(WorldRules.site_income(content, state, shoal)["food"], 8, "the floor pays as ever")


func test_the_catch_goes_to_the_owner() -> void:
	_beneath("pearl_beds", Vector2i(3, 1))
	TestFixtures.add_site(core, "dock", Vector2i(1, 1), 0)
	var income: Dictionary[String, int] = Economy.income_of(content, state, 0)
	assert_eq(income["gold"] if income.has("gold") else 0, 6)


func test_a_plan_counts_only_what_the_player_knows() -> void:
	var dock: SiteDef = content.get_site("dock")
	_beneath("fish_shoals", Vector2i(4, 1))
	TestFixtures.add_site(core, "dock", Vector2i(1, 0), 1)
	var at: WorldPos = WorldPos.at(0, Vector2i(1, 2))
	assert_eq(Fishing.catch_of(content, state, at, dock)["food"], 5, "two would share it")
	for viewer: int in [0, 1]:
		assert_eq(Fishing.grounds_on(content, state, 0, viewer).size(), 1 if Sight.explored(state, viewer, WorldPos.at(0, Vector2i(4, 1))) else 0)


func test_signs_show_what_lies_beneath_the_open_sea() -> void:
	_beneath("fish_shoals", Vector2i(4, 1))
	_beneath("pearl_beds", Vector2i(5, 1))
	_beneath("sunken_city", Vector2i(9, 1))
	# Beneath the land nothing shows.
	_beneath("sunken_city", Vector2i(0, 0))
	state.worlds[1].set_terrain(Vector2i(7, 1), "vent_field")
	var signs: Dictionary[Vector2i, String] = Fishing.signs_on(content, state, 0, 0)
	assert_eq(signs, {Vector2i(7, 1): "bubbles", Vector2i(4, 1): "birds", Vector2i(5, 1): "glimmer", Vector2i(9, 1): "glow"} as Dictionary[Vector2i, String])
	for y: int in 3:
		for x: int in 16:
			var cell: Vector2i = Vector2i(x, y)
			assert_eq(Fishing.sign_at(content, state, 0, WorldPos.at(0, cell)), signs[cell] if signs.has(cell) else "", "%s" % cell)
	assert_eq(Fishing.signs_on(content, state, 0, 1).size(), 0, "nothing shows beneath")


func test_ice_covers_signs_and_grounds() -> void:
	_beneath("fish_shoals", Vector2i(4, 1))
	assert_eq(Fishing.grounds_on(content, state, 0).size(), 1)
	state.worlds[0].set_terrain(Vector2i(4, 1), "fjord_ice")
	assert_eq(Fishing.grounds_on(content, state, 0).size(), 0)
	assert_eq(Fishing.signs_on(content, state, 0, 0).size(), 0)


func test_every_sign_can_be_drawn_and_the_land_around_a_dock_does_not_matter() -> void:
	for shown: String in Fishing.SIGNS:
		assert_true(SeaSigns.KINDS.has(shown), shown)
	for id: String in content.fishing_docks:
		assert_false(Yields.matters(content.get_site(id)), id)

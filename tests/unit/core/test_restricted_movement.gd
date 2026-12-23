extends GutTest
## Movement points: those an army can walk with, and those only its commander has ([method ArmyState.restricted]).

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppp", "pppppp"]))
	for resource_id: String in core.state.players[0].resources:
		core.state.players[0].resources[resource_id] = 1000


## [the points to walk with, the restricted ones, the commander's in a whole month]
func _points(army: ArmyState) -> Array[int]:
	return [army.ap, army.restricted(), army.own_ap(core.content)]


func test_a_slower_unit_restricts_the_commander() -> void:
	assert_eq(_points(TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_archer": 2})), [3, 0, 3] as Array[int])
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 1), {"dawn_herald": 1, "brute": 1})
	assert_eq(_points(army), [2, 1, 3] as Array[int])
	assert_true(core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(2, 1)))).ok)
	assert_eq(_points(army), [0, 1, 3] as Array[int], "walking leaves the restricted point")
	assert_false(core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(3, 1)))).ok, "it is not for walking")
	assert_true(core.submit(CastRitualCommand.create(0, army.id, "hymn_of_mending")).ok, "but for rituals")
	assert_eq(_points(army), [0, 0, 3] as Array[int])
	assert_false(core.submit(CastRitualCommand.create(0, army.id, "hymn_of_mending")).ok)


func test_a_ritual_spends_the_restricted_points_first() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 1), {"dawn_herald": 1, "brute": 1})
	assert_true(core.submit(CastRitualCommand.create(0, army.id, "hymn_of_mending")).ok)
	assert_eq(_points(army), [2, 0, 3] as Array[int])
	assert_true(core.submit(CastRitualCommand.create(0, army.id, "hymn_of_mending")).ok)
	assert_eq(_points(army), [1, 0, 3] as Array[int])


func test_a_slowed_commander_raises_levies() -> void:
	TestFixtures.add_site(core, "village", Vector2i(1, 1), 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "brute": 1})
	assert_true(core.submit(CastRitualCommand.create(0, army.id, "raise_levies")).ok, "the restricted point counts")
	assert_eq(_points(army), [0, 0, 3] as Array[int])


func test_a_wound_or_a_trait_restricts_too() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	Traits.grant_unit(core.content, army, army.units[0], "lost_leg", Traits.FOREVER)
	army.rest(core.content)
	assert_eq(_points(army), [2, 1, 3] as Array[int])
	var fast: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 0), {"dawn_herald": 1})
	Traits.grant_army(core.content, fast, "swift", 1)
	fast.rest(core.content)
	assert_eq(_points(fast), [4, 0, 4] as Array[int])


func test_taking_in_troops_that_walked_restricts_the_commander() -> void:
	var walked: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_archer": 2})
	walked.walk(3)
	var rested: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	assert_true(core.submit(TransferUnitsCommand.create(0, walked.id, rested.id, [walked.units[1].id] as Array[int])).ok)
	assert_eq(_points(rested), [0, 3, 3] as Array[int])


func test_an_attack_spends_everything_and_saves_keep_the_points() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "brute": 1})
	army.walk(1)
	var loaded: ArmyState = ArmyState.from_dict(army.to_dict())
	assert_eq(_points(loaded), [1, 1, 3] as Array[int])
	var old: Dictionary = army.to_dict()
	old.erase("acts")
	assert_eq(ArmyState.from_dict(old).restricted(), 0, "saves from before")
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), {"wolf": 1})
	assert_true(core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(1, 0)))).ok)
	assert_eq(_points(army), [0, 0, 3] as Array[int])

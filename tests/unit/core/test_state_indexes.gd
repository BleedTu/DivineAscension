extends GutTest
## GameState's indexes (armies by owner, by world and with attack orders; sites by world) follow every change:
## they are rebuilt whenever a position, owner or attack order is set.


func test_armies_by_owner_follow_a_change_of_owner() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp", "ppp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	var other: ArmyState = TestFixtures.add_army(core, 1, Vector2i(2, 1), {"captain": 1})
	assert_eq(core.state.armies_of(0), [army])
	army.owner = 1
	assert_eq(core.state.armies_of(0), [] as Array[ArmyState], "lent away")
	assert_eq(core.state.armies_of(1), [army, other], "in id order")


func test_armies_by_world_and_attack_orders_follow_their_changes() -> void:
	var core: GameCore = TestFixtures.arena_worlds([PackedStringArray(["ppp"]), PackedStringArray(["ppp"])])
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	assert_eq(core.state.armies_on(0), [army])
	assert_true(core.state.armies_on(1).is_empty())
	army.pos = WorldPos.at(1, Vector2i(2, 0))
	assert_true(core.state.armies_on(0).is_empty())
	assert_eq(core.state.armies_on(1), [army])
	assert_true(core.state.attacking_armies().is_empty())
	army.attack_target = WorldPos.at(1, Vector2i(1, 0))
	assert_eq(core.state.attacking_armies(), [army])
	army.attack_target = null
	assert_true(core.state.attacking_armies().is_empty())


func test_sites_by_world_and_the_wilds_left() -> void:
	var core: GameCore = TestFixtures.arena_worlds([PackedStringArray(["ppp"]), PackedStringArray(["ppp"])])
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(0, 0))
	var other: SiteState = TestFixtures.add_site(core, "village", Vector2i(1, 0), GameState.NOBODY, 1)
	assert_eq(core.state.sites_on(0), [village])
	assert_eq(core.state.sites_on(1), [other])
	assert_eq(ConquestRules.wild_left(core.content, core.state, 1), 0)
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 2}, 1)
	assert_eq(ConquestRules.wild_left(core.content, core.state, 1), 1, "a wild army on world 1")
	assert_eq(ConquestRules.wild_left(core.content, core.state, 0), 0)

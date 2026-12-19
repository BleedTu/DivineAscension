extends GutTest
## The Empire, an NPC faction ([NpcFactions]): a seat of its own that takes no turns and does not play to win,
## its fortress, castles and camps manned at the start, posts refilled from a real treasury, and the entry rules
## for friends and allies ([MovementRules.closed_for]).

const ROWS: PackedStringArray = ["ppppp", "ppppp", "ppppp"]


func _empire(core: GameCore) -> PlayerState:
	return NpcFactions.seat_of(core.state, "empire")


func test_the_empire_joins_a_game_on_the_mortal_realm_with_its_posts_manned() -> void:
	var core: GameCore = TestFixtures.new_core(5)
	var empire: PlayerState = _empire(core)
	assert_not_null(empire)
	assert_true(empire.npc)
	assert_eq(empire.id, 2, "after the players")
	assert_eq(core.state.contestants(), 2)
	assert_false(core.content.faction_order.has("empire"), "nobody can choose to play it")
	var held: Array[SiteState] = core.state.sites_of(empire.id)
	assert_eq(held.size(), 6, "a fortress, two castles and three camps (placeholder counts)")
	for site: SiteState in held:
		var post: Dictionary[String, int] = core.content.get_site(site.def_id).post
		var army: ArmyState = core.state.armies_at(site.pos)[0]
		assert_eq(army.owner, empire.id)
		assert_false(army.leaderless(), "led by its captain")
		var wanted: int = 0
		for unit_id: String in post:
			wanted += post[unit_id]
		assert_eq(army.units.size(), wanted, "the post is manned at the start")


func test_the_empire_takes_no_turns() -> void:
	var core: GameCore = TestFixtures.new_core(5)
	assert_true(core.submit(EndTurnCommand.create(0)).ok)
	assert_true(core.submit(EndTurnCommand.create(1)).ok)
	assert_eq(core.state.turn, 1, "the month ended after the two players")
	assert_eq(core.state.current().id, 0)


func test_posts_are_refilled_from_the_treasury_and_only_as_far_as_it_can_pay() -> void:
	var core: GameCore = TestFixtures.new_core(5)
	var empire: PlayerState = _empire(core)
	var site: SiteState = core.state.sites_of(empire.id)[0]
	var army: ArmyState = core.state.armies_at(site.pos)[0]
	var full: int = army.units.size()
	for _i: int in 3:
		army.units.pop_back()
	empire.resources["gold"] = 1000
	empire.resources["iron"] = 100
	NpcFactions.month_passed(core.content, core.state)
	assert_eq(army.units.size(), full, "the post is whole again")
	assert_lt(empire.resources["gold"], 1000, "and the Empire paid for it")
	for _i: int in 3:
		army.units.pop_back()
	empire.resources["gold"] = 0
	NpcFactions.month_passed(core.content, core.state)
	assert_eq(army.units.size(), full - 3, "no gold, no soldiers: it never cheats")


func test_a_lost_post_is_raised_again_commander_first() -> void:
	var core: GameCore = TestFixtures.new_core(5)
	var empire: PlayerState = _empire(core)
	var site: SiteState = core.state.sites_of(empire.id)[0]
	core.state.remove_army(core.state.armies_at(site.pos)[0].id)
	empire.resources["gold"] = 150
	empire.resources["iron"] = 0
	NpcFactions.month_passed(core.content, core.state)
	var army: ArmyState = core.state.armies_at(site.pos)[0]
	assert_false(army.leaderless(), "a new captain first")
	assert_eq(army.units[0].def_id, "captain")


func test_friends_may_enter_only_with_a_small_escort_and_never_a_forbidden_place() -> void:
	var core: GameCore = TestFixtures.arena(ROWS)
	var castle: SiteState = TestFixtures.add_site(core, "imperial_castle", Vector2i(2, 1), 1)
	var fortress: SiteState = TestFixtures.add_site(core, "imperial_fortress", Vector2i(2, 0), 1)
	Relations.set_level(core.content, core.state, 0, 1, Relations.ALLIED)
	var big: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_spearman": 12} as Dictionary[String, int])
	var escort: int = core.content.get_site("imperial_castle").escort
	var closed: Dictionary[Vector3i, bool] = MovementRules.closed_for(core.content, core.state, big)
	assert_true(closed.has(Pathfinder.node(castle.pos)), "too many for the castle")
	assert_true(closed.has(Pathfinder.node(fortress.pos)), "the fortress is forbidden")
	var refused: CommandResult = core.submit(MoveCommand.create(0, big.id, castle.pos))
	assert_false(refused.ok)
	var small: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 2), {"dawn_herald": 1, "dawn_spearman": escort - 1} as Dictionary[String, int])
	assert_true(core.submit(MoveCommand.create(0, small.id, castle.pos)).ok, "a small escort may enter")
	assert_eq(castle.owner, 1, "and takes nothing")
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)
	assert_true(MovementRules.closed_for(core.content, core.state, big).is_empty(), "an enemy fights its way in instead")


func test_an_npc_faction_cannot_be_chosen() -> void:
	var setup: GameSetup = GameSetup.create(1, "mortal_realm").add_seat("A", "empire", false)
	assert_false(setup.validate(TestFixtures.content()).is_empty())

extends GutTest
## The fog of war ([Sight]).


func _core(rows: PackedStringArray) -> GameCore:
	var core: GameCore = TestFixtures.arena(rows)
	core.state.fog = true
	return core


func _row(length: int) -> PackedStringArray:
	return PackedStringArray(["p".repeat(length)])


func _at(x: int, y: int) -> WorldPos:
	return WorldPos.at(0, Vector2i(x, y))


func test_armies_see_a_round_patch_and_remember_it() -> void:
	var core: GameCore = _core(PackedStringArray(["pppppppppppp", "pppppppppppp", "pppppppppppp", "pppppppppppp", "pppppppppppp"]))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	Sight.explore(core.content, core.state, 0)
	assert_true(Sight.sees(core.content, core.state, 0, _at(3, 0)))
	assert_false(Sight.sees(core.content, core.state, 0, _at(3, 3)), "a round patch, not a square")
	assert_false(Sight.sees(core.content, core.state, 0, _at(4, 0)))
	army.pos = _at(11, 0)
	Sight.explore(core.content, core.state, 0)
	assert_false(Sight.sees(core.content, core.state, 0, _at(0, 0)), "left behind")
	assert_true(Sight.explored(core.state, 0, _at(0, 0)), "but remembered")
	assert_false(Sight.explored(core.state, 0, _at(5, 0)), "never seen")
	core.state.fog = false
	assert_true(Sight.sees(core.content, core.state, 0, _at(5, 0)), "no fog, nothing hidden")
	core.state.fog = true
	core.state.players[0].is_ai = true
	assert_true(Sight.sees(core.content, core.state, 0, _at(5, 0)), "the AI plays without fog")


func test_an_army_explores_what_it_passes() -> void:
	var core: GameCore = _core(_row(14))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	army.ap = 13
	assert_true(core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(13, 0)))).ok)
	for x: int in 14:
		assert_true(Sight.explored(core.state, 0, WorldPos.at(0, Vector2i(x, 0))), "tile %d" % x)


func test_unseen_enemies_do_not_show_and_stop_who_walks_into_them() -> void:
	var core: GameCore = _core(_row(14))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	army.ap = 13
	var wild: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(9, 0), {"wolf": 2})
	assert_true(Stealth.hidden_from(core.content, core.state, 0, wild))
	assert_false(core.reach_of(army.id).can_attack(Vector3i(9, 0, 0)), "nothing tells of it")
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(12, 0))))
	assert_true(result.ok)
	assert_eq(army.pos.cell, Vector2i(8, 0), "stops in front of it")
	assert_false(Stealth.hidden_from(core.content, core.state, 0, wild), "now it is seen")


func test_sites_keep_the_owner_last_seen() -> void:
	var core: GameCore = _core(_row(14))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	var near: SiteState = TestFixtures.add_site(core, "mine", Vector2i(2, 0), GameState.NOBODY)
	var far: SiteState = TestFixtures.add_site(core, "mine", Vector2i(6, 0), 1)
	Sight.explore(core.content, core.state, 0)
	army.pos = WorldPos.at(0, Vector2i(13, 0))
	near.owner = 1
	assert_eq(Sight.known_owner(core.content, core.state, 0, near), GameState.NOBODY, "as last seen")
	assert_eq(Sight.known_owner(core.content, core.state, 0, far), Sight.UNKNOWN)
	army.pos = WorldPos.at(0, Vector2i(4, 0))
	assert_eq(Sight.known_owner(core.content, core.state, 0, near), 1, "in sight again")


func test_what_is_explored_is_saved() -> void:
	var setup: GameSetup = TestFixtures.two_humans(3)
	setup.fog = true
	var core: GameCore = GameCore.new_game(TestFixtures.content(), setup)
	var home: WorldPos = core.state.armies_of(0)[0].pos
	assert_true(Sight.explored(core.state, 0, home), "the start is explored")
	var loaded: GameCore = GameCore.from_save_dict(core.content, core.to_save_dict())
	assert_eq(loaded.state.checksum(), core.state.checksum())
	assert_eq(loaded.state.players[0].explored, core.state.players[0].explored)
	assert_true(loaded.state.fog)
	assert_true(loaded.setup.fog)


func test_the_cheat_turns_the_fog_off_and_on() -> void:
	var core: GameCore = _core(_row(14))
	TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	assert_true(core.submit(DebugCommand.create(0, "fog")).ok)
	assert_false(core.state.fog)
	assert_true(core.submit(DebugCommand.create(0, "fog")).ok)
	assert_true(core.state.fog)


func test_an_army_on_a_gate_sees_through_it_and_can_attack_its_guard() -> void:
	var core: GameCore = TestFixtures.arena_worlds([_row(6), _row(12)])
	core.state.fog = true
	var far: WorldPos = WorldPos.at(1, Vector2i(6, 0))
	TestFixtures.add_gate(core, WorldPos.at(0, Vector2i(3, 0)), far)
	TestFixtures.add_army(core, GameState.NEUTRAL, far.cell, {"wolf": 2}, 1)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 0), {"captain": 1})
	army.ap = 20
	assert_false(Sight.sees(core.content, core.state, 0, far))
	assert_true(core.submit(MoveCommand.create(0, army.id, far)).ok)
	assert_eq(army.pos.cell, Vector2i(3, 0), "the guard stops it on the gate")
	assert_eq(army.pos.world, 0)
	assert_true(Sight.sees(core.content, core.state, 0, far), "from there it sees the guard")
	assert_true(core.submit(MoveCommand.create(0, army.id, far)).ok)
	assert_not_null(army.attack_target, "and attacks through the gate")

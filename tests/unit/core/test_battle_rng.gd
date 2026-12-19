extends GutTest
## Each battle has its own random stream ([method ConquestRules.battle_rng]): seeded from the game, the month,
## the place and the attacker, never from how far the game's own stream has moved. So a battle comes out the
## same however many battles or other rolls came before it, which lets battles run in parallel later.


func _numbers(rng: GameRng) -> Array[int]:
	var drawn: Array[int] = []
	for _i: int in 8:
		drawn.append(rng.range_int(0, 1000000))
	return drawn


func test_a_battle_stream_does_not_depend_on_rolls_before_it() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var here: WorldPos = WorldPos.at(0, Vector2i(1, 0))
	var first: Array[int] = _numbers(ConquestRules.battle_rng(core.state, here, 42))
	for _i: int in 100:
		core.state.rng.range_int(0, 10)
	assert_eq(_numbers(ConquestRules.battle_rng(core.state, here, 42)), first, "the game's rolls change nothing")


func test_battles_elsewhere_later_or_by_others_get_their_own_streams() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var here: WorldPos = WorldPos.at(0, Vector2i(1, 0))
	var first: Array[int] = _numbers(ConquestRules.battle_rng(core.state, here, 42))
	assert_ne(_numbers(ConquestRules.battle_rng(core.state, WorldPos.at(0, Vector2i(2, 0)), 42)), first, "another place")
	assert_ne(_numbers(ConquestRules.battle_rng(core.state, here, 43)), first, "another attacker")
	core.state.turn += 1
	assert_ne(_numbers(ConquestRules.battle_rng(core.state, here, 42)), first, "another month")


func test_the_same_battle_fought_twice_comes_out_the_same() -> void:
	var reports: Array[Dictionary] = []
	for _run: int in 2:
		var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
		var attackers: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 10} as Dictionary[String, int])
		TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), {"militia": 12} as Dictionary[String, int])
		if _run == 1:
			for _i: int in 50:
				core.state.rng.range_int(0, 10)
		var target: WorldPos = WorldPos.at(0, Vector2i(1, 0))
		var report: Battle.Report = Battle.fight(core.content, ConquestRules.battle_rng(core.state, target, attackers.id),
			[attackers] as Array[ArmyState], ConquestRules.hostile_armies_at(core.content, core.state, target, 0), Battle.Setting.at(core.content, core.state, target))
		reports.append(report.to_dict())
	assert_eq(reports[1], reports[0], "the same battle, however far the game's own stream had moved")

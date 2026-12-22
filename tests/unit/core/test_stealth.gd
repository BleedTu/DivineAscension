extends GutTest
## Armies hidden in the Old Weald ([Stealth]): who sees them, walking into them, and ambushes.


## Plains with weald from column 3 on.
func _core() -> GameCore:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["pppppppp", "pppppppp", "pppppppp"]))
	for y: int in 3:
		for x: int in range(3, 8):
			core.state.worlds[0].set_terrain(Vector2i(x, y), "weald")
	return core


func test_an_army_in_the_weald_is_seen_only_from_the_next_tile() -> void:
	var core: GameCore = _core()
	var hider: ArmyState = TestFixtures.add_army(core, 1, Vector2i(4, 1), {"dusk_seer": 1})
	var seeker: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 1), {"dawn_herald": 1})
	assert_true(Stealth.hidden_from(core.content, core.state, 0, hider))
	assert_false(Stealth.hidden_from(core.content, core.state, 1, hider), "its owner sees it")
	assert_false(Stealth.hidden_from(core.content, core.state, 1, seeker), "plains hide nobody")
	seeker.pos = WorldPos.at(0, Vector2i(3, 1))
	assert_false(Stealth.hidden_from(core.content, core.state, 0, hider), "seen from beside it")


func test_an_army_walking_into_a_hidden_enemy_stops_in_front_of_it() -> void:
	var core: GameCore = _core()
	TestFixtures.add_army(core, 1, Vector2i(5, 1), {"dusk_seer": 1})
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 1), {"dawn_herald": 1})
	army.ap = 20
	var goal: Vector3i = Vector3i(5, 1, 0)
	assert_true(core.reach_of(army.id).can_reach(goal), "nothing gives the enemy away")
	var result: CommandResult = core.submit(MoveCommand.create(0, army.id, WorldPos.at(0, Vector2i(5, 1))))
	assert_true(result.ok)
	var last: GameEvent = result.events[result.events.size() - 1]
	assert_eq(last.type, GameEvent.ARMY_HALTED)
	assert_eq(maxi(absi(army.pos.cell.x - 5), absi(army.pos.cell.y - 1)), 1, "stopped beside it")
	assert_null(army.attack_target)
	assert_eq(army.ap, 14, "it paid only for the two weald tiles it walked, and the way there")
	assert_true(core.reach_of(army.id).can_attack(goal), "now it sees the enemy")


func test_who_ambushes_whom() -> void:
	var core: GameCore = _core()
	var outside: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 1), {"dawn_herald": 1})
	var inside: ArmyState = TestFixtures.add_army(core, 1, Vector2i(3, 1), {"dusk_seer": 1})
	var deeper: ArmyState = TestFixtures.add_army(core, 0, Vector2i(4, 1), {"dawn_herald": 1})
	assert_eq(Stealth.ambusher(core.content, core.state, [outside], inside.pos), Battle.DEFENDER)
	assert_eq(Stealth.ambusher(core.content, core.state, [inside], outside.pos), Battle.ATTACKER)
	assert_eq(Stealth.ambusher(core.content, core.state, [deeper], inside.pos), -1, "both in the weald")
	assert_eq(Stealth.ambusher(core.content, core.state, [outside, deeper], inside.pos), Battle.DEFENDER, "one of them is seen coming")
	var site: SiteState = SiteState.create(core.state.new_id(), core.content.get_site("village"), outside.pos.duplicate_pos())
	core.state.sites[site.id] = site
	assert_eq(Stealth.ambusher(core.content, core.state, [inside], outside.pos), -1, "a site keeps watch")


func test_the_surprised_side_does_nothing_at_first_and_loses_more_battles() -> void:
	var core: GameCore = _core()
	var wins: Array[int] = [0, 0]
	for fight: int in 30:
		for ambush: int in 2:
			var attackers: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 1), {"dawn_herald": 1, "dawn_swordsman": 8, "dawn_archer": 4})
			var defenders: ArmyState = TestFixtures.add_army(core, 1, Vector2i(1, 1), {"dawn_herald": 1, "dawn_swordsman": 8, "dawn_archer": 4})
			var setting: Battle.Setting = Battle.Setting.of("plains")
			setting.ambusher = Battle.ATTACKER if ambush == 1 else -1
			var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(fight), [attackers], [defenders], setting)
			wins[ambush] += 1 if report.winner == Battle.ATTACKER else 0
			var side_of: Dictionary[int, int] = {}
			for unit: Dictionary in report.units:
				side_of[DictRead.get_int(unit, "uid")] = DictRead.get_int(unit, "side")
			if ambush == 1:
				for action: Dictionary in report.actions:
					if DictRead.get_int(action, "round") <= core.content.ambush_rounds and DictRead.get_string(action, "kind") in ["move", "strike", "cast"]:
						assert_eq(side_of[DictRead.get_int(action, "actor", DictRead.get_int(action, "unit"))], Battle.ATTACKER)
			core.state.armies.clear()
	gut.p("wins: open %d, ambush %d of 30" % [wins[0], wins[1]])
	assert_gt(wins[1], wins[0] + 4)

extends GutTest
## Battles fought at the same time ([ParallelBattles]) come out exactly as when fought one after another, and
## those that touch each other wait their turn.

const ROWS: PackedStringArray = ["pppppppppp", "pppppppppp", "pppppppppp", "pppppppppp", "pppppppppp", "pppppppppp"]

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(ROWS)


## An army of player [param player_id] on [param from], ordered to attack [param target].
func _attacker(player_id: int, from: Vector2i, target: Vector2i, units: Dictionary[String, int]) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, player_id, from, units)
	army.attack_target = WorldPos.at(0, target)
	army.attack_order = core.state.new_id()
	return army


func _three_battles() -> void:
	for row: int in 3:
		_attacker(0, Vector2i(0, row * 2), Vector2i(1, row * 2), {"dawn_herald": 1, "dawn_spearman": 6 + row * 3, "dawn_archer": 4})
		TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, row * 2), {"militia": 8, "bandit": 4})


## The waves [method ConquestRules.resolve_attacks] makes of armies that each attack a tile alone.
func _waves() -> Array[Array]:
	var waves: Array[Array] = []
	for army: ArmyState in core.state.attacking_armies():
		waves.append([army.id])
	return waves


func test_battles_come_out_as_when_fought_in_turn() -> void:
	_three_battles()
	var beside: GameState = GameState.from_dict(core.state.to_dict())
	var together: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, core.state)
	var in_turn: Array[GameEvent] = []
	for army: ArmyState in beside.attacking_armies():
		var target: WorldPos = army.attack_target
		in_turn.append_array(ConquestRules.attack(core.content, beside, [army], target))
		in_turn.append_array(ConquestRules.tame(core.content, beside, target.world, army.owner))
	for army: ArmyState in beside.armies.values():
		army.attack_target = null
		army.attack_order = 0
	var battles: int = 0
	for index: int in in_turn.size():
		assert_eq(together[index].type, in_turn[index].type)
		assert_eq(hash(together[index].data), hash(in_turn[index].data), "event %d" % index)
		battles += 1 if in_turn[index].type == GameEvent.BATTLE else 0
	assert_eq(battles, 3)
	assert_eq(core.state.checksum(), beside.checksum(), "the same game after them")


func test_nothing_shows_before_a_battles_turn() -> void:
	_three_battles()
	var before: String = core.state.checksum()
	var ahead: Dictionary[int, ParallelBattles.Ahead] = ParallelBattles.fight(core.content, core.state, _waves())
	assert_eq(ahead.size(), 3)
	assert_eq(core.state.checksum(), before)
	var battle: ParallelBattles.Ahead = ahead[1]
	assert_false(ParallelBattles.take(battle, battle.attackers, ahead[2].defenders), "not the battle that was fought")
	assert_eq(core.state.checksum(), before)
	assert_true(ParallelBattles.take(battle, battle.attackers, battle.defenders))
	assert_ne(core.state.checksum(), before, "its harm is done now")


func test_battles_that_touch_wait_their_turn() -> void:
	_three_battles()
	# Someone else attacks the first tile too, and the second attacker's own tile is attacked.
	_attacker(1, Vector2i(2, 0), Vector2i(1, 0), {"dusk_seer": 1, "dusk_shade": 6})
	_attacker(1, Vector2i(0, 3), Vector2i(0, 2), {"dusk_seer": 1, "dusk_shade": 6})
	var ahead: Dictionary[int, ParallelBattles.Ahead] = ParallelBattles.fight(core.content, core.state, _waves())
	assert_eq(ahead.keys(), [0, 1, 2], "only the three that came first")


func test_a_single_battle_is_fought_in_its_turn() -> void:
	_attacker(0, Vector2i(0, 0), Vector2i(1, 0), {"dawn_herald": 1, "dawn_spearman": 6})
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), {"militia": 3})
	assert_true(ParallelBattles.fight(core.content, core.state, _waves()).is_empty())

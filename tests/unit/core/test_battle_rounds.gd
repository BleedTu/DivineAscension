extends GutTest
## Battles at the end of the month: attack orders, armies joining either side, later attackers fighting the
## winner, attacks on armies that walked away, and moving several armies together.

const ROWS: PackedStringArray = ["pppppp", "pppppp", "pppppp"]
const STRONG: Dictionary[String, int] = {"dawn_herald": 1, "dawn_spearman": 20}

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(ROWS)


func _move(army: ArmyState, cell: Vector2i) -> CommandResult:
	return core.submit(MoveCommand.create(army.owner, army.id, WorldPos.at(0, cell)))


## Ends the turns of everyone still to play this month; the events of all of them.
func _end_month() -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var turn: int = core.state.turn
	while core.state.turn == turn:
		events.append_array(core.submit(EndTurnCommand.create(core.state.current().id)).events)
	return events


func _battles(events: Array[GameEvent]) -> Array[GameEvent]:
	var found: Array[GameEvent] = []
	for event: GameEvent in events:
		if event.type == GameEvent.BATTLE:
			found.append(event)
	return found


func _types(events: Array[GameEvent]) -> PackedStringArray:
	var types: PackedStringArray = PackedStringArray()
	for event: GameEvent in events:
		types.append(event.type)
	return types


## Army ids on [param side] of a battle event.
func _armies_on(battle: GameEvent, side: int) -> Array[int]:
	var found: Array[int] = []
	for unit: Dictionary in DictRead.get_dict_array(battle.data, "units"):
		var army_id: int = DictRead.get_int(unit, "army")
		if DictRead.get_int(unit, "side") == side and not found.has(army_id):
			found.append(army_id)
	return found


func test_an_attack_waits_for_the_end_of_the_month() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), STRONG)
	var guard: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 2})
	var result: CommandResult = _move(army, Vector2i(2, 0))
	assert_true(result.ok, result.reason)
	assert_has(_types(result.events), GameEvent.ATTACK_ORDERED)
	assert_does_not_have(_types(result.events), GameEvent.BATTLE, "no battle yet")
	assert_not_null(core.state.get_army(guard.id))
	assert_eq(army.pos.cell, Vector2i(1, 0), "the attacker waits next to its target")
	assert_true(army.attack_target.equals(WorldPos.at(0, Vector2i(2, 0))))
	assert_false(_move(army, Vector2i(0, 0)).ok, "an army waiting to attack cannot move")
	var events: Array[GameEvent] = _end_month()
	assert_eq(_battles(events).size(), 1, "the battle is fought when the month ends")
	assert_null(core.state.get_army(guard.id))
	assert_eq(army.pos.cell, Vector2i(2, 0), "the winner moves in")
	assert_null(army.attack_target, "orders are done with")
	var battle: GameEvent = _battles(events)[0]
	assert_true(DictRead.get_array(battle.data, "leaders").has(army.leader_id), "the commander is marked")


func test_armies_attacking_the_same_tile_fight_together() -> void:
	var left: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_spearman": 6})
	var right: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 1), {"dawn_herald": 1, "dawn_spearman": 6})
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 1), {"militia": 3})
	assert_true(_move(left, Vector2i(2, 1)).ok)
	assert_true(_move(right, Vector2i(2, 1)).ok)
	var battles: Array[GameEvent] = _battles(_end_month())
	assert_eq(battles.size(), 1, "one battle, not two")
	var attackers: Array[int] = _armies_on(battles[0], Battle.ATTACKER)
	attackers.sort()
	assert_eq(attackers, [left.id, right.id])


func test_armies_moving_onto_the_attacked_tile_join_the_defenders() -> void:
	var attacker: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), STRONG)
	var held: ArmyState = TestFixtures.add_army(core, 1, Vector2i(3, 0), {"dusk_seer": 1, "dusk_shade": 2})
	var helper: ArmyState = TestFixtures.add_army(core, 1, Vector2i(4, 1), {"dusk_seer": 1, "dusk_shade": 2})
	assert_true(_move(attacker, Vector2i(3, 0)).ok)
	assert_true(core.submit(EndTurnCommand.create(0)).ok)
	assert_true(_move(helper, Vector2i(3, 0)).ok, "your own armies may share a tile")
	var battles: Array[GameEvent] = _battles(_end_month())
	assert_eq(battles.size(), 1)
	var defenders: Array[int] = _armies_on(battles[0], Battle.DEFENDER)
	defenders.sort()
	assert_eq(defenders, [held.id, helper.id])


func test_a_later_attacker_fights_whoever_won_the_first_battle() -> void:
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 1), {"militia": 1})
	var first: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), STRONG)
	var second: ArmyState = TestFixtures.add_army(core, 1, Vector2i(3, 1), {"dusk_seer": 1, "dusk_shade": 2})
	assert_true(_move(first, Vector2i(2, 1)).ok)
	assert_true(core.submit(EndTurnCommand.create(0)).ok)
	assert_true(_move(second, Vector2i(2, 1)).ok, "the second attacker sees only the guard")
	var battles: Array[GameEvent] = _battles(_end_month())
	assert_eq(battles.size(), 2)
	assert_eq(DictRead.get_array(battles[0].data, "owners"), [0, GameState.NEUTRAL], "the first order is fought first")
	assert_eq(DictRead.get_array(battles[1].data, "owners"), [1, 0], "then the next attacker fights the winner")


func test_an_attack_on_an_army_that_walked_away_moves_in() -> void:
	var attacker: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), STRONG)
	var target: ArmyState = TestFixtures.add_army(core, 1, Vector2i(2, 0), {"dusk_seer": 1})
	assert_true(_move(attacker, Vector2i(2, 0)).ok)
	assert_true(core.submit(EndTurnCommand.create(0)).ok)
	assert_true(_move(target, Vector2i(3, 0)).ok)
	var events: Array[GameEvent] = _end_month()
	assert_eq(_battles(events).size(), 0, "nobody left to fight")
	assert_eq(attacker.pos.cell, Vector2i(2, 0), "the attacker takes the tile anyway")


func test_several_armies_move_together_or_not_at_all() -> void:
	var a: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), STRONG)
	var b: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), STRONG)
	b.ap = 0
	var refused: CommandResult = core.submit(GroupMoveCommand.create(0, [a.id, b.id], WorldPos.at(0, Vector2i(2, 0))))
	assert_false(refused.ok, "one army cannot go, so neither does")
	assert_eq(a.pos.cell, Vector2i(0, 0))
	b.ap = a.ap
	var moved: CommandResult = core.submit(GroupMoveCommand.create(0, [a.id, b.id], WorldPos.at(0, Vector2i(2, 0))))
	assert_true(moved.ok, moved.reason)
	assert_eq(a.pos.cell, Vector2i(2, 0))
	assert_eq(b.pos.cell, Vector2i(2, 0))


func test_a_group_attack_is_one_battle() -> void:
	var a: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 5})
	var b: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 5})
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 2})
	assert_true(core.submit(GroupMoveCommand.create(0, [a.id, b.id], WorldPos.at(0, Vector2i(2, 0)))).ok)
	var battles: Array[GameEvent] = _battles(_end_month())
	assert_eq(battles.size(), 1)
	assert_eq(_armies_on(battles[0], Battle.ATTACKER).size(), 2)


func test_attack_orders_and_group_moves_survive_saving() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), STRONG)
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 1})
	assert_true(_move(army, Vector2i(2, 0)).ok)
	var copy: ArmyState = ArmyState.from_dict(army.to_dict())
	assert_true(copy.attack_target.equals(army.attack_target))
	assert_eq(copy.attack_order, army.attack_order)
	var command: GroupMoveCommand = GroupMoveCommand.create(0, [3, 5], WorldPos.at(0, Vector2i(1, 2)))
	var decoded: Command = CommandCodec.from_dict(command.to_dict())
	assert_true(decoded is GroupMoveCommand)
	assert_eq((decoded as GroupMoveCommand).army_ids, [3, 5])


func test_troops_change_armies_on_the_same_tile() -> void:
	var a: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 3})
	var b: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var troop: int = a.units[1].id
	assert_false(core.submit(TransferUnitsCommand.create(0, a.id, b.id, [a.leader_id])).ok, "the commander stays")
	a.ap = 1
	var result: CommandResult = core.submit(TransferUnitsCommand.create(0, a.id, b.id, [troop]))
	assert_true(result.ok, result.reason)
	assert_eq(a.units.size(), 3)
	assert_true(b.has_unit(troop))
	assert_eq(b.ap, 1, "the troops cannot walk further by changing commanders")
	var far: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 0), {"dawn_herald": 1})
	assert_false(core.submit(TransferUnitsCommand.create(0, b.id, far.id, [troop])).ok, "only on the same tile")


func test_armies_waiting_to_attack_cannot_swap_units() -> void:
	var a: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), STRONG)
	var b: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1})
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 1})
	assert_true(_move(a, Vector2i(2, 0)).ok)
	assert_eq(a.pos.cell, Vector2i(1, 0))
	assert_false(core.submit(TransferUnitsCommand.create(0, a.id, b.id, [a.units[1].id])).ok)


func test_a_muster_shows_the_armies_without_fighting() -> void:
	var a: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 3})
	var b: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var before: String = core.state.checksum()
	var report: Battle.Report = Battle.muster(core.content, GameRng.from_seed(1), [] as Array[ArmyState], [a, b],
		Battle.Setting.of("plains"))
	assert_eq(report.units.size(), 5)
	assert_true(report.actions.is_empty())
	assert_eq(core.state.checksum(), before, "looking changes nothing")
	for unit: Dictionary in report.units:
		assert_eq(DictRead.get_int(unit, "side"), Battle.DEFENDER, "armies at home stand on the right")
	TestFixtures.add_site(core, "citadel", Vector2i(3, 0), 1)
	var site: SiteState = core.state.site_at(WorldPos.at(0, Vector2i(3, 0)))
	var with_site: String = core.state.checksum()
	var next_id: int = core.state.next_id
	assert_not_null(ConquestRules.garrison_army(core.content, core.state, site, 0, true))
	assert_eq(core.state.next_id, next_id, "a garrison preview takes no ids")
	assert_eq(core.state.checksum(), with_site)


func test_survivors_without_a_commander_join_one_with_room_and_the_rest_take_the_tile() -> void:
	var a: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), STRONG)
	var b: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "dawn_spearman": 6})
	# Room for 4 of the 6.
	while Leadership.room(core.content, a) > 4:
		a.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("dawn_spearman")))
	var sword: ItemState = Items.give(core.content, core.state, b, "gilded_idol")
	var before: int = a.units.size()
	b.units = b.units.filter(func(unit: UnitState) -> bool: return unit.id != b.leader_id)
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 1})
	var target: WorldPos = WorldPos.at(0, Vector2i(2, 0))
	var events: Array[GameEvent] = ConquestRules.attack(core.content, core.state, [a, b] as Array[ArmyState], target)
	assert_eq(_battles(events).size(), 1)
	assert_true(_types(events).has(GameEvent.ARMY_REGROUPED))
	assert_true(_types(events).has(GameEvent.ARMY_LEADERLESS))
	assert_eq(Leadership.room(core.content, a), 0, "as many as the living commander can lead")
	assert_eq(a.units.size(), before + 4)
	assert_true(a.items.has(sword), "the baggage goes with them")
	var band: ArmyState = core.state.get_army(b.id)
	assert_eq(band.units.size(), 2, "the rest stay together")
	assert_true(band.leaderless())
	assert_true(band.pos.equals(target), "where the battle was")
	assert_true(core.state.get_army(a.id).pos.equals(target), "as the winners do")


func test_another_commander_in_the_army_takes_over() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "captain": 1, "dawn_spearman": 12})
	army.units = army.units.filter(func(unit: UnitState) -> bool: return unit.id != army.leader_id)
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 1})
	var target: WorldPos = WorldPos.at(0, Vector2i(2, 0))
	var events: Array[GameEvent] = ConquestRules.attack(core.content, core.state, [army] as Array[ArmyState], target)
	assert_false(_types(events).has(GameEvent.ARMY_LEADERLESS))
	assert_false(army.leaderless())
	assert_eq(army.commander().def_id, "captain")
	assert_true(army.pos.equals(target))


func test_survivors_of_a_beaten_attack_join_the_commander_who_lives() -> void:
	var far: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"captain": 1})
	var fallen: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"dawn_herald": 1, "dawn_spearman": 3})
	var other: ArmyState = TestFixtures.add_army(core, 1, Vector2i(1, 0), {"dusk_seer": 1})
	fallen.units = fallen.units.filter(func(unit: UnitState) -> bool: return unit.id != fallen.leader_id)
	ConquestRules._regroup(core.content, core.state, [fallen, other, far] as Array[ArmyState])
	assert_null(core.state.get_army(fallen.id), "nobody is left behind")
	assert_eq(far.units.size(), 4)
	assert_eq(other.units.size(), 1, "never someone else's commander")


func test_defenders_who_lost_their_commander_but_held_stay_leaderless() -> void:
	var home: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 0), STRONG)
	home.units = home.units.filter(func(unit: UnitState) -> bool: return unit.id != home.leader_id)
	var raider: ArmyState = TestFixtures.add_army(core, 1, Vector2i(1, 0), {"dusk_seer": 1})
	var events: Array[GameEvent] = ConquestRules.attack(core.content, core.state, [raider] as Array[ArmyState], WorldPos.at(0, Vector2i(2, 0)))
	assert_eq(_battles(events).size(), 1)
	assert_true(_types(events).has(GameEvent.ARMY_LEADERLESS))
	home.leader_id = 0
	raider = TestFixtures.add_army(core, 1, Vector2i(1, 0), {"dusk_seer": 1})
	events = ConquestRules.attack(core.content, core.state, [raider] as Array[ArmyState], WorldPos.at(0, Vector2i(2, 0)))
	assert_false(_types(events).has(GameEvent.ARMY_LEADERLESS), "guards who win lost no commander")
	assert_not_null(core.state.get_army(home.id), "they defend themselves and stay")
	assert_true(core.state.get_army(home.id).leaderless())

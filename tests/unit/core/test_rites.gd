extends GutTest
## Ghouls ([Rites]): the long ritual that makes them, and those who stand up again after other sacrifices.

var core: GameCore
var state: GameState
var content: ContentDB
var home: SiteState
var herald: ArmyState
var him: UnitState


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	home = state.get_site(state.players[0].home_site)
	herald = state.armies_of(0).filter(func(army: ArmyState) -> bool: return Cult.cube_of(content, state, army) != null)[0]
	him = herald.commander()
	home.captives = {"human": 200}


func _wake(count: int) -> CommandResult:
	var command: CastRitualCommand = CastRitualCommand.create(0, herald.id, "wake_the_dead")
	command.victims = count
	return core.submit(command)


func _month() -> Array[GameEvent]:
	for army: ArmyState in state.owned_armies():
		army.rest(content)
	return Rites.month_begins(content, state)


func _ghouls() -> int:
	var count: int = 0
	for army: ArmyState in state.armies_at(home.pos):
		count += army.count_of("undead_servant")
	return count


func test_it_costs_blood_and_three_months() -> void:
	var gold: Dictionary[String, int] = state.players[0].resources.duplicate()
	var blood: int = him.hp
	assert_true(_wake(100).ok)
	assert_eq(him.hp, blood - 10)
	assert_eq(herald.points_left(), 0, "he gives all his movement")
	assert_eq(herald.rite.left, 6)
	assert_false(_wake(10).ok, "one at a time")
	assert_true(_month().is_empty())
	assert_eq(Horde.count(home.captives), 200, "nobody dies before it is done")
	var events: Array[GameEvent] = _month()
	assert_eq(events.size(), 1)
	assert_eq(events[0].type, GameEvent.GHOULS_ROSE)
	var died: int = DictRead.get_int(events[0].data, "died")
	assert_between(died, 2, 8)
	assert_eq(_ghouls(), 100 - died)
	assert_eq(Horde.count(home.captives), 100)
	assert_null(herald.rite)
	assert_eq(state.players[0].resources, gold, "it costs nothing else")
	assert_true(Veil.hides(content, state, herald), "they do not join him: he stays veiled")


func test_he_has_only_so_much_blood() -> void:
	assert_false(_wake(0).ok, "how many?")
	var able: int = (him.hp - 1) * 10
	assert_eq(Rites.most(content, state, herald, content.get_ritual("wake_the_dead")), able)
	assert_false(_wake(able + 1).ok)
	home.captives = {"human": 7}
	assert_eq(Rites.most(content, state, herald, content.get_ritual("wake_the_dead")), 7)
	assert_true(_wake(7).ok)


func test_it_is_over_when_he_leaves_or_stops() -> void:
	assert_true(_wake(50).ok)
	herald.pos = WorldPos.at(home.pos.world, home.pos.cell + Vector2i(1, 0))
	var events: Array[GameEvent] = _month()
	assert_eq(events[0].type, GameEvent.RITE_BROKEN)
	assert_null(herald.rite)
	herald.pos = home.pos.duplicate_pos()
	him.hp = 15
	herald.rest(content)
	assert_true(_wake(50).ok)
	assert_true(core.submit(StopRiteCommand.create(0, herald.id)).ok)
	assert_true(_month().is_empty())
	assert_eq(herald.points_left(), herald.own_ap(content), "he can walk again")
	assert_eq([_ghouls(), Horde.count(home.captives)], [0, 200])


func test_some_stand_up_after_every_sacrifice() -> void:
	home.captives = {"human": 5000}
	state.players[0].resources["blue_gems"] = 1000
	var rose: int = 0
	for _time: int in 30:
		herald.rest(content)
		var result: CommandResult = core.submit(CastRitualCommand.create(0, herald.id, "feed_the_cube"))
		assert_true(result.ok)
		for event: GameEvent in result.events:
			rose += DictRead.get_int(event.data, "count") if event.type == GameEvent.GHOULS_ROSE else 0
	assert_between(rose, 100, 200, "about 5 of 100")
	assert_eq(_ghouls(), rose)


func test_ghouls_do_not_heal() -> void:
	var ghoul: UnitDef = content.get_unit("undead_servant")
	assert_eq(ghoul.resist_to("poison"), 100)
	assert_true(BattleEffects.immune(Battle.Fighter.of(UnitState.create(1, ghoul), ghoul, 1, 0, false), BattleEffects.ASLEEP), "the dead do not sleep")
	var army: ArmyState = TestFixtures.add_army(core, 0, home.pos.cell, {"undead_servant": 1, "whispered_villager": 1})
	for unit: UnitState in army.units:
		unit.hp = 1
	for _month_number: int in 4:
		Economy.heal_units(content, state)
	assert_eq(army.units[0].hp, 1)
	assert_gt(army.units[1].hp, 1)


func test_the_newly_turned_grow_into_the_old_kinds() -> void:
	var older: Dictionary[String, String] = {"whispered_villager": "deep_one_ravager", "maddened_militiaman": "deep_one_reefguard", "hollow_crossbowman": "deep_one_spearfisher",
		"tide_skulker": "deep_one_lurker", "brine_swollen": "deep_one_devourer"}
	for unit_id: String in older:
		var def: UnitDef = content.get_unit(unit_id)
		assert_true(def.tags.has("deep_one"))
		var later: UnitDef = content.get_unit(older[unit_id])
		assert_gt(later.power(), def.power())
		var army: ArmyState = TestFixtures.add_army(core, 0, home.pos.cell, {unit_id: 1})
		Experience.apply(content, state, [army], [{"unit": army.units[0].id, "xp": 200}])
		assert_eq(army.units[0].def_id, later.id)
		state.remove_army(army.id)


func test_it_is_saved() -> void:
	assert_true(_wake(40).ok)
	var again: GameState = GameState.from_dict(state.to_dict())
	assert_eq(again.checksum(), state.checksum())
	assert_eq([again.get_army(herald.id).rite.count, again.get_army(herald.id).rite.left], [40, 6])
	for command: Command in [CastRitualCommand.create(0, 1, "wake_the_dead"), StopRiteCommand.create(0, 1)] as Array[Command]:
		assert_eq(CommandCodec.from_dict(command.to_dict()).to_dict(), command.to_dict())

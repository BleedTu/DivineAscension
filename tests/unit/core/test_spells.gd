extends GutTest
## Battle spells: known spells and spell slots, choosing them, automatic casting with cooldown, fatigue and
## rest, and where casters aim.


func _army(core: GameCore, owner_id: int, cell: Vector2i, units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, owner_id, cell, units)


func _unit_of(army: ArmyState, def_id: String) -> UnitState:
	for unit: UnitState in army.units:
		if unit.def_id == def_id:
			return unit
	return null


func _fighter(def_id: String, cell: Vector2i, side: int, unit_id: int) -> Battle.Fighter:
	var fighter: Battle.Fighter = Battle.Fighter.new()
	fighter.def = TestFixtures.content().get_unit(def_id)
	fighter.unit = UnitState.new()
	fighter.unit.id = unit_id
	fighter.unit.def_id = def_id
	fighter.hp = fighter.def.hp
	fighter.unit.hp = fighter.hp
	fighter.cell = cell
	fighter.side = side
	fighter.size = fighter.def.size
	return fighter


func _strike_on(fighters: Array[Battle.Fighter]) -> Battle.Strike:
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = TestFixtures.content()
	strike.rng = GameRng.from_seed(1)
	strike.round_number = 1
	strike.report = Battle.Report.new()
	strike.fighters = fighters
	for fighter: Battle.Fighter in fighters:
		for cell: Vector2i in fighter.cells():
			strike.occupancy[cell] = fighter
	return strike


## Fights a battle where the attacking herald carries only [param chosen] spells.
func _battle(game_seed: int, chosen: PackedStringArray) -> Battle.Report:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), game_seed)
	var attacker: ArmyState = _army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 10, "dawn_archer": 4})
	var defender: ArmyState = _army(core, GameState.NEUTRAL, Vector2i(1, 0), {"brute": 3, "bandit": 10, "wolf": 6})
	var herald: UnitState = _unit_of(attacker, "dawn_herald")
	herald.spells = chosen
	herald.chose_spells = true
	return Battle.fight(core.content, core.state.rng, [attacker], [defender])


func _casts(report: Battle.Report, spell_name: String) -> Array[int]:
	var rounds: Array[int] = []
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "cast" and DictRead.get_string(action, "spell") == spell_name:
			rounds.append(DictRead.get_int(action, "round"))
	return rounds


func test_casters_know_spells_and_fill_their_slots() -> void:
	var content: ContentDB = TestFixtures.content()
	assert_eq(content.errors.size(), 0, ", ".join(content.errors))
	var herald: UnitDef = content.get_unit("dawn_herald")
	assert_gt(herald.spells.size(), herald.spell_slots, "the herald knows more spells than it can carry")
	var unit: UnitState = UnitState.create(1, herald)
	var slotted: Array[SpellDef] = unit.slotted(herald)
	assert_eq(slotted.size(), herald.spell_slots, "until chosen, the first known spells fill the slots")
	assert_eq(slotted[0], herald.spells[0])
	assert_eq(UnitState.create(2, content.get_unit("dawn_spearman")).slotted(content.get_unit("dawn_spearman")).size(), 0)


func test_unknown_spells_are_errors() -> void:
	var errors: PackedStringArray = PackedStringArray()
	UnitDef.from_dict({"id": "x", "name": "X", "hp": 5, "weapons": [{"name": "Fist", "damage": [1, 2]}],
		"spells": ["no_such_spell"]}, errors, {}, TestFixtures.content().spells)
	assert_true(" ".join(errors).contains("unknown spell"))
	errors.clear()
	SpellDef.from_dict({"id": "dud", "name": "Dud", "target": "enemy", "range": 5}, errors)
	assert_true(" ".join(errors).contains("needs damage or effects"))


func test_choosing_spells_for_a_caster() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var army: ArmyState = _army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 2})
	var herald: UnitState = _unit_of(army, "dawn_herald")
	var result: CommandResult = core.submit(SetSpellsCommand.create(0, army.id, herald.id, PackedStringArray(["blessing", "mend"])))
	assert_true(result.ok, result.reason)
	assert_true(herald.chose_spells)
	var ids: PackedStringArray = PackedStringArray()
	for spell: SpellDef in herald.slotted(core.content.get_unit("dawn_herald")):
		ids.append(spell.id)
	assert_eq(ids, PackedStringArray(["blessing", "mend"]), "the chosen spells, in the chosen order")
	var saved: UnitState = UnitState.from_dict(herald.to_dict())
	assert_eq(saved.spells, herald.spells, "the choice is saved")
	assert_true(saved.chose_spells)
	var empty: CommandResult = core.submit(SetSpellsCommand.create(0, army.id, herald.id, PackedStringArray()))
	assert_true(empty.ok, "a caster may carry no spells")
	assert_eq(herald.slotted(core.content.get_unit("dawn_herald")).size(), 0)


func test_bad_spell_choices_are_refused() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var army: ArmyState = _army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 2})
	var herald: UnitState = _unit_of(army, "dawn_herald")
	var spearman: UnitState = _unit_of(army, "dawn_spearman")
	var cases: Array[SetSpellsCommand] = [
		SetSpellsCommand.create(0, army.id, herald.id, PackedStringArray(["sunlance", "mend", "blessing"])),
		SetSpellsCommand.create(0, army.id, herald.id, PackedStringArray(["fireball"])),
		SetSpellsCommand.create(0, army.id, herald.id, PackedStringArray(["mend", "mend"])),
		SetSpellsCommand.create(0, army.id, spearman.id, PackedStringArray(["mend"])),
		SetSpellsCommand.create(0, army.id + 999, herald.id, PackedStringArray(["mend"])),
	]
	for command: SetSpellsCommand in cases:
		assert_false(core.submit(command).ok, "refused: %s" % command.to_dict())
	assert_false(herald.chose_spells, "nothing changed")


func test_the_command_replays() -> void:
	var command: SetSpellsCommand = SetSpellsCommand.create(0, 7, 9, PackedStringArray(["mend", "aegis"]))
	var again: Command = CommandCodec.from_dict(command.to_dict())
	assert_not_null(again)
	assert_eq(again.to_dict(), command.to_dict())


func test_only_slotted_spells_are_cast() -> void:
	for game_seed: int in 3:
		var report: Battle.Report = _battle(game_seed, PackedStringArray(["sunlance"]))
		assert_gt(_casts(report, "Sunlance").size(), 0, "the slotted spell is cast")
		for action: Dictionary in report.actions:
			if DictRead.get_string(action, "kind") == "cast":
				assert_eq(DictRead.get_string(action, "spell"), "Sunlance", "no other spell is cast")
		var none: Battle.Report = _battle(game_seed, PackedStringArray())
		for action: Dictionary in none.actions:
			assert_ne(DictRead.get_string(action, "kind"), "cast", "a caster with empty slots casts nothing")


func test_cooldown_fatigue_and_rest() -> void:
	var sunlance: SpellDef = TestFixtures.content().spells["sunlance"]
	for game_seed: int in 4:
		var rounds: Array[int] = _casts(_battle(game_seed, PackedStringArray(["sunlance"])), "Sunlance")
		var window_start: int = -1
		for index: int in rounds.size():
			var now: int = rounds[index]
			if index > 0:
				assert_gt(now - rounds[index - 1], sunlance.cooldown, "seed %d: the cooldown is waited out" % game_seed)
			if window_start < 0 or now > window_start + sunlance.fatigue - 1:
				if window_start >= 0:
					assert_gte(now, window_start + sunlance.fatigue + sunlance.rest,
						"seed %d: after its fatigue rounds the spell rests" % game_seed)
				window_start = now


func test_area_spells_are_aimed_away_from_friends() -> void:
	var caster: Battle.Fighter = _fighter("debug_hero", Vector2i(0, 5), 0, 1)
	var friend: Battle.Fighter = _fighter("levy", Vector2i(5, 5), 0, 2)
	var crowded: Battle.Fighter = _fighter("levy", Vector2i(6, 5), 1, 3)
	var alone: Battle.Fighter = _fighter("levy", Vector2i(5, 9), 1, 4)
	var strike: Battle.Strike = _strike_on([caster, friend, crowded, alone])
	var fireball: SpellDef = TestFixtures.content().spells["fireball"]
	assert_eq(Battle._spell_target(strike, caster, fireball), alone, "the enemy away from friends")
	var lone: Battle.Strike = _strike_on([caster, friend, crowded])
	assert_null(Battle._spell_target(lone, caster, fireball), "no fireball that hits as many friends as foes")
	var sunlance: SpellDef = TestFixtures.content().spells["sunlance"]
	assert_eq(Battle._spell_target(lone, caster, sunlance), crowded, "a single-target spell never hurts friends")


func test_area_spells_still_hurt_friends() -> void:
	var caster: Battle.Fighter = _fighter("debug_hero", Vector2i(0, 5), 0, 1)
	var friend: Battle.Fighter = _fighter("levy", Vector2i(5, 5), 0, 2)
	var foe: Battle.Fighter = _fighter("levy", Vector2i(6, 5), 1, 3)
	var other_foe: Battle.Fighter = _fighter("levy", Vector2i(6, 6), 1, 4)
	var third_foe: Battle.Fighter = _fighter("levy", Vector2i(6, 4), 1, 5)
	var strike: Battle.Strike = _strike_on([caster, friend, foe, other_foe, third_foe])
	caster.slotted = [TestFixtures.content().spells["fireball"]]
	assert_true(Battle._cast(strike, caster))
	var friend_hit: bool = false
	for action: Dictionary in strike.report.actions:
		if DictRead.get_string(action, "kind") == "strike" and DictRead.get_int(action, "target") == friend.unit.id:
			friend_hit = true
			assert_true(DictRead.get_bool(action, "hit"), "spells never miss")
	assert_true(friend_hit, "the friend in the blast is struck too")


func test_healing_finds_the_wounded_and_buffs_only_friends() -> void:
	var caster: Battle.Fighter = _fighter("dawn_herald", Vector2i(0, 5), 0, 1)
	var hale: Battle.Fighter = _fighter("dawn_spearman", Vector2i(1, 5), 0, 2)
	var hurt: Battle.Fighter = _fighter("dawn_spearman", Vector2i(2, 5), 0, 3)
	var foe: Battle.Fighter = _fighter("bandit", Vector2i(3, 5), 1, 4)
	hurt.hp = 2
	hurt.unit.hp = 2
	var strike: Battle.Strike = _strike_on([caster, hale, hurt, foe])
	var mend: SpellDef = TestFixtures.content().spells["mend"]
	assert_eq(Battle._spell_target(strike, caster, mend), hurt)
	caster.slotted = [mend]
	assert_true(Battle._cast(strike, caster))
	assert_gt(hurt.hp, 2, "healed")
	assert_lte(hurt.hp, hurt.def.hp)
	var blessing: SpellDef = TestFixtures.content().spells["blessing"]
	var friends: Array[Battle.Fighter] = Battle._spell_friends(strike, caster, hurt, blessing)
	assert_true(friends.has(hale) and friends.has(hurt))
	assert_false(friends.has(foe), "blessings touch only friends")
	var again: Battle.Strike = _strike_on([caster, hale, foe])
	assert_null(Battle._spell_target(again, caster, mend), "no healing when nobody is hurt")

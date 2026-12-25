extends GutTest
## The Carapace Legion's units in battle ([Battle]): eggs that hatch, shells that give damage back, great shields, harpoons and acid.

const KINDS: PackedStringArray = ["scavenger", "centurion", "skitterer", "impaler", "spitter", "broodmother", "bulwark", "juggernaut", "herald"]

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppp"]))


func _fight(attackers: Dictionary[String, int], defenders: Dictionary[String, int], game_seed: int = 3) -> Battle.Report:
	var first: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), attackers)
	var second: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), defenders)
	return Battle.fight(core.content, GameRng.from_seed(game_seed), [first] as Array[ArmyState], [second] as Array[ArmyState], Battle.Setting.of("plains"))


func _of_kind(report: Battle.Report, kind: String) -> Array[Dictionary]:
	return report.actions.filter(func(action: Dictionary) -> bool: return DictRead.get_string(action, "kind") == kind)


## A fighter of [param def_id] standing on [param cell].
func _fighter(def_id: String, side: int, cell: Vector2i) -> Battle.Fighter:
	var def: UnitDef = core.content.get_unit(def_id)
	var fighter: Battle.Fighter = Battle.Fighter.of(UnitState.create(100 + cell.x * 100 + cell.y, def), def, side + 1, side, false)
	fighter.cell = cell
	return fighter


func test_the_nine_live_in_the_sea_and_wear_a_necklace_and_a_relic() -> void:
	for kind: String in KINDS:
		var def: UnitDef = core.content.get_unit("carapace_" + kind)
		assert_not_null(def, kind)
		assert_true(def.has_rule(TraitDef.AMPHIBIAN), "%s climbs out of the sea" % kind)
		assert_eq([Items.places(core.content, def, "necklace"), Items.places(core.content, def, "relic")], [1, 1], kind)
		assert_eq([Items.places(core.content, def, "weapon"), Items.places(core.content, def, "body")], [0, 0], kind)


func test_the_broodmother_hatches_skitterers_that_fight_and_vanish() -> void:
	var report: Battle.Report = _fight({"carapace_broodmother": 1}, {"militia": 12})
	var hatched: Array[Dictionary] = _of_kind(report, "hatch")
	assert_between(hatched.size(), 2, 60)
	var young: Dictionary[int, bool] = {}
	var places: Dictionary[Vector2i, bool] = {}
	for action: Dictionary in hatched:
		var unit: Dictionary = DictRead.get_dict(action, "unit")
		assert_eq(DictRead.get_string(unit, "def"), "carapace_skitterer")
		assert_gte(DictRead.get_int(unit, "uid"), Battle.HATCHED)
		assert_false(young.has(DictRead.get_int(unit, "uid")), "every one has its own id")
		young[DictRead.get_int(unit, "uid")] = true
		if DictRead.get_int(action, "round") == 1:
			var cell: Vector2i = Vector2i(DictRead.get_int(unit, "x"), DictRead.get_int(unit, "y"))
			assert_false(places.has(cell), "each on a square of its own")
			places[cell] = true
	var blows: int = 0
	for action: Dictionary in _of_kind(report, "strike"):
		blows += 1 if young.has(DictRead.get_int(action, "actor")) else 0
	assert_gt(blows, 0, "they fight")
	for unit_id: int in report.dead + report.routed:
		assert_false(young.has(unit_id), "but belong to no army")
	for gained: Dictionary in report.experience:
		assert_false(young.has(DictRead.get_int(gained, "unit")))


func test_the_same_battle_hatches_the_same() -> void:
	var logs: Array[String] = []
	for _time: int in 2:
		core = TestFixtures.arena(PackedStringArray(["pppp"]))
		logs.append(JSON.stringify(_fight({"carapace_broodmother": 1, "carapace_skitterer": 6}, {"militia": 14}, 9).to_dict()))
	assert_eq(logs[0].hash(), logs[1].hash())


func test_no_more_hatch_than_there_is_room() -> void:
	var field: Battlefield = Battlefield.new()
	field.width = 5
	field.height = 4
	var mother: Battle.Fighter = _fighter("carapace_broodmother", 0, Vector2i(0, 0))
	var foe: Battle.Fighter = _fighter("militia", 1, Vector2i(4, 0))
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = core.content
	strike.field = field
	strike.fighters = [mother, foe]
	strike.crowd = BattleCrowd.of(field, strike.fighters)
	strike.rng = GameRng.from_seed(1)
	strike.report = Battle.Report.new()
	for _time: int in 3:
		Battle._hatch(strike, mother, core.content.spells["hatching"])
	assert_eq(strike.report.actions.size(), 3, "three squares were free")
	assert_eq(strike.crowd.fighting[0], 4)


func test_a_thorny_shell_now_and_then_gives_damage_back() -> void:
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = core.content
	strike.rng = GameRng.from_seed(5)
	var field: Battlefield = Battlefield.new()
	field.width = 4
	field.height = 2
	var brute: Battle.Fighter = _fighter("brute", 0, Vector2i(0, 0))
	var shell: Battle.Fighter = _fighter("carapace_skitterer", 1, Vector2i(2, 0))
	brute.hp = 100000
	shell.hp = 10000000
	strike.fighters = [brute, shell]
	strike.crowd = BattleCrowd.of(field, strike.fighters)
	strike.report = Battle.Report.new()
	for _blow: int in 1000:
		Battle._deal(strike, brute, shell, core.content.weapons["great_club"], 12, {})
	var back: Array[Dictionary] = _of_kind(strike.report, "thorns")
	assert_between(back.size(), 25, 80, "5% of the blows")
	for action: Dictionary in back:
		assert_eq(DictRead.get_int(action, "damage"), 2, "15% of 11 or 12")
	assert_eq(brute.hp, 100000 - 2 * back.size())
	strike.report.actions.clear()
	for _blow: int in 1000:
		Battle._deal(strike, brute, shell, core.content.weapons["great_club"], 500, {})
	for action: Dictionary in _of_kind(strike.report, "thorns"):
		assert_eq(DictRead.get_int(action, "damage"), 4, "never more")


func test_a_blow_can_be_the_last_of_who_strikes_a_thorny_shell() -> void:
	var died: bool = false
	for game_seed: int in range(1, 60):
		var strike: Battle.Strike = Battle.Strike.new()
		strike.content = core.content
		strike.rng = GameRng.from_seed(game_seed)
		var field: Battlefield = Battlefield.new()
		field.width = 4
		field.height = 1
		var man: Battle.Fighter = _fighter("militia", 0, Vector2i(0, 0))
		var shell: Battle.Fighter = _fighter("carapace_skitterer", 1, Vector2i(1, 0))
		man.hp = 1
		shell.hp = 10000
		strike.fighters = [man, shell]
		strike.crowd = BattleCrowd.of(field, strike.fighters)
		strike.report = Battle.Report.new()
		Battle._deal(strike, man, shell, core.content.weapons["pitchfork"], 9, {})
		if man.dead:
			died = true
			assert_eq(shell.kills, 1)
			Battle._strike(strike, man, shell, core.content.weapons["pitchfork"], 0, false)
			assert_eq(strike.report.actions.size(), 2, "the dead strike no more")
	assert_true(died)


func test_great_shields_cover_those_behind_them() -> void:
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = core.content
	var archer: Battle.Fighter = _fighter("dawn_archer", 0, Vector2i(0, 4))
	var shield: Battle.Fighter = _fighter("carapace_bulwark", 1, Vector2i(8, 4))
	var behind: Battle.Fighter = _fighter("carapace_spitter", 1, Vector2i(10, 4))
	strike.bulwarks = [shield]
	assert_almost_eq(Battle._shielded(strike, archer, behind), 0.4, 0.001)
	assert_eq(Battle._shielded(strike, archer, shield), 0.0, "not itself")
	assert_eq(Battle._shielded(strike, archer, _fighter("carapace_spitter", 1, Vector2i(6, 4))), 0.0, "not those before it")
	assert_eq(Battle._shielded(strike, archer, _fighter("carapace_spitter", 1, Vector2i(13, 4))), 0.0, "not those far behind")
	assert_eq(Battle._shielded(strike, archer, _fighter("carapace_broodmother", 1, Vector2i(10, 3))), 0.0, "nor anyone bigger")
	assert_eq(Battle._shielded(strike, _fighter("dawn_archer", 1, Vector2i(0, 4)), _fighter("militia", 0, Vector2i(10, 4))), 0.0, "nor its enemies")
	shield.dead = true
	assert_eq(Battle._shielded(strike, archer, behind), 0.0, "nor when it has fallen")


func test_harpoons_and_acid_work_beneath_the_sea() -> void:
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = core.content
	strike.rng = GameRng.from_seed(2)
	strike.in_water = true
	for weapon_id: String in ["bone_harpoons", "acid_glob"]:
		assert_eq(Battle._in_water(strike, _fighter("carapace_impaler", 0, Vector2i(0, 0)), core.content.weapons[weapon_id], 8), 8, weapon_id)


func test_only_a_self_spell_can_hatch() -> void:
	var errors: PackedStringArray = PackedStringArray()
	SpellDef.from_dict({"id": "wrong", "target": "ally", "hatch": {"unit": "militia"}, "range": 3}, errors)
	assert_eq(errors.size(), 1)
	errors.clear()
	var right: SpellDef = SpellDef.from_dict({"id": "right", "target": "self", "hatch": {"unit": "militia", "count": [1, 4]}}, errors)
	assert_eq(errors, PackedStringArray())
	assert_eq([right.hatch_unit, right.hatch_min, right.hatch_max], ["militia", 1, 4])

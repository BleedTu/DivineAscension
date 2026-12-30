extends GutTest
## Weapons from the shared list, damage types and resistances, exploding dice, lasting effects and area shapes.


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


func _fight(game_seed: int, attackers: Dictionary[String, int], defenders: Dictionary[String, int]) -> Battle.Report:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), game_seed)
	var attacker: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), attackers)
	var defender: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), defenders)
	return Battle.fight(core.content, core.state.rng, [attacker], [defender])


func _kinds(report: Battle.Report) -> Dictionary[String, int]:
	var kinds: Dictionary[String, int] = {}
	for action: Dictionary in report.actions:
		var kind: String = DictRead.get_string(action, "kind")
		kinds[kind] = (kinds[kind] if kinds.has(kind) else 0) + 1
	return kinds


func test_units_take_their_weapons_from_the_shared_list() -> void:
	var content: ContentDB = TestFixtures.content()
	assert_eq(content.errors.size(), 0, "content loads cleanly: %s" % ", ".join(content.errors))
	var spearman: UnitDef = content.get_unit("dawn_spearman")
	assert_eq(spearman.weapons[0], content.weapons["spear"], "a weapon named by id is the listed one")
	assert_eq(spearman.melee_reach(), 2, "spears are long")
	var militia: UnitDef = content.get_unit("militia")
	assert_eq(militia.weapons[0].damage_max, 4, "a unit may change a listed weapon")
	assert_eq(militia.weapons[0].damage_type, DamageTypes.PIERCING, "and keeps what it does not change")
	assert_eq(content.weapons["short_sword"].damage_max, 5, "the listed weapon stays as it was")


func test_unknown_weapons_and_types_are_errors() -> void:
	var errors: PackedStringArray = PackedStringArray()
	UnitDef.from_dict({"id": "x", "name": "X", "hp": 5, "weapons": ["no_such_weapon"]}, errors, TestFixtures.content().weapons)
	assert_true(" ".join(errors).contains("unknown weapon"))
	errors.clear()
	UnitDef.from_dict({"id": "y", "name": "Y", "hp": 5, "resist": {"wind": 50},
		"weapons": [{"name": "Gust", "damage": [1, 2], "type": "wind"}]}, errors)
	assert_true(" ".join(errors).contains("unknown damage type 'wind'"))
	assert_true(" ".join(errors).contains("resists unknown damage type 'wind'"))


func test_resistance_lowers_damage_and_weakness_raises_it() -> void:
	assert_eq(DamageTypes.resisted(10, 0), 10)
	assert_eq(DamageTypes.resisted(10, 50), 5)
	assert_eq(DamageTypes.resisted(10, 100), 0, "100 is immune")
	assert_eq(DamageTypes.resisted(10, -50), 15)
	assert_eq(DamageTypes.resisted(10, -100), 20, "-100 doubles")
	var fiend: UnitDef = TestFixtures.content().get_unit("fiend")
	assert_eq(fiend.resist_to(DamageTypes.FIRE), 100)
	assert_lt(fiend.resist_to(DamageTypes.RADIANT), 0)
	assert_eq(fiend.resist_to(DamageTypes.COLD), 0)


func test_damage_explodes_only_at_the_maximum_and_rarely() -> void:
	var weapon: WeaponDef = WeaponDef.new()
	weapon.damage_min = 1
	weapon.damage_max = 6
	var rng: GameRng = GameRng.from_seed(3)
	var never: int = 0
	for _roll: int in 2000:
		var plain: Array[int] = Battle.roll_damage(weapon, 0.0, rng)
		assert_between(plain[0], 1, 6)
		never += plain[1]
	assert_eq(never, 0, "with no chance nothing explodes")
	var exploded: int = 0
	var past_max: int = 0
	for _roll: int in 6000:
		var rolled: Array[int] = Battle.roll_damage(weapon, 4.0, rng)
		exploded += rolled[1]
		if rolled[0] > 6:
			past_max += 1
	assert_between(exploded, 5, 80, "about 1 in 150 rolls explodes (%d of 6000)" % exploded)
	# An explosion that rolls a 1 adds nothing (the extra roll counts 1 less), so not every one passes 6.
	assert_lte(past_max, exploded, "only exploded rolls pass the maximum")
	assert_gt(past_max, 0)


func test_burning_hurts_each_round_unless_immune() -> void:
	var rng: GameRng = GameRng.from_seed(1)
	var levy: Battle.Fighter = _fighter("levy", Vector2i.ZERO, 0, 1)
	assert_eq(BattleEffects.apply(levy, BattleEffects.BURNING, 2, 3, 9, rng), "applied")
	var hurts: Array[Array] = BattleEffects.round_damage(levy)
	assert_eq(hurts.size(), 1)
	var burnt: int = hurts[0][1]
	assert_eq(burnt, 2)
	var fiend: Battle.Fighter = _fighter("fiend", Vector2i.ZERO, 1, 2)
	assert_eq(BattleEffects.apply(fiend, BattleEffects.BURNING, 2, 3, 9, rng), "immune", "fire-immune units do not burn")
	for _round: int in 3:
		BattleEffects.wear_off(levy, rng)
	assert_false(levy.statuses.has(BattleEffects.BURNING), "burning ends after its rounds")


func test_stunned_and_held_units_cannot_move_and_are_easier_to_hit() -> void:
	var levy: Battle.Fighter = _fighter("levy", Vector2i.ZERO, 0, 1)
	var status: BattleEffects.Status = BattleEffects.Status.new()
	status.kind = BattleEffects.STUNNED
	status.rounds = 2
	levy.statuses[BattleEffects.STUNNED] = status
	assert_false(BattleEffects.can_act(levy))
	assert_false(BattleEffects.can_move(levy))
	assert_gt(BattleEffects.hit_bonus(levy), 0.0)
	levy.statuses.clear()
	var held: BattleEffects.Status = BattleEffects.Status.new()
	held.kind = BattleEffects.HELD
	held.rounds = 2
	levy.statuses[BattleEffects.HELD] = held
	assert_true(BattleEffects.can_act(levy), "held units still strike")
	assert_false(BattleEffects.can_move(levy))


func test_chill_and_weakness_lower_strength() -> void:
	var rng: GameRng = GameRng.from_seed(1)
	var knight: Battle.Fighter = _fighter("silver_knight", Vector2i.ZERO, 0, 1)
	var strength: int = BattleEffects.strength_of(knight)
	BattleEffects.apply(knight, BattleEffects.WEAKENED, 2, 0, 0, rng)
	assert_eq(BattleEffects.strength_of(knight), maxi(strength - 2, 0))
	assert_eq(knight.statuses[BattleEffects.WEAKENED].rounds, BattleEffects.DEFAULT_ROUNDS[BattleEffects.WEAKENED],
		"rounds default per effect")


func test_fearless_units_cannot_be_frightened() -> void:
	var fighter: Battle.Fighter = _fighter("levy", Vector2i.ZERO, 0, 1)
	var bonus: Dictionary[String, int] = {"morale": UnitDef.FEARLESS}
	var fearless: UnitDef = fighter.def.boosted(bonus)
	fighter.def = fearless
	assert_eq(BattleEffects.apply(fighter, BattleEffects.AFRAID, 3, 1, 0, GameRng.from_seed(1)), "immune")


func test_area_shapes_hit_friend_and_foe() -> void:
	var strike: Battle.Strike = Battle.Strike.new()
	var wielder: Battle.Fighter = _fighter("levy", Vector2i(2, 5), 0, 1)
	var target: Battle.Fighter = _fighter("levy", Vector2i(6, 5), 1, 2)
	var friend: Battle.Fighter = _fighter("levy", Vector2i(7, 5), 0, 3)
	var far: Battle.Fighter = _fighter("levy", Vector2i(11, 9), 1, 4)
	strike.crowd = BattleCrowd.on_squares(20, 12, [wielder, target, friend, far] as Array[Battle.Fighter])
	var burst: WeaponDef = WeaponDef.new()
	burst.area = WeaponDef.BURST
	burst.area_size = 1
	var hit: Array[Battle.Fighter] = Battle._in_area(strike, wielder, target, burst)
	assert_eq(hit[0], target, "the target is struck first")
	assert_true(hit.has(friend), "a burst strikes friends next to the target")
	assert_false(hit.has(far))
	assert_false(hit.has(wielder), "never the wielder")
	var line: WeaponDef = WeaponDef.new()
	line.area = WeaponDef.LINE
	line.area_size = 2
	var behind: Battle.Fighter = _fighter("levy", Vector2i(8, 5), 1, 5)
	strike.crowd = BattleCrowd.on_squares(20, 12, [wielder, target, friend, far, behind] as Array[Battle.Fighter])
	var lined: Array[Battle.Fighter] = Battle._in_area(strike, wielder, target, line)
	assert_true(lined.has(friend) and lined.has(behind), "a line runs on past the target")
	var cone: WeaponDef = WeaponDef.new()
	cone.area = WeaponDef.CONE
	cone.area_size = 3
	var near: Battle.Fighter = _fighter("levy", Vector2i(4, 5), 1, 6)
	var back: Battle.Fighter = _fighter("levy", Vector2i(0, 5), 0, 7)
	strike.crowd = BattleCrowd.on_squares(20, 12, [wielder, target, friend, far, behind, near, back] as Array[Battle.Fighter])
	var coned: Array[Battle.Fighter] = Battle._in_area(strike, wielder, near, cone)
	assert_true(coned.has(near))
	assert_false(coned.has(back), "a cone only reaches forward")


func test_poison_and_chill_take_hold_in_battle() -> void:
	var kinds: Dictionary[String, int] = {}
	# Many fights: an effect that wears off before its bearer falls is seen in about one of six.
	for game_seed: int in 20:
		var report: Battle.Report = _fight(game_seed, {"dawn_herald": 1, "militia": 8}, {"cave_crawler": 6, "dusk_shade": 4})
		for kind: String in _kinds(report):
			kinds[kind] = (kinds[kind] if kinds.has(kind) else 0) + _kinds(report)[kind]
	assert_gt(kinds["effect"] if kinds.has("effect") else 0, 0, "effects take hold")
	assert_gt(kinds["tick"] if kinds.has("tick") else 0, 0, "poison hurts round by round")
	assert_gt(kinds["recover"] if kinds.has("recover") else 0, 0, "effects wear off")


func test_limited_ammo_runs_out() -> void:
	var report: Battle.Report = _fight(2, {"dawn_herald": 1, "dawn_archer": 2}, {"brute": 1, "first_sinner": 1})
	var shots: Dictionary[int, int] = {}
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "strike" and DictRead.get_bool(action, "ranged") \
				and DictRead.get_string(action, "weapon") == "Short Bow":
			var actor: int = DictRead.get_int(action, "actor")
			shots[actor] = (shots[actor] if shots.has(actor) else 0) + 1
	assert_false(shots.is_empty(), "archers shot")
	for actor: int in shots:
		assert_lte(shots[actor], TestFixtures.content().weapons["short_bow"].ammo, "no more shots than arrows")


func test_resistant_units_take_less_from_their_element() -> void:
	# Angels are immune to radiant: sunblades never hurt them.
	var report: Battle.Report = _fight(1, {"dawn_herald": 1, "sunguard": 6}, {"angel": 2})
	var angels: Dictionary[int, bool] = {}
	for entry: Dictionary in report.units:
		if DictRead.get_string(entry, "def") == "angel":
			angels[DictRead.get_int(entry, "uid")] = true
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "strike" and angels.has(DictRead.get_int(action, "target")) \
				and DictRead.get_string(action, "type") == DamageTypes.RADIANT:
			assert_eq(DictRead.get_int(action, "damage"), 0, "radiant does nothing to the radiant-immune")

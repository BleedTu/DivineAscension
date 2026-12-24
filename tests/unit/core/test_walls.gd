extends GutTest
## Walls in battle ([Battlefield], [Battle]): who stands on them, shooting up and down, melee through them; and the sortie
## ([Sortie]): the charge out of the gate, the way back, and those left outside.

const PALISADE: String = "town_palisade"
const STONE: String = "citadel_walls"

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["ppp"]), 1)


func _army(player: int, units: Dictionary[String, int], order: String = ArmyState.ORDER_AUTO) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, player, Vector2i(0, 0), units)
	army.battle_order = order
	return army


func _fight(attackers: ArmyState, defenders: ArmyState, layout: String, game_seed: int = 1) -> Battle.Report:
	return Battle.fight(core.content, GameRng.from_seed(game_seed), [attackers] as Array[ArmyState], [defenders] as Array[ArmyState],
		Battle.Setting.of("plains", layout))


func _fighter(unit_id: String, side: int, cell: Vector2i) -> Battle.Fighter:
	var made: Battle.Fighter = Battle.Fighter.new()
	made.unit = UnitState.create(core.state.new_id(), core.content.get_unit(unit_id))
	made.def = core.content.get_unit(unit_id)
	made.hp = made.def.hp
	made.side = side
	made.cell = cell
	made.size = made.def.size
	return made


func _strike(layout: String) -> Battle.Strike:
	var none: Dictionary[String, PackedInt32Array] = {"front": PackedInt32Array([1])}
	var strike: Battle.Strike = Battle.Strike.new()
	strike.content = core.content
	strike.field = Battlefield.build(core.content, GameRng.from_seed(1), "plains", layout, none, {"front": PackedInt32Array([2])})
	strike.rng = GameRng.from_seed(2)
	strike.report = Battle.Report.new()
	return strike


func _kinds(report: Battle.Report, kind: String) -> Array[Dictionary]:
	return report.actions.filter(func(action: Dictionary) -> bool: return DictRead.get_string(action, "kind") == kind)


func test_the_wall_stands_right_before_the_zone_and_archers_man_it() -> void:
	var defenders: ArmyState = _army(1, {"captain": 1, "dawn_swordsman": 10, "dawn_archer": 6})
	var report: Battle.Report = Battle.muster(core.content, GameRng.from_seed(1), [_army(0, {"militia": 5})] as Array[ArmyState],
		[defenders] as Array[ArmyState], Battle.Setting.of("plains", STONE))
	var field: Battlefield = Battlefield.frame_of(report.field)
	var wall_x: int = DictRead.get_int(report.field, "wall_x")
	assert_eq(wall_x + 1, field.zones[1].x, "units can be placed directly at the wall")
	for shown: Dictionary in report.units:
		if DictRead.get_string(shown, "def") == "dawn_archer":
			assert_eq(DictRead.get_int(shown, "x"), wall_x + 1, "archers go to the wall")
			assert_gt(absf(DictRead.get_int(shown, "y") - (field.height - 1) / 2.0), 1.4, "and leave the gate free")


func test_placed_armies_stay_where_their_player_put_them() -> void:
	var defenders: ArmyState = _army(1, {"captain": 1, "dawn_archer": 3})
	for index: int in defenders.units.size():
		defenders.units[index].spot = Vector2i(4, index)
	var report: Battle.Report = Battle.muster(core.content, GameRng.from_seed(1), [_army(0, {"militia": 5})] as Array[ArmyState],
		[defenders] as Array[ArmyState], Battle.Setting.of("plains", STONE))
	for shown: Dictionary in report.units:
		if DictRead.get_int(shown, "side") == Battle.DEFENDER:
			assert_eq(DictRead.get_int(shown, "x"), DictRead.get_int(report.field, "wall_x") + 5)


func test_shooting_up_is_harder_and_down_is_easier() -> void:
	for layout: String in [PALISADE, STONE]:
		var strike: Battle.Strike = _strike(layout)
		var wall_x: int = strike.field.wall_x
		var archer: Battle.Fighter = _fighter("dawn_archer", Battle.DEFENDER, Vector2i(wall_x + 1, 1))
		var foe: Battle.Fighter = _fighter("dawn_archer", Battle.ATTACKER, Vector2i(wall_x - 5, 1))
		strike.field.obstacles.erase(Vector2i(wall_x - 4, 1))
		assert_almost_eq(Battle._shot_bonus(strike, foe, archer), -0.25 if layout == STONE else -0.15, 0.001, "up")
		foe.cell.x = wall_x - 1
		assert_almost_eq(Battle._shot_bonus(strike, archer, foe), 0.1, 0.001, "down; the foot of the wall is no cover")
		var guard: Battle.Fighter = _fighter("dawn_swordsman", Battle.DEFENDER, Vector2i(wall_x + 1, 2))
		assert_almost_eq(Battle._shot_bonus(strike, foe, guard), -0.2, 0.001, "a swordsman stands behind it, in cover")
		archer.cell.x += 1
		assert_eq(strike.field.height_at(archer.cell), 0, "a step back he is on the ground")
		archer.cell.x -= 1
		strike.field.obstacles.erase(Vector2i(wall_x, 1))
		assert_false(Battle.on_wall(strike.field, archer), "that piece is broken")


func test_no_melee_through_a_wall_but_giants_and_flyers_reach_over_it() -> void:
	var strike: Battle.Strike = _strike(STONE)
	var wall_x: int = strike.field.wall_x
	var archer: Battle.Fighter = _fighter("dawn_archer", Battle.DEFENDER, Vector2i(wall_x + 1, 1))
	var foe: Battle.Fighter = _fighter("dawn_spearman", Battle.ATTACKER, Vector2i(wall_x - 1, 1))
	var crowd: BattleCrowd = BattleCrowd.of(strike.field, [foe, archer] as Array[Battle.Fighter])
	assert_true(Battle.struck_over(strike.field, crowd, foe, 2).is_empty())
	assert_true(Battle.struck_over(strike.field, crowd, archer, 2).is_empty(), "nor the other way")
	foe.flies = true
	assert_eq(Battle.struck_over(strike.field, crowd, foe, 2).size(), 1)
	foe.flies = false
	foe.size = Battle.GIANT
	assert_eq(Battle.struck_over(strike.field, crowd, foe, 2).size(), 1)
	foe.size = 1
	strike.field.obstacles.erase(Vector2i(wall_x, 1))
	assert_eq(Battle.struck_over(strike.field, crowd, foe, 2).size(), 1, "through a breach")


func test_walls_make_defenders_much_stronger() -> void:
	var wins: Dictionary[String, int] = {"": 0, STONE: 0}
	for layout: String in wins:
		for game_seed: int in 6:
			var report: Battle.Report = _fight(_army(0, {"captain": 1, "dawn_swordsman": 30}),
				_army(1, {"captain": 1, "dawn_swordsman": 18, "dawn_archer": 9}), layout, game_seed + 1)
			wins[layout] += 1 if report.winner == Battle.DEFENDER else 0
	assert_gt(wins[STONE], wins[""] + 2)


func test_a_sortie_charges_closes_the_gate_and_comes_back() -> void:
	var closed_behind: int = 0
	var came_back: int = 0
	var left: int = 0
	# Somebody is left outside in about one sortie of ten or twenty.
	for game_seed: int in 40:
		var defenders: ArmyState = _army(1, {"captain": 1, "dawn_swordsman": 14, "dawn_archer": 8}, ArmyState.ORDER_SORTIE)
		var report: Battle.Report = _fight(_army(0, {"captain": 1, "dawn_archer": 12, "dawn_swordsman": 18 + game_seed % 12}), defenders, STONE, game_seed + 1)
		var gates: Array[Dictionary] = _kinds(report, "gate")
		assert_false(gates.is_empty(), "seed %d: they charge" % game_seed)
		assert_true(DictRead.get_bool(gates[0], "open"))
		for index: int in range(1, gates.size()):
			assert_ne(DictRead.get_bool(gates[index], "open"), DictRead.get_bool(gates[index - 1], "open"), "open and closed in turn")
		closed_behind += 1 if gates.size() > 1 else 0
		left += _kinds(report, "abandon").size()
		var wall_x: int = DictRead.get_int(report.field, "wall_x")
		var who: Dictionary[int, String] = {}
		for shown: Dictionary in report.units:
			who[DictRead.get_int(shown, "uid")] = DictRead.get_string(shown, "def") if DictRead.get_int(shown, "side") == Battle.DEFENDER else ""
		var out: bool = false
		var outside: Dictionary[int, bool] = {}
		for move: Dictionary in _kinds(report, "move"):
			var kind: String = who[DictRead.get_int(move, "unit")]
			# Later, others may follow through a breach.
			if not kind.is_empty() and DictRead.get_int(move, "x") < wall_x and DictRead.get_int(move, "round") < DictRead.get_int(gates[0], "round") + 4:
				assert_eq(kind, "dawn_swordsman", "archers and commanders stay inside")
				out = true
		for move: Dictionary in _kinds(report, "move"):
			var unit: int = DictRead.get_int(move, "unit")
			if who[unit].is_empty():
				continue
			if DictRead.get_int(move, "x") < wall_x:
				outside[unit] = true
			elif DictRead.get_int(move, "x") > wall_x and outside.has(unit):
				came_back += 1
				outside.erase(unit)
		assert_true(out)
	assert_gt(closed_behind, 0)
	assert_gt(came_back, 0, "some charges fail, and men run back")
	assert_gt(left, 0, "sometimes the gate closes on the last")


func test_those_left_outside_give_up_or_flee_and_nobody_closes_a_gate_on_someone() -> void:
	var strike: Battle.Strike = _strike(STONE)
	var wall_x: int = strike.field.wall_x
	var gate_y: int = strike.field.gate[0].cell.y
	var inside: Battle.Fighter = _fighter("militia", Battle.DEFENDER, Vector2i(wall_x + 3, gate_y))
	var slow: Battle.Fighter = _fighter("militia", Battle.DEFENDER, Vector2i(wall_x - 6, gate_y))
	var foe: Battle.Fighter = _fighter("militia", Battle.ATTACKER, Vector2i(wall_x - 7, gate_y))
	strike.fighters = [foe, inside, slow]
	for fighter: Battle.Fighter in strike.fighters:
		fighter.army_id = 1
	strike.crowd = BattleCrowd.of(strike.field, strike.fighters)
	var sortie: Sortie = Sortie.of(strike.field, strike.fighters, {1: true} as Dictionary[int, bool])
	Sortie.open(strike)
	# Both charged; one is still out there.
	sortie.runners = [inside, slow]
	sortie._went = 3
	sortie._called = [inside, slow]
	sortie.stage = Sortie.BACK
	strike.crowd.place(foe, Vector2i(wall_x, gate_y))
	for round_number: int in range(1, 9):
		strike.round_number = round_number
		sortie.begin_round(strike, false)
	assert_true(strike.field.gate_open, "an enemy stands in the gate")
	strike.crowd.place(foe, Vector2i(wall_x - 7, gate_y))
	sortie.begin_round(strike, false)
	assert_false(strike.field.gate_open)
	assert_eq(sortie.stage, Sortie.OVER)
	assert_true(inside.holding)
	for round_number: int in range(9, 80):
		strike.round_number = round_number
		sortie.begin_round(strike, false)
	assert_true(slow.routed, "lost his nerve at last")
	assert_true(slow.fled, "beside an enemy he gives himself up")


func test_holders_come_out_when_the_attackers_are_nearly_beaten() -> void:
	var report: Battle.Report = _fight(_army(0, {"captain": 1, "militia": 3}), _army(1, {"captain": 1, "dawn_swordsman": 20}), PALISADE)
	assert_true(DictRead.get_bool(_kinds(report, "gate")[0], "open"))
	assert_eq(report.winner, Battle.DEFENDER)
	assert_lt(report.rounds, core.content.max_rounds, "not only when time runs out")


func test_the_gate_grows_with_the_field_and_nothing_stands_before_it() -> void:
	for tall: int in [20, 60]:
		var ids: PackedInt32Array = PackedInt32Array()
		for index: int in tall * tall / 4.0:
			ids.append(index + 10)
		var field: Battlefield = Battlefield.build(core.content, GameRng.from_seed(3), "forest", PALISADE, {"front": ids}, {"front": PackedInt32Array([1])})
		assert_eq(field.gate.size(), floori(3 * field.height / 20.0))
		for piece: Battlefield.Obstacle in field.gate:
			for step: int in range(1, Battlefield.GATE_ROOM.x + 1):
				assert_null(field.obstacle_at(piece.cell - Vector2i(step, 0)))


func test_others_weigh_walls_and_towns_recruit_twice() -> void:
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(1, 0), 0)
	assert_almost_eq(ConquestRules.wall_factor(core.content, town), 1.35, 0.001)
	assert_eq(ConquestRules.wall_factor(core.content, null), 1.0)
	assert_eq(core.content.get_site("town").levy_slots, 2)


func test_the_ai_charges_from_its_gate_only_against_archers() -> void:
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(0, 0), 0)
	var guards: ArmyState = _army(0, {"captain": 1, "dawn_swordsman": 12})
	assert_eq(town.owner, 0)
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)
	var foe: ArmyState = TestFixtures.add_army(core, 1, Vector2i(2, 0), {"captain": 1, "dawn_archer": 6})
	ConquestBot._man_walls(core, 0)
	assert_eq(guards.battle_order, ArmyState.ORDER_SORTIE)
	core.state.remove_army(foe.id)
	TestFixtures.add_army(core, 1, Vector2i(2, 0), {"captain": 1, "dawn_swordsman": 6})
	ConquestBot._man_walls(core, 0)
	assert_eq(guards.battle_order, ArmyState.ORDER_AUTO, "against swordsmen it holds the wall")

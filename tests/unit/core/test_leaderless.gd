extends GutTest
## Leaderless troops (an army whose commander fell): they stay on their tile, cannot move or cast rituals,
## do not count as an army for anything else, and another commander can take them in. And ritual types.

const ROWS: PackedStringArray = ["pppppp", "pppppp", "pppppp"]

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(ROWS)


func _band(cell: Vector2i, units: Dictionary[String, int]) -> ArmyState:
	var band: ArmyState = TestFixtures.add_army(core, 0, cell, units)
	band.leader_id = 0
	return band


func test_leaderless_troops_cannot_move_or_cast() -> void:
	var band: ArmyState = _band(Vector2i(1, 1), {"dawn_spearman": 4})
	assert_true(band.leaderless())
	var move: CommandResult = core.submit(MoveCommand.create(0, band.id, WorldPos.at(0, Vector2i(2, 1))))
	assert_false(move.ok)
	assert_string_contains(move.reason, "no commander")
	assert_false(core.submit(CastRitualCommand.create(0, band.id, "hymn_of_mending")).ok)


func test_a_commander_takes_leaderless_troops_in_without_losing_movement() -> void:
	var band: ArmyState = _band(Vector2i(1, 1), {"dawn_spearman": 4})
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1})
	var ids: Array[int] = []
	for unit: UnitState in band.units:
		ids.append(unit.id)
	assert_false(core.submit(TransferUnitsCommand.create(0, army.id, band.id, [army.leader_id] as Array[int])).ok)
	assert_true(core.submit(TransferUnitsCommand.create(0, band.id, army.id, ids)).ok)
	assert_eq(army.units.size(), 5)
	assert_eq(army.ap, army.max_ap(core.content), "leaderless troops that have not moved do not slow it")
	assert_null(core.state.get_army(band.id), "nobody left: the band is gone")


func test_troops_can_be_left_on_the_tile_and_picked_up_again() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_spearman": 4})
	army.ap = 1
	var spears: Array[int] = []
	for unit: UnitState in army.units:
		if unit.id != army.leader_id:
			spears.append(unit.id)
	assert_false(core.submit(TransferUnitsCommand.create(0, army.id, TransferUnitsCommand.LEAVE,
		[army.leader_id] as Array[int])).ok, "the commander cannot leave itself")
	assert_true(core.submit(TransferUnitsCommand.create(0, army.id, TransferUnitsCommand.LEAVE, spears.slice(0, 2))).ok)
	assert_true(core.submit(TransferUnitsCommand.create(0, army.id, TransferUnitsCommand.LEAVE, spears.slice(2, 4))).ok)
	var left: Array[ArmyState] = []
	for other: ArmyState in core.state.armies_at(army.pos):
		if other.leaderless():
			left.append(other)
	assert_eq(left.size(), 1, "troops left on one tile stay together")
	assert_eq(left[0].units.size(), 4)
	assert_eq(army.units.size(), 1)
	assert_false(core.submit(MoveCommand.create(0, left[0].id, WorldPos.at(0, Vector2i(2, 1)))).ok, "they do not walk alone")
	var fresh: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1})
	assert_true(core.submit(TransferUnitsCommand.create(0, left[0].id, fresh.id, spears)).ok)
	assert_eq(fresh.ap, 1, "the troops had walked: a new commander cannot take them further this month")


func test_leaderless_troops_do_not_count_as_an_army() -> void:
	var band: ArmyState = _band(Vector2i(1, 1), {"dawn_spearman": 4})
	assert_false(core.state.armies_of(0).has(band))
	assert_true(core.state.armies_of(0, true).has(band))
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(1, 1), 0)
	assert_null(RecruitCommand.army_here(core.state, citadel, 0), "troops cannot join leaderless troops")


func test_the_ai_gathers_its_leaderless_troops() -> void:
	var band: ArmyState = _band(Vector2i(1, 1), {"dawn_spearman": 4})
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1})
	core.state.players[0].is_ai = true
	ConquestBot.play_turn(core, 0)
	assert_null(core.state.get_army(band.id))
	assert_eq(army.units.size(), 5)


func test_rituals_have_types_and_conditions() -> void:
	var levies: RitualDef = core.content.get_ritual("raise_levies")
	assert_eq(levies.kind, RitualDef.SUMMON, "raising levies is a summoning")
	assert_true(levies.any_commander)
	assert_eq(levies.count_at("town"), 10)
	assert_eq(levies.count_at(""), 4, "elsewhere the plain count")
	var errors: PackedStringArray = PackedStringArray()
	var old: RitualDef = RitualDef.from_dict({"id": "old", "effect": {"kind": "summon", "unit": "levy", "count": 2},
		"once": true}, errors)
	assert_eq(old.kind, RitualDef.SUMMON, "older files still read")
	assert_true(old.once)
	var fresh: RitualDef = RitualDef.from_dict({"id": "new", "type": "healing",
		"conditions": {"commander": "any", "sites": ["village"]}}, errors)
	assert_eq(fresh.kind, RitualDef.HEAL)
	assert_eq(fresh.sites, PackedStringArray(["village"]))
	assert_true(errors.is_empty(), str(errors))
	RitualDef.from_dict({"id": "bad", "type": "teleporting"}, errors)
	assert_eq(errors.size(), 1, "an unknown type is reported")


func test_a_summoning_reports_the_new_units() -> void:
	TestFixtures.add_site(core, "village", Vector2i(1, 1), 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1})
	var result: CommandResult = core.submit(CastRitualCommand.create(0, army.id, "raise_levies"))
	assert_true(result.ok)
	var units: Array = DictRead.get_array(result.events[0].data, "units")
	assert_eq(units.size(), 6)
	for unit_id: Variant in units:
		assert_true(army.has_unit(roundi(DictRead.to_float(unit_id, 0.0))))

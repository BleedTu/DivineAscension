extends GutTest
## Commander groups: each army stands in its own band of its side's line (or merged with the side's other
## merged armies, or in a line behind), the army with the highest-ranked commander in the middle by default,
## and morale is kept army by army, held up by commanders' command rank.


func _ids(from: int, count: int) -> PackedInt32Array:
	var ids: PackedInt32Array = PackedInt32Array()
	for unit_id: int in range(from, from + count):
		ids.append(unit_id)
	return ids


func _band(from: int, count: int, line: int = 0) -> Battlefield.Band:
	return Battlefield.Band.of({"front": _ids(from, count)} as Dictionary[String, PackedInt32Array], line)


func _build(attackers: Array[Battlefield.Band], defenders: Array[Battlefield.Band]) -> Battlefield:
	return Battlefield.build_bands(TestFixtures.content(), GameRng.from_seed(1), "plains", "", attackers, defenders)


func _rows_of(field: Battlefield, ids: PackedInt32Array) -> Vector2i:
	var lowest: int = 1 << 20
	var highest: int = -1
	for unit_id: int in ids:
		lowest = mini(lowest, field.deployment[unit_id].y)
		highest = maxi(highest, field.deployment[unit_id].y)
	return Vector2i(lowest, highest)


func _columns_of(field: Battlefield, ids: PackedInt32Array) -> Vector2i:
	var lowest: int = 1 << 20
	var highest: int = -1
	for unit_id: int in ids:
		lowest = mini(lowest, field.deployment[unit_id].x)
		highest = maxi(highest, field.deployment[unit_id].x)
	return Vector2i(lowest, highest)


func test_one_band_deploys_as_before() -> void:
	var ranks: Dictionary[String, PackedInt32Array] = {"front": _ids(1, 50), "back": _ids(100, 20)}
	var enemy: Dictionary[String, PackedInt32Array] = {"front": _ids(500, 30)}
	var old: Battlefield = Battlefield.build(TestFixtures.content(), GameRng.from_seed(3), "plains", "", ranks, enemy)
	var banded: Battlefield = Battlefield.build_bands(TestFixtures.content(), GameRng.from_seed(3), "plains", "",
		[Battlefield.Band.of(ranks)] as Array[Battlefield.Band], [Battlefield.Band.of(enemy)] as Array[Battlefield.Band])
	assert_eq(banded.deployment, old.deployment)
	assert_eq(Vector2i(banded.width, banded.height), Vector2i(old.width, old.height))


func test_bands_stand_above_and_below_with_fronts_level() -> void:
	var field: Battlefield = _build([_band(1, 30), _band(100, 10)] as Array[Battlefield.Band], [_band(500, 20)] as Array[Battlefield.Band])
	var top: Vector2i = _rows_of(field, _ids(1, 30))
	var bottom: Vector2i = _rows_of(field, _ids(100, 10))
	assert_lt(top.y, bottom.x, "the first band above the second, with no row shared")
	assert_gt(top.y - top.x, bottom.y - bottom.x, "the bigger army gets more rows")
	assert_eq(_columns_of(field, _ids(1, 30)).y, _columns_of(field, _ids(100, 10)).y, "fronts level")


func test_a_band_can_stand_behind_the_front_line() -> void:
	var field: Battlefield = _build([_band(1, 30), _band(100, 10, 1)] as Array[Battlefield.Band], [_band(500, 20)] as Array[Battlefield.Band])
	var front: Vector2i = _columns_of(field, _ids(1, 30))
	var behind: Vector2i = _columns_of(field, _ids(100, 10))
	assert_lt(behind.y + Battlefield.LINE_GAP, front.x + 1, "behind the front line, toward its own edge")


func test_bands_too_many_for_the_field_still_stand_in_their_zone() -> void:
	var sizes: Dictionary[int, int] = {}
	var bands: Array[Battlefield.Band] = []
	for index: int in 6:
		sizes[index + 1] = 4
		bands.append(_band(index + 1, 1))
	var field: Battlefield = Battlefield.build_bands(TestFixtures.content(), GameRng.from_seed(1), "plains", "", bands,
		[_band(500, 5)] as Array[Battlefield.Band], sizes)
	var taken: Dictionary[Vector2i, bool] = {}
	for unit_id: int in range(1, 7):
		var cell: Vector2i = field.deployment[unit_id]
		assert_true(cell.x >= field.zones[0].x and cell.x + 3 <= field.zones[0].y and cell.y >= 0 and cell.y + 4 <= field.height,
			"inside the zone")
		for dx: int in 4:
			for dy: int in 4:
				assert_false(taken.has(cell + Vector2i(dx, dy)), "no two on one square")
				taken[cell + Vector2i(dx, dy)] = true


func _army(core: GameCore, player_id: int, units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, player_id, Vector2i(0, 0), units)


func _army_rows(report: Battle.Report, army_id: int) -> Vector2i:
	var lowest: int = 1 << 20
	var highest: int = -1
	for unit: Dictionary in report.units:
		if DictRead.get_int(unit, "army") == army_id:
			lowest = mini(lowest, DictRead.get_int(unit, "y"))
			highest = maxi(highest, DictRead.get_int(unit, "y"))
	return Vector2i(lowest, highest)


func test_the_highest_ranked_commander_stands_in_the_middle() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var mage: ArmyState = _army(core, 0, {"court_mage": 1, "dawn_spearman": 10} as Dictionary[String, int])
	var hero: ArmyState = _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 10} as Dictionary[String, int])
	var captain: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 10} as Dictionary[String, int])
	var enemy: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 20} as Dictionary[String, int])
	var report: Battle.Report = Battle.muster(core.content, core.state.rng, [mage, hero, captain] as Array[ArmyState], [enemy] as Array[ArmyState])
	var rows: Array[Vector2i] = [_army_rows(report, captain.id), _army_rows(report, hero.id), _army_rows(report, mage.id)]
	assert_lt(rows[0].y, rows[1].x, "the captain (rank 4) above the hero")
	assert_lt(rows[1].y, rows[2].x, "the court mage (rank 2) below it")


func test_set_places_and_merging() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var first: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 10} as Dictionary[String, int])
	var second: ArmyState = _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 10} as Dictionary[String, int])
	var enemy: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 20} as Dictionary[String, int])
	first.band_order = 0
	second.band_order = 1
	var report: Battle.Report = Battle.muster(core.content, core.state.rng, [first, second] as Array[ArmyState], [enemy] as Array[ArmyState])
	assert_lt(_army_rows(report, first.id).y, _army_rows(report, second.id).x, "set places override the ranks")
	first.merged = true
	second.merged = true
	report = Battle.muster(core.content, core.state.rng, [first, second] as Array[ArmyState], [enemy] as Array[ArmyState])
	assert_lt(absi(_square_of(report, "captain").y - _square_of(report, "dawn_herald").y), 2, "merged, their commanders stand side by side")
	assert_eq(_square_of(report, "captain").x, _square_of(report, "dawn_herald").x)


func _square_of(report: Battle.Report, def_id: String) -> Vector2i:
	for unit: Dictionary in report.units:
		if DictRead.get_string(unit, "def") == def_id:
			return Vector2i(DictRead.get_int(unit, "x"), DictRead.get_int(unit, "y"))
	return Vector2i(-1, -1)


func test_commanders_stand_in_the_middle_of_their_army() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var army: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 11, "dawn_archer": 11} as Dictionary[String, int])
	var enemy: ArmyState = _army(core, GameState.NEUTRAL, {"militia": 20} as Dictionary[String, int])
	for unit_id: String in core.content.units:
		var def: UnitDef = core.content.units[unit_id]
		if def.commander:
			assert_eq(def.rank, UnitDef.MID, "%s: the middle, as no commander sets another place yet" % unit_id)
	var report: Battle.Report = Battle.muster(core.content, core.state.rng, [army] as Array[ArmyState], [enemy] as Array[ArmyState])
	var captain: Vector2i = _square_of(report, "captain")
	var rows: Vector2i = _army_rows(report, army.id)
	assert_lt(absi(captain.y * 2 - rows.x - rows.y), 3, "half way between the first and the last row")
	assert_lt(captain.x, _square_of(report, "dawn_spearman").x, "behind the front")
	assert_gt(captain.x, _square_of(report, "dawn_archer").x, "before the archers")
	# One of them can be given another place.
	assert_eq(UnitDef.from_dict({"id": "x", "commander": true, "rank": "back"}, PackedStringArray()).rank, UnitDef.BACK)
	assert_eq(UnitDef.from_dict({"id": "x"}, PackedStringArray()).rank, UnitDef.FRONT, "soldiers stand in front unless told otherwise")


func test_break_points() -> void:
	var content: ContentDB = TestFixtures.content()
	assert_almost_eq(Battle.break_point(content, 0, 0, false), content.rout_losses, 0.001, "no commanders: as before")
	assert_gt(Battle.break_point(content, 10, 0, false), Battle.break_point(content, 4, 0, false), "a higher rank holds longer")
	assert_gt(Battle.break_point(content, 4, 10, false), Battle.break_point(content, 4, 0, false), "the hero nearby helps")
	assert_lt(Battle.break_point(content, 0, 0, true), content.rout_losses, "an army that lost its commanders breaks sooner")


func test_a_factions_hero_always_ranks_ten() -> void:
	var content: ContentDB = TestFixtures.content()
	for faction_id: String in content.faction_order:
		assert_eq(content.get_unit(content.get_faction(faction_id).commander).command_rank, ContentDB.HERO_COMMAND_RANK)
	assert_eq(content.get_unit("dawn_spearman").command_rank, 0, "troops have none")


func test_set_formation_is_kept_and_saved() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var army: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 4} as Dictionary[String, int])
	assert_false(core.submit(SetFormationCommand.create(1, army.id, 0, 0, false)).ok, "not your army")
	assert_false(core.submit(SetFormationCommand.create(0, army.id, 0, 2, false)).ok, "no third line")
	assert_true(core.submit(SetFormationCommand.create(0, army.id, 2, 1, true)).ok)
	var copy: ArmyState = ArmyState.from_dict(army.to_dict())
	assert_eq([copy.band_order, copy.band_line, copy.merged], [2, 1, true])
	var command: Command = CommandCodec.from_dict(SetFormationCommand.create(0, army.id, 2, 1, true).to_dict())
	assert_true(command is SetFormationCommand)


func test_formation_lists_bands_as_armies() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var mage: ArmyState = _army(core, 0, {"court_mage": 1, "dawn_spearman": 10} as Dictionary[String, int])
	var hero: ArmyState = _army(core, 0, {"dawn_herald": 1, "dawn_spearman": 10} as Dictionary[String, int])
	var captain: ArmyState = _army(core, 0, {"captain": 1, "dawn_spearman": 10} as Dictionary[String, int])
	var armies: Array[ArmyState] = [mage, hero, captain]
	var line: Array[PackedInt32Array] = Battle.formation(core.content, armies)
	assert_eq(line, [PackedInt32Array([captain.id]), PackedInt32Array([hero.id]), PackedInt32Array([mage.id])] as Array[PackedInt32Array],
		"the hero in the middle, the captain above, the mage below")
	mage.merged = true
	captain.merged = true
	captain.band_order = 0
	mage.band_order = 0
	hero.band_order = 1
	line = Battle.formation(core.content, armies)
	assert_eq(line, [PackedInt32Array([mage.id, captain.id]), PackedInt32Array([hero.id])] as Array[PackedInt32Array],
		"the merged armies share the first band")


func test_a_defender_cannot_change_its_line_once_attacked() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]), 1)
	var defender: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 0), {"captain": 1, "dawn_spearman": 4} as Dictionary[String, int])
	assert_true(core.submit(SetFormationCommand.create(0, defender.id, 1, 0, false)).ok, "set beforehand")
	var enemy: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(0, 0), {"militia": 6} as Dictionary[String, int])
	enemy.attack_target = defender.pos.duplicate_pos()
	assert_true(SetFormationCommand.under_attack(core.state, defender))
	assert_false(core.submit(SetFormationCommand.create(0, defender.id, 0, 1, true)).ok, "too late once attacked")
	assert_eq(defender.band_order, 1, "the line set beforehand stands")
	defender.attack_target = enemy.pos.duplicate_pos()
	assert_false(SetFormationCommand.under_attack(core.state, defender), "an attacker may still change its line")

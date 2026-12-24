extends GutTest
## Commanders lead only as many troops as their leadership allows ([Leadership]): recruits, hired mercenaries,
## summons and transferred troops join only where there is room.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["ppppp", "ppppp", "ppppp"]))
	core.state.players[0].resources["gold"] = 10000
	core.state.players[0].resources["white_gems"] = 1000


func _ids(army: ArmyState, def_id: String, count: int) -> Array[int]:
	var ids: Array[int] = []
	for unit: UnitState in army.units:
		if unit.def_id == def_id and ids.size() < count:
			ids.append(unit.id)
	return ids


func test_commanders_have_leadership_and_troops_take_command_points() -> void:
	var content: ContentDB = core.content
	assert_eq(content.get_unit("dawn_herald").leadership, 80, "the hero")
	assert_eq(content.get_unit("captain").leadership, 60)
	assert_eq(Leadership.points_of(content.get_unit("dawn_spearman")), 1)
	assert_eq(Leadership.points_of(content.get_unit("dawn_archer")), 1)
	assert_eq(Leadership.points_of(content.get_unit("silver_knight")), 2)
	assert_eq(Leadership.points_of(content.get_unit("captain")), 0, "commanders take no points")
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "captain": 1, "silver_knight": 3})
	assert_eq(Leadership.of(content, army), 140, "commanders in one army lead together")
	assert_eq(Leadership.used(content, army), 6)


func test_recruits_join_only_an_army_with_room() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	var herald: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 78})
	assert_true(core.submit(RecruitCommand.create(0, citadel.id, "dawn_spearman")).ok)
	assert_eq(herald.units.size(), 79, "5 more spearmen do not fit in 2 points of room")
	assert_eq(core.state.armies_of(0, true).size(), 2, "they stand guard instead")
	var captain: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"captain": 1})
	assert_true(core.submit(RecruitCommand.create(0, citadel.id, "dawn_spearman")).ok)
	assert_eq(herald.units.size(), 79)
	assert_eq(captain.units.size(), 1 + 5, "they join the captain, who has room")


func test_hired_knights_take_two_points_each() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	core.state.players[0].resources["gold"] = 1000
	# How many come changes from month to month.
	var knights: int = Mercenaries.terms(core.content, core.state, 0, core.content.get_mercenary("silver_knight_2")).count
	var herald: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 81 - knights * 2})
	core.state.players[0].offers = PackedStringArray(["silver_knight_2"])
	assert_true(core.submit(HireMercenaryCommand.create(0, "silver_knight_2", citadel.id)).ok)
	assert_eq(herald.units.size(), 82 - knights * 2, "one point too few free: they stand guard")
	core.state.players[0].offers = PackedStringArray(["silver_knight_2"])
	herald.units.remove_at(herald.units.size() - 1)
	assert_true(core.submit(HireMercenaryCommand.create(0, "silver_knight_2", citadel.id)).ok)
	assert_eq(Leadership.used(core.content, herald), 80)


func test_transfers_keep_both_armies_within_their_leadership() -> void:
	var herald: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_spearman": 80})
	var captain: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"captain": 1, "dawn_spearman": 10})
	assert_false(core.submit(TransferUnitsCommand.create(0, captain.id, herald.id, _ids(captain, "dawn_spearman", 1))).ok,
		"the herald's army is full")
	assert_false(core.submit(TransferUnitsCommand.create(0, herald.id, captain.id, _ids(herald, "dawn_spearman", 51))).ok,
		"the captain leads 60")
	assert_true(core.submit(TransferUnitsCommand.create(0, herald.id, captain.id, _ids(herald, "dawn_spearman", 50))).ok)
	assert_eq(Leadership.used(core.content, captain), 60)
	# A second commander in an army adds its leadership; it cannot leave troops behind that nobody can lead.
	var joint: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 2), {"dawn_herald": 1, "captain": 1, "dawn_spearman": 100})
	var other: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 2), {"captain": 1})
	assert_false(core.submit(TransferUnitsCommand.create(0, joint.id, other.id, _ids(joint, "captain", 1))).ok)
	assert_true(core.submit(TransferUnitsCommand.create(0, joint.id, TransferUnitsCommand.LEAVE, _ids(joint, "dawn_spearman", 20))).ok,
		"leaving troops on the tile is always possible")
	assert_true(core.submit(TransferUnitsCommand.create(0, joint.id, other.id, _ids(joint, "captain", 1))).ok,
		"with 80 left the herald can lead them alone")


func test_summons_need_room() -> void:
	var herald: ArmyState = TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1, "dawn_spearman": 78})
	var refused: CommandResult = core.submit(CastRitualCommand.create(0, herald.id, "call_sunguard"))
	assert_false(refused.ok, "3 sunguard in 2 points of room")
	assert_string_contains(refused.reason, "command points")
	herald.units.remove_at(herald.units.size() - 1)
	assert_true(core.submit(CastRitualCommand.create(0, herald.id, "call_sunguard")).ok)

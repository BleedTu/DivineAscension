extends GutTest
## Commanders under another commander ([TransferUnitsCommand]): a whole army joins another, its commander adds leadership and can
## leave again with an army of their own, and no commander is ever stuck among leaderless troops.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppp", "pppppp", "pppppp"]))


func _army(units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, 0, Vector2i(1, 1), units)


func _ids(army: ArmyState, def_id: String = "") -> Array[int]:
	var found: Array[int] = []
	for unit: UnitState in army.units:
		if def_id.is_empty() or unit.def_id == def_id:
			found.append(unit.id)
	return found


func _here() -> Array[ArmyState]:
	return core.state.armies_at(WorldPos.at(0, Vector2i(1, 1)))


func test_a_whole_army_joins_another_and_its_commander_can_leave_again() -> void:
	var herald: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 80})
	var captain: ArmyState = _army({"captain": 1, "dawn_archer": 50})
	var item: ItemState = ItemState.new()
	item.id = core.state.new_id()
	item.def_id = "iron_helm"
	item.bearer = captain.leader_id
	captain.items.append(item)
	captain.ap = 1
	var chief: int = captain.leader_id
	assert_false(core.submit(TransferUnitsCommand.create(0, captain.id, herald.id, [chief] as Array[int])).ok, "not without the troops")
	assert_true(core.submit(TransferUnitsCommand.create(0, captain.id, herald.id, _ids(captain))).ok, "both full armies together: the leadership adds up")
	assert_null(core.state.get_army(captain.id), "the old army is gone")
	assert_eq([herald.units.size(), herald.items.size(), herald.ap], [132, 1, 1])
	assert_eq(Leadership.of(core.content, herald), 140)
	assert_eq(_here().size(), 1)
	# Alone they cannot go: the herald cannot lead 130.
	assert_false(core.submit(TransferUnitsCommand.create(0, herald.id, TransferUnitsCommand.LEAVE, [chief] as Array[int])).ok)
	var going: Array[int] = _ids(herald, "dawn_archer")
	going.append(chief)
	assert_true(core.submit(TransferUnitsCommand.create(0, herald.id, TransferUnitsCommand.LEAVE, going)).ok)
	var own: ArmyState = _here()[1]
	assert_eq([own.leader_id, own.units.size(), own.leaderless(), own.items.size(), own.ap], [chief, 51, false, 1, 1])
	assert_eq([herald.units.size(), herald.items.size()], [81, 0])
	assert_true(core.submit(MoveCommand.create(0, own.id, WorldPos.at(0, Vector2i(2, 1)))).ok, "they move by themselves")


func test_commanders_who_leave_share_the_troops_and_the_rest_stays_leaderless() -> void:
	var army: ArmyState = _army({"dawn_herald": 1, "captain": 1, "court_mage": 1, "dawn_spearman": 100})
	var going: Array[int] = _ids(army)
	going.erase(army.leader_id)
	assert_true(core.submit(TransferUnitsCommand.create(0, army.id, TransferUnitsCommand.LEAVE, going)).ok)
	var sizes: Dictionary[String, int] = {}
	for found: ArmyState in _here():
		sizes["none" if found.leaderless() else found.commander().def_id] = found.units.size()
	assert_eq(sizes, {"dawn_herald": 1, "captain": 61, "court_mage": 31, "none": 10} as Dictionary[String, int], "the best leader first")


func test_a_builder_joins_nobody_but_gets_out_of_an_army() -> void:
	var herald: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 2})
	var builder: ArmyState = _army({"builder": 1})
	assert_false(core.submit(TransferUnitsCommand.create(0, builder.id, herald.id, _ids(builder))).ok)
	var mixed: ArmyState = _army({"captain": 1, "builder": 1, "dawn_spearman": 3})
	var going: Array[int] = _ids(mixed)
	going.erase(mixed.leader_id)
	assert_true(core.submit(TransferUnitsCommand.create(0, mixed.id, TransferUnitsCommand.LEAVE, going)).ok)
	for found: ArmyState in _here():
		if found.has_unit(going[0]):
			assert_eq([found.units.size(), Builders.leads(core.content, found)], [1, true], "alone, the soldiers stay behind")


func test_a_serving_commander_takes_over_when_the_leader_dies_of_a_danger() -> void:
	var army: ArmyState = _army({"dawn_herald": 1, "captain": 1, "dawn_spearman": 5})
	var events: Array[GameEvent] = []
	Perils._hurt(core.content, core.state, army, {army.leader_id: 9999} as Dictionary[int, int], {}, events)
	assert_false(army.leaderless())
	assert_eq(army.commander().def_id, "captain")


func test_a_save_with_commanders_stuck_among_leaderless_troops_is_repaired() -> void:
	var real: GameCore = TestFixtures.new_core(77)
	var stuck: ArmyState = TestFixtures.add_army(real, 0, real.state.armies_of(0)[0].pos.cell, {"dawn_swordsman": 2, "court_mage": 1, "captain": 1})
	stuck.leader_id = 0
	var plain: ArmyState = TestFixtures.add_army(real, 0, stuck.pos.cell, {"dawn_swordsman": 2})
	plain.leader_id = 0
	assert_true(stuck.leaderless())
	var loaded: GameCore = GameCore.from_save_dict(real.content, real.to_save_dict())
	assert_eq(loaded.state.get_army(stuck.id).commander().def_id, "captain", "the one with the most leadership leads")
	assert_false(loaded.state.get_army(stuck.id).leaderless())
	assert_true(loaded.state.get_army(plain.id).leaderless(), "troops alone stay as they are")
	assert_eq(loaded.state.armies.size(), real.state.armies.size())
	assert_true(real.state.get_army(stuck.id).leaderless(), "the running game was not touched by saving")


func test_who_goes_when_units_are_picked() -> void:
	var army: ArmyState = _army({"dawn_herald": 1, "captain": 1, "dawn_spearman": 3})
	var picked: Dictionary[int, bool] = {army.leader_id: true, _ids(army, "captain")[0]: true}
	assert_eq(TroopSwap.movers(army, picked, false).size(), 1, "the leader stays with the soldiers not chosen")
	assert_eq(TroopSwap.movers(army, picked, true).size(), 1)
	for unit_id: int in _ids(army):
		picked[unit_id] = true
	assert_eq(TroopSwap.movers(army, picked, false).size(), 5, "all of it joins")
	assert_eq(TroopSwap.movers(army, picked, true).size(), 4, "left on the tile, the leader stays")

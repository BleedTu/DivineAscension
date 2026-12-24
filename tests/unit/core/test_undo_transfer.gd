extends GutTest
## Taking back units moved between armies ([UndoTransferCommand], [Swaps]): everybody is where they were, with the same movement
## and items, but only until one of the armies does something else.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppp", "pppppp", "pppppp"]))
	core.state.players[0].is_ai = false


func _army(units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(core, 0, Vector2i(1, 1), units)


func _ids(army: ArmyState, def_id: String = "") -> Array[int]:
	var found: Array[int] = []
	for unit: UnitState in army.units:
		if def_id.is_empty() or unit.def_id == def_id:
			found.append(unit.id)
	return found


## The armies on the tile as saved, by id.
func _saved() -> Dictionary[int, String]:
	var found: Dictionary[int, String] = {}
	for army: ArmyState in core.state.armies_at(WorldPos.at(0, Vector2i(1, 1))):
		found[army.id] = JSON.stringify(army.to_dict())
	return found


func _transfer(from: ArmyState, to: int, ids: Array[int]) -> void:
	assert_true(core.submit(TransferUnitsCommand.create(0, from.id, to, ids)).ok)


func _undo() -> bool:
	return core.submit(UndoTransferCommand.create(0)).ok


func test_units_go_back_with_their_places_items_and_movement() -> void:
	var herald: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 5})
	var captain: ArmyState = _army({"captain": 1, "dawn_archer": 4})
	Items.give(core.content, core.state, captain, "iron_helm")
	captain.items[0].bearer = captain.units[1].id
	captain.units[1].spot = Vector2i(2, 3)
	captain.ap = 1
	var before: Dictionary[int, String] = _saved()
	_transfer(captain, herald.id, _ids(captain, "dawn_archer"))
	assert_eq(herald.ap, 1)
	assert_ne(_saved(), before)
	assert_true(_undo())
	assert_eq(_saved(), before, "exactly as before")
	assert_false(_undo(), "nothing more to take back")


func test_a_whole_army_that_joined_is_there_again() -> void:
	var herald: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 5})
	var captain: ArmyState = _army({"captain": 1, "dawn_archer": 4})
	captain.shape = ArmyState.SHAPE_WEDGE
	Items.give(core.content, core.state, captain, "iron_helm")
	var before: Dictionary[int, String] = _saved()
	var gone: int = captain.id
	_transfer(captain, herald.id, _ids(captain))
	assert_null(core.state.get_army(gone))
	assert_true(_undo())
	assert_eq(_saved(), before)
	assert_true(core.submit(MoveCommand.create(0, gone, WorldPos.at(0, Vector2i(2, 1)))).ok, "and moves as ever")


func test_several_changes_are_taken_back_one_by_one() -> void:
	var army: ArmyState = _army({"dawn_herald": 1, "captain": 1, "dawn_spearman": 30})
	var states: Array[Dictionary] = [_saved()]
	_transfer(army, TransferUnitsCommand.LEAVE, _ids(army, "dawn_spearman").slice(0, 3))
	states.append(_saved())
	_transfer(army, TransferUnitsCommand.LEAVE, _ids(army, "captain") + _ids(army, "dawn_spearman").slice(0, 10))
	states.append(_saved())
	_transfer(army, TransferUnitsCommand.LEAVE, _ids(army, "dawn_spearman"))
	for back: int in [2, 1, 0]:
		assert_true(_undo())
		assert_eq(_saved(), states[back], "step %d" % back)


func test_orders_and_formation_given_since_then_stay() -> void:
	var herald: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 5})
	var captain: ArmyState = _army({"captain": 1, "dawn_archer": 4})
	_transfer(captain, herald.id, _ids(captain, "dawn_archer"))
	assert_true(core.submit(SetBattleOrderCommand.create(0, herald.id, ArmyState.ORDER_HOLD, "")).ok)
	assert_true(core.submit(ArrangeArmyCommand.create(0, herald.id, ArmyState.SHAPE_TURTLE)).ok)
	assert_true(_undo())
	assert_eq([herald.units.size(), captain.units.size(), herald.battle_order, herald.shape], [6, 5, ArmyState.ORDER_HOLD, ArmyState.SHAPE_TURTLE])


func test_too_late_once_an_army_did_something_else() -> void:
	var herald: ArmyState = _army({"dawn_herald": 1, "dawn_spearman": 5})
	var captain: ArmyState = _army({"captain": 1, "dawn_archer": 4})
	_transfer(captain, herald.id, _ids(captain, "dawn_archer"))
	assert_true(core.submit(MoveCommand.create(0, herald.id, WorldPos.at(0, Vector2i(2, 1)))).ok)
	var result: CommandResult = core.submit(UndoTransferCommand.create(0))
	assert_false(result.ok)
	assert_string_contains(result.reason, "Too late")
	assert_eq(herald.units.size(), 10)


func test_a_game_with_undone_changes_replays_exactly() -> void:
	var real: GameCore = TestFixtures.new_core(77)
	real.content.debug_tools = true
	var hero: ArmyState = real.state.armies_of(0)[0]
	var cheat: DebugCommand = DebugCommand.create(0, "add_units")
	cheat.army_id = hero.id
	cheat.def_id = "captain"
	assert_true(real.submit(cheat).ok)
	var captain: ArmyState = null
	for army: ArmyState in real.state.armies_of(0):
		captain = army if army.commander().def_id == "captain" else captain
	assert_true(real.submit(TransferUnitsCommand.create(0, captain.id, hero.id, _ids(captain))).ok)
	assert_true(real.submit(UndoTransferCommand.create(0)).ok)
	assert_true(real.submit(TransferUnitsCommand.create(0, hero.id, captain.id, [hero.units[1].id] as Array[int])).ok)
	real.submit(EndTurnCommand.create(0))
	var again: GameCore = GameCore.replay(real.content, real.setup, real.command_log)
	assert_not_null(again)
	assert_eq(again.state.checksum(), real.state.checksum())
	assert_eq(GameCore.from_save_dict(real.content, real.to_save_dict()).state.checksum(), real.state.checksum())

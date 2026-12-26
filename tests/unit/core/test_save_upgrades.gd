extends GutTest
## Saves from older versions of the game load ([SaveUpgrades]): each kept old save in tests/saves/ is brought up
## to date and the game goes on from it.

const V1_ORDERS: String = "res://tests/saves/v1_battle_orders.json"


func _old_save(path: String) -> Dictionary:
	var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "the old save is readable")
	return parsed if parsed is Dictionary else {}


func test_a_version_1_save_with_numbered_battle_orders_loads() -> void:
	var data: Dictionary = _old_save(V1_ORDERS)
	assert_eq(SaveUpgrades.version_of(data), 1, "written before saves were counted")
	assert_eq(GameCore.save_problem(data), "")
	var core: GameCore = GameCore.from_save_dict(TestFixtures.content(), data)
	assert_not_null(core, "it loads")
	if core == null:
		return
	var army: ArmyState = core.state.get_army(2)
	assert_eq([army.battle_order, army.battle_focus], [ArmyState.ORDER_HOLD, ""], "hold stays hold; the target is gone")
	var order: SetBattleOrderCommand = null
	for command: Command in core.command_log:
		if command is SetBattleOrderCommand:
			order = command
	assert_not_null(order, "the order is still in the command log")
	if order != null:
		assert_eq([order.order, order.focus], [ArmyState.ORDER_HOLD, ""])
	# The game goes on, and saves as the current version.
	assert_true(core.submit(EndTurnCommand.create(core.state.current().id)).ok, "play continues")
	var saved: Dictionary = DictRead.parse_json(JSON.stringify(core.to_save_dict()))
	assert_eq(SaveUpgrades.version_of(saved), SaveUpgrades.CURRENT)
	var again: GameCore = GameCore.from_save_dict(TestFixtures.content(), saved)
	assert_eq(again.state.checksum(), core.state.checksum(), "and loads again unchanged")


func test_an_old_save_trades_the_old_powers_for_the_new_resources() -> void:
	var core: GameCore = GameCore.from_save_dict(TestFixtures.content(), _old_save(V1_ORDERS))
	assert_eq(core.state.players[0].resources, {"gold": 116, "iron": 16, "food": 0, "wood": 0, "stone": 0,
		"red_gems": 0, "green_gems": 0, "blue_gems": 0, "white_gems": 6} as Dictionary[String, int], "32 radiance became 6 white gems")
	assert_eq(core.state.players[1].resources["blue_gems"], 6, "32 umbra became 6 blue gems")
	assert_false(core.state.players[1].resources.has("umbra"))
	assert_false(core.state.players[1].resources.has("divinity"))


func test_the_original_save_is_left_as_it_was() -> void:
	var data: Dictionary = _old_save(V1_ORDERS)
	var before: String = JSON.stringify(data)
	SaveUpgrades.upgrade(data)
	assert_eq(JSON.stringify(data), before)


func test_a_current_save_passes_through_unchanged() -> void:
	var core: GameCore = TestFixtures.new_core(5)
	TestFixtures.play_random_months(core, 2, GameRng.from_seed(6))
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.to_save_dict()))
	assert_eq(SaveUpgrades.upgrade(data), data)


func test_a_version_4_save_wrote_every_unit_by_itself() -> void:
	var core: GameCore = TestFixtures.new_core(7)
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.to_save_dict()))
	data["version"] = 4
	var single: int = 0
	for army: Dictionary in DictRead.get_dict_array(DictRead.get_dict(data, "state"), "armies"):
		var units: Array[Dictionary] = []
		for entry: Dictionary in DictRead.get_dict_array(army, "units"):
			for index: int in DictRead.get_int(entry, "n", 1):
				var unit: Dictionary = entry.duplicate()
				unit.erase("n")
				unit["id"] = DictRead.get_int(entry, "id") + index
				units.append(unit)
		army["units"] = units
		single += units.size()
	var loaded: GameCore = GameCore.from_save_dict(TestFixtures.content(), data)
	assert_eq(loaded.state.checksum(), core.state.checksum())
	assert_gt(single, loaded.state.armies.size(), "there were several in some armies")


func test_saves_this_game_cannot_read() -> void:
	assert_eq(SaveUpgrades.version_of({"format": 7}), 0, "an unknown format")
	assert_string_contains(GameCore.save_problem({"format": 7}), "not a save")
	assert_string_contains(GameCore.save_problem({"version": SaveUpgrades.CURRENT + 1}), "newer version")

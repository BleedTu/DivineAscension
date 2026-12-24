extends GutTest
## The number keys of commanders on a tile ([Hotkeys]): defaults, giving another number, groups, and armies from two tiles that meet.

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppp", "pppppp", "pppppp"]))


func _army(unit: String = "captain") -> ArmyState:
	return TestFixtures.add_army(core, 0, Vector2i(1, 1), {unit: 1} as Dictionary[String, int])


func _here() -> Array[ArmyState]:
	return core.state.armies_at(WorldPos.at(0, Vector2i(1, 1)))


## The numbers in the order of [param armies].
func _numbers(armies: Array[ArmyState]) -> Array[int]:
	var by_id: Dictionary[int, int] = Hotkeys.numbers(core.content, _here())
	var found: Array[int] = []
	for army: ArmyState in armies:
		found.append(by_id[army.id] if by_id.has(army.id) else -1)
	return found


func _give(army: ArmyState, number: int, together: bool = false) -> void:
	var highest: int = 0
	for other: ArmyState in core.state.armies_of(0, true):
		highest = maxi(highest, other.group)
	assert_true(core.submit(SetHotkeysCommand.create(0, Hotkeys.assigned(core.content, _here(), army.id, number, together, highest + 1))).ok)


func _ids(armies: Array[ArmyState]) -> Array[int]:
	var found: Array[int] = []
	for army: ArmyState in armies:
		found.append(army.id)
	return found


func test_everyone_has_a_number_by_themselves() -> void:
	var builder: ArmyState = _army("builder")
	var a: ArmyState = _army()
	var band: ArmyState = _army("dawn_spearman")
	band.leader_id = 0
	var b: ArmyState = _army("court_mage")
	assert_eq(_numbers([a, b, builder, band]), [1, 2, 3, -1] as Array[int], "the oldest first, builders last, troops alone none")
	assert_eq(_ids(Hotkeys.sorted(core.content, _here())), _ids([a, b, builder, band]))
	for _i: int in 8:
		_army()
	assert_eq(_numbers([a, b, builder]), [1, 2, 0] as Array[int], "nine numbers, no more")


func test_a_number_given_is_swapped_and_orders_the_cards() -> void:
	var a: ArmyState = _army()
	var b: ArmyState = _army()
	var c: ArmyState = _army()
	_give(c, 1)
	assert_eq(_numbers([a, b, c]), [3, 2, 1] as Array[int], "whoever had it takes the old one")
	assert_eq(_ids(Hotkeys.sorted(core.content, _here())), _ids([c, b, a]))
	_give(b, 7)
	assert_eq(_numbers([a, b, c]), [3, 7, 1] as Array[int], "the others keep theirs")
	assert_eq(_numbers([a, b, c, _army()]), [3, 7, 1, 2] as Array[int], "a new one gets the next free one")


func test_groups_share_a_number() -> void:
	var a: ArmyState = _army()
	var b: ArmyState = _army()
	var c: ArmyState = _army()
	var d: ArmyState = _army()
	_give(c, 1, true)
	assert_eq(_numbers([a, b, c, d]), [1, 2, 1, 4] as Array[int])
	assert_gt(a.group, 0)
	assert_eq(a.group, c.group)
	assert_eq(_ids(Hotkeys.sorted(core.content, _here())), _ids([a, c, b, d]), "side by side")
	_give(d, 2, true)
	assert_ne(b.group, a.group, "another group")
	_give(b, 1)
	assert_eq(_numbers([a, b, c, d]), [3, 1, 3, 2] as Array[int], "the group moves together, as 2 is still used")
	_give(a, 5)
	assert_eq([_numbers([a, b, c, d]), a.group], [[5, 1, 3, 2] as Array[int], 0], "and one leaves it with a number of their own")
	_give(a, 6, true)
	assert_eq(_numbers([a])[0], 6, "nobody there: just that number")


func test_armies_from_two_tiles_with_the_same_number_are_no_group() -> void:
	var a: ArmyState = _army()
	var b: ArmyState = _army()
	a.hotkey = 1
	b.hotkey = 1
	assert_eq(_numbers([a, b]), [1, 2] as Array[int], "the older one keeps it")
	b.group = 4
	a.group = 4
	assert_eq(_numbers([a, b]), [1, 1] as Array[int], "a group that meets again")


func test_numbers_are_saved_and_checked() -> void:
	var a: ArmyState = _army()
	var b: ArmyState = _army()
	_give(b, 1, true)
	var again: ArmyState = ArmyState.from_dict(b.to_dict())
	assert_eq([again.hotkey, again.group], [1, b.group])
	var command: Command = CommandCodec.from_dict(core.command_log[-1].to_dict())
	assert_eq((command as SetHotkeysCommand).army_ids, [a.id, b.id] as Array[int])
	assert_false(core.submit(SetHotkeysCommand.create(0, {a.id: Vector2i(10, 0)} as Dictionary[int, Vector2i])).ok)
	var foreign: ArmyState = TestFixtures.add_army(core, 1, Vector2i(3, 1), {"captain": 1})
	assert_false(core.submit(SetHotkeysCommand.create(0, {foreign.id: Vector2i(1, 0)} as Dictionary[int, Vector2i])).ok)
	assert_eq(Hotkeys.assigned(core.content, [], a.id, 1, false, 1), {} as Dictionary[int, Vector2i])


func test_letters_count_as_printed_on_the_key() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_Y
	key.keycode = KEY_Z
	assert_eq(ArmyBar.letter_of(key), KEY_Z, "Z on a German keyboard is where Y is on an American one")
	key.physical_keycode = KEY_Z
	key.keycode = KEY_UNKNOWN
	assert_eq(ArmyBar.letter_of(key), KEY_Z)
	assert_eq([ArmyBar._number_key(KEY_1), ArmyBar._number_key(KEY_KP_9), ArmyBar._number_key(KEY_0), ArmyBar._number_key(KEY_A)], [1, 9, 0, 0])

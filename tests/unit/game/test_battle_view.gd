extends GutTest
## Looking around on the battle screen: zooming out never shifts the field sideways, and it stays between the bars at the top and
## bottom.

const BOTTOM: float = 67.0

var replay: BattleReplay
var screen: Vector2


func before_each() -> void:
	replay = BattleReplay.new()
	add_child_autofree(replay)
	replay._field_size = Vector2i(56, 24)
	screen = replay.get_viewport_rect().size


func _middle() -> float:
	return replay._origin.x + replay._field_size.x * replay._cell * 0.5


func test_zooming_out_keeps_the_field_centred() -> void:
	for below: float in [0.0, BOTTOM] as Array[float]:
		replay.bottom = below
		replay.look_at_middle(60.0)
		var fitted: int = 0
		for _step: int in 40:
			replay._zoom_at(screen * Vector2(0.7, 0.4), 1.0 / 1.15)
			if replay._field_size.x * replay._cell <= screen.x:
				fitted += 1
				assert_almost_eq(_middle(), screen.x * 0.5, 0.01, "bottom bar %s, %.1f px a square" % [below, replay._cell])
		assert_gt(fitted, 5, "small enough to fit in the end")


## A battle of an oracle, whose cast is long, against [param foes] militia, on the screen.
func _show_oracle(foes: int) -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var attackers: Array[ArmyState] = [TestFixtures.add_army(core, 0, Vector2i(0, 0), {"silent_oracle": 1})]
	var defenders: Array[ArmyState] = [TestFixtures.add_army(core, 1, Vector2i(1, 0), {"militia": foes})]
	replay.show_battle(Battle.fight(core.content, GameRng.from_seed(5), attackers, defenders, Battle.Setting.of("plains", "")).to_dict())


func test_those_called_in_the_battle_are_drawn() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var attackers: Array[ArmyState] = [TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dream_herald_3": 1})]
	var defenders: Array[ArmyState] = [TestFixtures.add_army(core, 1, Vector2i(1, 0), {"militia": 8})]
	replay.show_battle(Battle.fight(core.content, GameRng.from_seed(5), attackers, defenders, Battle.Setting.of("plains", "")).to_dict())
	replay.freeze_at(2)
	replay._clock += 10.0
	replay._make_snapshot()
	replay._place_units(1.0, Rect2(Vector2(-100000, -100000), Vector2(200000, 200000)))
	assert_gt(replay._snap_units.size(), 9, "somebody was called")
	var slots: Array = Array(replay._by_depth(1.0))
	slots.sort()
	assert_eq(slots, range(replay._snap_units.size()), "each of them once")


## Every unit's health and whether it is dead, as the replay has it.
func _left() -> Dictionary[int, Array]:
	var left: Dictionary[int, Array] = {}
	for unit_id: int in replay._units:
		left[unit_id] = [replay._units[unit_id]["hp"], replay._units[unit_id]["dead"]]
	return left


func test_the_fight_waits_for_a_long_cast_and_ends_the_same() -> void:
	_show_oracle(8)
	replay._skip()
	var skipped: Dictionary[int, Array] = _left()
	replay._restart()
	var longest: float = 0.0
	var waited: bool = false
	for _step: int in 6000:
		replay._process(0.05)
		if replay._phase == "done":
			break
		if replay._phase == "fight":
			longest = maxf(longest, replay._timer)
			waited = waited or not replay._pending.is_empty()
	assert_eq(replay._phase, "done")
	assert_between(longest, 2.0, 3.0, "time for the whole cast")
	assert_true(waited, "its blow does not count before it lands")
	assert_eq(_left(), skipped, "the same end as when skipped")
	# Zoomed far out, where it cannot be seen, nothing waits.
	replay._restart()
	replay._cell = BattleReplay.FAR_CELL - 1.0
	for _step: int in 60:
		replay._process(0.05)
		assert_lt(replay._timer, BattleReplay.FIGHT_SECONDS + 0.01)


func test_young_that_hatch_join_the_field_and_a_skipped_battle_ends_the_same() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var attackers: Array[ArmyState] = [TestFixtures.add_army(core, 0, Vector2i(0, 0), {"carapace_broodmother": 1, "carapace_spitter": 2, "carapace_impaler": 2})]
	var defenders: Array[ArmyState] = [TestFixtures.add_army(core, 1, Vector2i(1, 0), {"militia": 16})]
	var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(5), attackers, defenders, Battle.Setting.of("plains", ""))
	replay.show_battle(report.to_dict())
	assert_eq(replay._units.size(), 21)
	replay._cell = 40.0
	var flew: bool = false
	for _step: int in 6000:
		replay._process(0.03)
		flew = flew or not replay._effects.is_empty()
		if replay._phase == "done":
			break
	assert_eq(replay._phase, "done")
	assert_true(flew, "harpoons and acid fly")
	assert_gt(replay._units.size(), 21, "the young are on the field")
	var played: Dictionary[int, Array] = _left()
	var fallen: int = 0
	for unit_id: int in played:
		fallen += 1 if unit_id < Battle.HATCHED and replay._units[unit_id]["dead"] else 0
	assert_eq(fallen, report.dead.size())
	replay.show_battle(report.to_dict())
	replay._skip()
	assert_eq(_left(), played)
	assert_true(replay._effects.is_empty(), "nothing is left in the air")
	for unit_id: int in replay._units:
		var unit: Dictionary = replay._units[unit_id]
		if unit["dead"]:
			assert_true(replay._gone(unit), "and the dead are gone")


func test_an_octopus_looks_like_who_it_mimics() -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var attackers: Array[ArmyState] = [TestFixtures.add_army(core, 0, Vector2i(0, 0), {"mimic_octopus": 1})]
	var octopus: int = attackers[0].units[0].id
	var defenders: Array[ArmyState] = [TestFixtures.add_army(core, 1, Vector2i(1, 0), {"brute": 1, "militia": 4})]
	replay.show_battle(Battle.fight(core.content, GameRng.from_seed(5), attackers, defenders, Battle.Setting.of("plains", "")).to_dict())
	assert_eq(str(replay._units[octopus]["def"]), "mimic_octopus")
	replay._skip()
	assert_eq(str(replay._units[octopus]["def"]), "brute")


func test_the_field_stays_between_the_bars() -> void:
	replay.bottom = BOTTOM
	var seen: Rect2 = replay.open_view()
	assert_eq(seen, Rect2(0.0, BattleReplay.BAR_HEIGHT, screen.x, screen.y - BattleReplay.BAR_HEIGHT - BOTTOM))
	replay.look_at_middle(0.0)
	var tall: float = replay._field_size.y * replay._cell
	assert_almost_eq(replay._origin.y + tall * 0.5, seen.get_center().y, 0.01, "a field that fits is in the middle between them")
	assert_true(replay._origin.y >= seen.position.y - 0.01 and replay._origin.y + tall <= seen.end.y + 0.01, "nothing under a bar")
	replay.look_at_middle(60.0)
	replay._origin.y -= 5000.0
	replay._clamp_view()
	assert_almost_eq(replay._origin.y + replay._field_size.y * replay._cell, seen.end.y, 0.01, "a big one can be moved until its last row is clear of the bottom bar")


func test_the_strength_bar_is_in_the_middle_of_the_top_bar() -> void:
	replay.top_bar.for_battle(PackedStringArray(["You", "Rival"]), [Color.BLUE, Color.RED] as Array[Color])
	replay.top_bar.show_counts(40, 38)
	replay.top_bar.show_round(12, 60)
	for wide: float in [1152.0, 1280.0, 1920.0] as Array[float]:
		replay.top_bar.fit(wide)
		var strength: Rect2 = replay.top_bar.strength_rect()
		assert_almost_eq(strength.get_center().x, wide * 0.5, 0.01)
		assert_gt(strength.size.x, 300.0, "room for both names on a screen %d wide" % int(wide))
		assert_lt(strength.end.y, BattleTopBar.HEIGHT, "inside the bar")
		assert_gt(strength.position.x, replay.top_bar._left.position.x + replay.top_bar._left.size.x, "clear of the buttons on the left")
		assert_lt(strength.end.x, replay.top_bar._right.position.x, "and on the right")


func test_every_button_says_what_it_does() -> void:
	replay.top_bar.for_battle(PackedStringArray(["You", "Rival"]), [Color.BLUE, Color.RED] as Array[Color])
	var seen: int = 0
	for button: IconButton in replay.top_bar.find_children("*", "IconButton", true, false) + _formation_buttons():
		assert_ne(button.title, "", "%s has a name" % button.icon_id)
		assert_ne(button.about, "", "%s is explained" % button.title)
		if not button is FormationButton:
			assert_not_null(PlaceholderArt.texture("ui", button.icon_id), "a picture for %s" % button.icon_id)
		seen += 1
	assert_gt(seen, 16)
	for icon: String in ArmyBar.ORDER_ICONS + ArmyBar.FOCUS_ICONS + PackedStringArray(["mode_troops", "mode_positions", "undo", "army_up", "army_down", "second_line", "merge", "miss"]):
		assert_not_null(PlaceholderArt.texture("ui", icon), "a picture for %s" % icon)
	assert_eq([ArmyBar.ORDER_ICONS.size(), ArmyBar.FOCUS_ICONS.size()], [ArmyState.ORDERS.size(), ArmyState.FOCUSES.size()])


func test_the_mode_switch_slides_its_light_over() -> void:
	ModeButton._seen = -100000
	var button: ModeButton = ModeButton.of(true, true, Callable())
	add_child_autofree(button)
	button._process(0.02)
	assert_eq(ModeButton._light, 0.0, "opened: at once on the mode it is in")
	# Switched: the bar makes a new button, which goes on where the old one was.
	var switched: ModeButton = ModeButton.of(false, true, Callable())
	add_child_autofree(switched)
	button.queue_free()
	switched._process(0.02)
	assert_between(ModeButton._light, 0.05, 0.2, "on its way")
	switched._process(5.0)
	assert_lt(ModeButton._light, 0.5, "one long frame does not swallow the slide")
	for _step: int in 10:
		switched._process(0.02)
	assert_eq(ModeButton._light, 1.0, "and there after a fifth of a second")


func _formation_buttons() -> Array[Node]:
	var found: Array[Node] = []
	for shape: String in ArmyState.SHAPES:
		found.append(FormationButton.of(shape, true, Callable()))
		autofree(found[-1])
	return found


func test_banners_are_faint_until_asked_for() -> void:
	replay._army_leaders = {7: 70, 8: 80} as Dictionary[int, int]
	replay._banner_rects = [Rect2(10, 10, 50, 20), Rect2(40, 10, 50, 20)]
	replay._banner_rect_armies = PackedInt32Array([7, 8])
	assert_eq([replay._banner_at(Vector2(15, 15)), replay._banner_at(Vector2(50, 15)), replay._banner_at(Vector2(300, 15))], [7, 8, -1], "the top one")
	assert_false(replay._banner_solid(7))
	replay._banner_under = 7
	assert_true(replay._banner_solid(7), "under the mouse")
	replay._banner_under = -1
	replay.chosen = {80: true} as Dictionary[int, bool]
	assert_true(replay._banner_solid(8), "its commander is chosen")
	assert_false(replay._banner_solid(7))
	replay._picked_army = 7
	assert_true(replay._banner_solid(7), "its army is lit up")


func test_one_press_merges_two_armies() -> void:
	var one: PackedInt32Array = PackedInt32Array([1])
	var two: PackedInt32Array = PackedInt32Array([2])
	var three: PackedInt32Array = PackedInt32Array([3])
	var four: PackedInt32Array = PackedInt32Array([4])
	var none: PackedInt32Array = PackedInt32Array()
	var both: PackedInt32Array = PackedInt32Array([1, 2])
	assert_eq(ArmyBar.merged_groups([one, two], 0, false, none), [both] as Array[PackedInt32Array])
	assert_eq(ArmyBar.merged_groups([one, two], 1, false, none), [both] as Array[PackedInt32Array], "from the last one too")
	assert_eq(ArmyBar.merged_groups([one, two, three], 0, false, none), [both, three] as Array[PackedInt32Array], "with the next one")
	assert_eq(ArmyBar.merged_groups([four, three, both], 0, false, none), [three, PackedInt32Array([4, 1, 2])] as Array[PackedInt32Array],
		"others join those merged already, where those stand")
	assert_eq(ArmyBar.merged_groups([one, two, three], 1, true, none), [PackedInt32Array([1, 2, 3])] as Array[PackedInt32Array], "all of them")
	assert_eq(ArmyBar.merged_groups([one, four, two], 0, false, four), [both, four] as Array[PackedInt32Array], "a builder stays alone")
	assert_eq(ArmyBar.merged_groups([one, two, three], 0, false, none, PackedInt32Array([1, 3])), [PackedInt32Array([1, 3]), two] as Array[PackedInt32Array],
		"the commanders of a group with each other")
	assert_eq(ArmyBar.split_groups([both, three], 0), [one, two, three] as Array[PackedInt32Array])

extends GutTest
## Looking around on the battle screen: zooming out never shifts the field sideways, with or without a panel
## over it, and a small field can be moved out from under the panel.

const PANEL: float = 420.0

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
	for sides: Vector2 in [Vector2.ZERO, Vector2(0, PANEL), Vector2(PANEL, 0)]:
		replay.keep_clear(sides.x, sides.y)
		replay.look_at_middle(60.0)
		var fitted: int = 0
		for _step: int in 40:
			replay._zoom_at(screen * Vector2(0.7, 0.4), 1.0 / 1.15)
			if replay._field_size.x * replay._cell <= screen.x:
				fitted += 1
				assert_almost_eq(_middle(), screen.x * 0.5, 0.01, "panel %s, %.1f px a square" % [sides, replay._cell])
		assert_gt(fitted, 5, "small enough to fit beside the panel in the end")


## A battle of an oracle, whose cast is long, against [param foes] militia, on the screen.
func _show_oracle(foes: int) -> void:
	var core: GameCore = TestFixtures.arena(PackedStringArray(["ppp"]))
	var attackers: Array[ArmyState] = [TestFixtures.add_army(core, 0, Vector2i(0, 0), {"silent_oracle": 1})]
	var defenders: Array[ArmyState] = [TestFixtures.add_army(core, 1, Vector2i(1, 0), {"militia": foes})]
	replay.show_battle(Battle.fight(core.content, GameRng.from_seed(5), attackers, defenders, Battle.Setting.of("plains", "")).to_dict())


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


func test_a_small_field_can_be_moved_out_from_under_the_panel() -> void:
	replay.keep_clear(0.0, PANEL)
	replay.look_at_middle(0.0)
	var width: float = replay._field_size.x * replay._cell
	replay._origin.x -= 5000.0
	replay._clamp_view(true)
	assert_almost_eq(replay._origin.x + width, screen.x - PANEL, 0.01, "as far as clear of the panel")
	replay._origin.x += 5000.0
	replay._clamp_view(true)
	assert_almost_eq(_middle(), screen.x * 0.5, 0.01, "and back to the middle")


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

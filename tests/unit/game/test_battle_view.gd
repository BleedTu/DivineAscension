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

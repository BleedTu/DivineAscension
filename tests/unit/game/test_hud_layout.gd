extends GutTest
## The map screen ([HudLayout]): nothing covers anything else, with a rebellion and items, on wide and narrow screens.

var _layout: HudLayout
## The buttons in the lower left corner.
var _buttons: Control
var _bars: RebellionBars


func before_each() -> void:
	var setup: GameSetup = Game.default_setup(7, "", 64)
	setup.fog = false
	Game.start_new_game(setup)
	var state: GameState = Game.core.state
	var home: WorldPos = state.get_site(state.players[0].home_site).pos
	var place: Vector2i = Vector2i(0, state.worlds[0].regions.region_at(home.cell))
	state.worlds[0].regions.list[place.y].moods[ClassesDef.COMMONERS] = Classes.fresh(Game.content, "", ClassesDef.COMMONERS)
	Rebellions.break_out(Game.content, state, 0, ClassesDef.COMMONERS, place)
	_layout = HudLayout.new()
	_layout.root = Control.new()
	add_child_autofree(_layout.root)
	_layout.root.size = Vector2(1388, 720)
	_bars = RebellionBars.new()
	_layout.rebellion = _bars
	_layout.inspector = TileBar.new()
	_layout.items = _box(Vector2(360, 60))
	_layout.goals = Label.new()
	_layout.help = _box(Vector2.ZERO)
	_layout.help.visible = false
	_layout.message = Label.new()
	_buttons = _box(Vector2(180, 28))
	for part: Control in [_layout.rebellion, _layout.inspector, _layout.items, _layout.goals, _layout.help, _layout.message, _buttons]:
		_layout.root.add_child(part)
	_stand(_buttons, Control.PRESET_BOTTOM_LEFT, Rect2(8, -36, 180, 28))
	_layout.message.text = "A message"
	_layout.inspector.show_tile(home, false)
	_bars.refresh()
	_layout.corner = _buttons


func after_all() -> void:
	Game.start_new_game(Game.default_setup(1, "", 64))


func _box(least: Vector2) -> Control:
	var made: Control = Control.new()
	made.custom_minimum_size = least
	return made


func _stand(what: Control, preset: Control.LayoutPreset, at: Rect2) -> void:
	what.set_anchors_preset(preset)
	what.offset_left = at.position.x
	what.offset_top = at.position.y
	what.offset_right = at.end.x
	what.offset_bottom = at.end.y


func test_nothing_covers_anything_else() -> void:
	await _check("one")
	var state: GameState = Game.core.state
	var place: Vector2i = Rebellions.against(state, 0).rebellion.place
	for class_id: String in [ClassesDef.SOLDIERS, ClassesDef.SLAVES]:
		Rebellions._begin(state, Rebellions._new_seat(Game.content, state, 0, place), 0, class_id, place)
	_bars.refresh()
	assert_eq(_bars._bars.size(), 3)
	await _check("three")


func _check(many: String) -> void:
	for wide: int in [1280, 1388, 1720]:
		_layout.root.size.x = wide
		for _frame: int in 3:
			_layout.place()
			await wait_process_frames(1)
		var parts: Dictionary[String, Control] = {"rebellion": _layout.rebellion, "inspector": _layout.inspector, "items": _layout.items,
			"message": _layout.message, "buttons": _buttons}
		for one: String in parts:
			assert_true(Rect2(Vector2.ZERO, _layout.root.size).encloses(parts[one].get_rect()), "%s, %d: %s is on the screen %s" % [many, wide, one, parts[one].get_rect()])
			for other: String in parts:
				if one < other:
					assert_false(parts[one].get_rect().intersects(parts[other].get_rect()), "%s, %d: %s and %s" % [many, wide, one, other])


func test_the_bar_of_a_rebellion_tells_in_few_words() -> void:
	var bar: RebellionBar = _bars._bars[0]
	assert_eq(bar._bar.strength, 100)
	assert_eq(bar._percent.text, "100%")
	assert_string_contains(bar.tooltip_text, "rebel against you")
	assert_lt(bar.tooltip_text.length(), 90, "a short sentence")

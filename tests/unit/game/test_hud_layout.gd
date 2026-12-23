extends GutTest
## The arrangements of the map screen ([HudLayout]): in each, nothing covers anything else, with a rebellion and items.

var _layout: HudLayout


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
	_layout.worlds = WorldBar.new()
	_layout.rebellion = RebellionBar.new()
	_layout.inspector = TileBar.new()
	_layout.items = _box(Vector2(360, 60))
	_layout.fps = _box(Vector2.ZERO)
	_layout.goals = Label.new()
	_layout.help = _box(Vector2.ZERO)
	_layout.help.visible = false
	_layout.buttons = _box(Vector2(180, 28))
	_layout.legend = _box(Vector2(210, 80))
	_layout.message = Label.new()
	for part: Control in [_layout.worlds, _layout.rebellion, _layout.inspector, _layout.items, _layout.fps, _layout.goals, _layout.help,
			_layout.buttons, _layout.legend, _layout.message]:
		_layout.root.add_child(part)
	_layout.fps.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_layout.legend.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_stand(_layout.buttons, Control.PRESET_BOTTOM_LEFT, Rect2(8, -36, 180, 28))
	_layout.worlds.custom_minimum_size = Vector2(218, 74)
	_stand(_layout.worlds, Control.PRESET_CENTER_TOP, Rect2(-109, 44, 218, 74))
	_layout.message.text = "A message"
	_layout.inspector.show_tile(home, false)
	_layout.rebellion.refresh()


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
	for id: String in HudLayout.IDS + HudLayout.IDS:
		_layout.id = id
		for _frame: int in 3:
			_layout.place()
			await wait_process_frames(1)
		var parts: Dictionary[String, Control] = {"worlds": _layout.worlds, "rebellion": _layout.rebellion, "inspector": _layout.inspector,
			"items": _layout.items, "buttons": _layout.buttons, "legend": _layout.legend, "message": _layout.message}
		for one: String in parts:
			assert_true(Rect2(Vector2.ZERO, _layout.root.size).encloses(parts[one].get_rect()), "%s: %s is on the screen %s" % [id, one, parts[one].get_rect()])
			for other: String in parts:
				if one < other:
					assert_false(parts[one].get_rect().intersects(parts[other].get_rect()), "%s: %s and %s" % [id, one, other])


func test_the_bottom_centre_is_free_on_the_sides() -> void:
	for id: String in [HudLayout.RIGHT, HudLayout.LEFT]:
		_layout.id = id
		_layout.place()
		await wait_process_frames(1)
		_layout.place()
		for part: Control in [_layout.inspector, _layout.rebellion]:
			assert_false(part.get_rect().intersects(Rect2(594, 150, 200, 570)), id)


func test_every_shape_leads_to_the_camp_and_the_demands() -> void:
	for shape: String in [RebellionBar.UPRIGHT, RebellionBar.BADGE, RebellionBar.WIDE]:
		_layout.rebellion.arrange(shape)
		assert_eq(_layout.rebellion._bar.strength, 100, shape)
		watch_signals(_layout.rebellion)
		var button: Button = _layout.rebellion.find_children("*", "Button", true, false)[0]
		button.pressed.emit()
		assert_signal_emitted(_layout.rebellion, "window_requested", shape)
		if shape == RebellionBar.UPRIGHT:
			assert_eq(_layout.rebellion._percent.text, "100%")
			assert_string_contains(_layout.rebellion.tooltip_text, "rebel against you")
			assert_lt(_layout.rebellion.tooltip_text.length(), 90, "a short sentence")

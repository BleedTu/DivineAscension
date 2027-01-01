class_name Hud
extends CanvasLayer
## The on-screen interface: month and player bar with income and the Chaos level, turn, save and window buttons;
## the economy ([EconomyWindow]), the land and its people ([LandWindow]), one region ([RegionWindow]) and one tile
## ([TileWindow]); the worlds as planets under it ([WorldBar], right click: [WorldInfo]) and rebellions upright beside the status bar ([RebellionBars], placed by [HudLayout]); the recruit window ([RecruitWindow]); the
## ritual and item panels for a selected army, the banner for players counting months toward a win, the ways to
## win, the chronicle of events, the status bar about the focused tile or the one under the mouse ([TileBar]), the map views ([MapVision]), messages, the key help (F1, hidden at first), the new
## game dialog and the end screen; the list of your armies on the selected tile; the report of the last month
## (battles first) and battle statistics.
## Built in code so it needs no hand-made scene while everything is placeholder.

## The player asked to watch a battle (BATTLE event data).
## The player wants to see what army [param army_id] wears and carries ([EquipmentWindow]).
signal equipment_requested(army_id: int)
signal battle_view_requested(battle: Dictionary)
## The player wants to look at the troops on [param pos] that are not theirs.
signal onlook_requested(pos: WorldPos)

const MESSAGE_SECONDS: float = 3.0

## The wilds left on each world counted so far, and what they were counted for ([method wilds_line]).
var _wild: Dictionary[int, int] = {}
var _wild_key: Array = []
var map_view: MapView
var _status: Label
## The player's resources in the top bar: an icon, the stock and the monthly gain for each.
var _treasury: HBoxContainer
var _world_bar: WorldBar
var _world_info: WorldInfo
var _rebellion_bars: RebellionBars
var _rebellion_window: RebellionWindow
var _throne_window: ThroneWindow
## How many prisoners the player had when the throne window last looked: it opens by itself only for new ones.
var _prisoners: int = 0
var _tile_info: TileBar
## Where the inspector and the rebellion bar stand.
var _layout: HudLayout
## The tile under the mouse, which it tells about while none is focused ([member MapView.focused]).
var _hovered: Vector2i = Vector2i(-1, -1)
var _message: Label
var _message_time: float = 0.0
## The frame rate, bottom right (F3 shows or hides it here and on the battle screen).
var _fps: FpsLabel
var _recruit_window: RecruitWindow
var _recruit_button: Button
var _land_window: LandWindow
var _economy_window: EconomyWindow
var _economy_button: Button
var _region_window: RegionWindow
var _tile_window: TileWindow
## The key help along the bottom, and the button showing or hiding it (F1).
var _help: Label
var _help_button: Button
## Picks the map view ([MapVision], C), and what its colours mean above it; shown only in games with regions.
var _vision_button: MenuButton
## The overview map in the lower left corner, and the button on it that hides it and shows it (N).
var _overview: OverviewMap
var _overview_button: IconButton
var _legend: PanelContainer
var _legend_text: Label
var _legend_scale: TextureRect
## The colour of each building, in the view of the ground they stand on.
var _legend_keys: VBoxContainer
## The selected army's commander: buttons for its rituals, troops and stats (top right).
var commander_panel: CommanderPanel
var _chronicle: Chronicle
var _goals: GoalsPanel
var _relations: RelationsPanel
var _imperial: ImperialPanel
var _imperial_button: Button
var _goal_banner: Label
var _new_game_dialog: NewGameDialog
var end_turn_button: Button
var _end_screen: EndScreen
var _army_list: ArmyList
var _report: RoundReport
var _stats: BattleStats
## While handling the events of a month's end: the news gathered for the report.
var _collecting: bool = false
var _news: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_build()
	Game.game_started.connect(_on_game_started)
	Game.events_happened.connect(_on_events)
	Game.command_refused.connect(show_message)
	map_view.selection_changed.connect(func(army_id: int) -> void:
		# The map hears the news first and may choose another army: this interface shows it with everything else then ([method _on_events]).
		if not Game.telling:
			_on_selection_changed(army_id))
	map_view.hover_changed.connect(_on_hover)
	map_view.focus_changed.connect(func() -> void: _on_hover(_hovered))
	map_view.tile_requested.connect(_tile_window.open)
	map_view.placing_changed.connect(_on_placing)
	map_view.routes_changed.connect(func() -> void: _on_selection_changed(map_view.selected_army))
	commander_panel.move_requested.connect(func(_army: int) -> void: map_view.advance())
	# Only the world bar and the status bar change with the world shown.
	map_view.world_changed.connect(func(_world: int) -> void:
		_world_bar.refresh()
		_place_visions()
		_overview.refresh()
		_on_hover(_hovered))


func _on_game_started() -> void:
	_end_screen.visible = false
	_throne_window.close()
	_prisoners = Game.core.state.current().prisoners.size()
	_chronicle.clear()
	_refresh()
	if Game.core.state.is_over():
		_end_screen.show_result()


func _place_message() -> void:
	_layout.place_message()


## [param text] in as many lines as it takes to stay well inside the window.
func _in_lines(text: String) -> String:
	var font: Font = _message.get_theme_font("font")
	var font_size: int = _message.get_theme_font_size("font_size")
	var widest: float = get_viewport().get_visible_rect().size.x * 0.75
	var lines: PackedStringArray = PackedStringArray([""])
	for word: String in text.split(" "):
		var longer: String = word if lines[-1].is_empty() else lines[-1] + " " + word
		if font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > widest and not lines[-1].is_empty():
			lines.append(word)
		else:
			lines[-1] = longer
	return "\n".join(lines)


func show_message(text: String) -> void:
	_message.text = _in_lines(text)
	_message.visible = true
	_message_time = MESSAGE_SECONDS
	_place_message()


func _process(delta: float) -> void:
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			_message.visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_ENTER, KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			await _end_turn()
			return
		KEY_TAB:
			map_view.select_next_army()
		KEY_SPACE:
			map_view.find_own()
		KEY_PAGEUP:
			map_view.step_world(-1)
		KEY_PAGEDOWN:
			map_view.step_world(1)
		KEY_L:
			_chronicle.toggle()
		KEY_R:
			_report.reopen()
		KEY_G:
			_goals.toggle()
		KEY_O:
			_relations.toggle()
		KEY_B:
			open_recruit()
		KEY_V:
			open_land()
		KEY_K:
			open_economy()
		KEY_C:
			var visions: PackedStringArray = MapVision.ids()
			show_vision(visions[(visions.find(map_view.regions.vision) + 1) % visions.size()])
		KEY_N:
			show_overview(not UserSettings.overview_map)
		KEY_F1:
			show_controls(not _help.visible)
		KEY_P:
			if _imperial_button.visible:
				_imperial.toggle()
		KEY_Q:
			_ask_commander(commander_panel.rituals_requested, commander_panel.has_rituals_now())
		KEY_T:
			_ask_commander(commander_panel.troops_requested, true)
		KEY_I:
			if commander_panel.visible and commander_panel.has_leader_now():
				commander_panel.stats_requested.emit(commander_panel.army_id)
			elif map_view.focused != null:
				_tile_window.open(map_view.focused)
		KEY_U:
			if commander_panel.visible:
				equipment_requested.emit(commander_panel.army_id)
		KEY_M:
			_ask_commander(commander_panel.move_requested, commander_panel.has_move_now())
		KEY_E:
			_ask_commander(commander_panel.portal_requested, commander_panel.has_portal_now())
		KEY_F3:
			FpsLabel.toggle()
		KEY_F5:
			_save()
		KEY_F9:
			get_viewport().set_input_as_handled()
			await _load()
			return
		_:
			return
	get_viewport().set_input_as_handled()


func fps_shown() -> bool:
	return FpsLabel.shown


func show_fps(on: bool) -> void:
	FpsLabel.shown = on


## Passes a key press on to the commander panel's button, when the panel is shown and the button usable.
func _ask_commander(request: Signal, usable: bool) -> void:
	if commander_panel.visible and usable:
		request.emit(commander_panel.army_id)


func _build() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Tooltips are solid, to be read over other panels.
	var solid: StyleBoxFlat = StyleBoxFlat.new()
	solid.bg_color = Color(0.07, 0.07, 0.085)
	solid.border_color = Color(0.42, 0.35, 0.22)
	solid.set_border_width_all(1)
	solid.set_corner_radius_all(4)
	solid.set_content_margin_all(6)
	root.theme = Theme.new()
	root.theme.set_stylebox("panel", "TooltipPanel", solid)
	add_child(root)

	var top: PanelContainer = PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	root.add_child(top)
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	top.add_child(bar)
	_status = Label.new()
	_status.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_child(_status)
	_treasury = HBoxContainer.new()
	_treasury.add_theme_constant_override("separation", 7)
	_treasury.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_treasury)
	# Short names; each button's key is in its tooltip.
	_recruit_button = _button(Lang.t("Recruit"), open_recruit, "B")
	bar.add_child(_recruit_button)
	_economy_button = _button(Lang.t("Economy"), func() -> void: open_economy(), "K")
	bar.add_child(_economy_button)
	bar.add_child(_button(Lang.t("Relations"), func() -> void: _relations.toggle(), "O"))
	_imperial_button = _button(Lang.t("Empire"), func() -> void: _imperial.toggle(), "P")
	bar.add_child(_imperial_button)
	bar.add_child(_button(Lang.t("Report"), func() -> void: _report.reopen(), "R"))
	bar.add_child(_button(Lang.t("Goals"), func() -> void: _goals.toggle(), "G"))
	bar.add_child(_button(Lang.t("Chronicle"), func() -> void: _chronicle.toggle(), "L"))
	var game_menu: MenuButton = MenuButton.new()
	game_menu.text = Lang.t("Game")
	game_menu.flat = false
	game_menu.focus_mode = Control.FOCUS_NONE
	var items: PopupMenu = game_menu.get_popup()
	items.add_item(Lang.t("New game"), 0)
	items.add_item(Lang.t("Save (F5)"), 1)
	items.add_item(Lang.t("Load (F9)"), 2)
	items.id_pressed.connect(_on_game_menu)
	bar.add_child(game_menu)
	end_turn_button = _button(Lang.t("End turn"), _end_turn, "Enter")
	bar.add_child(end_turn_button)

	# Beneath everything else on the map screen.
	var pointers: WayPointers = WayPointers.new()
	pointers.map_view = map_view
	root.add_child(pointers)
	root.move_child(pointers, 0)
	_world_bar = WorldBar.new()
	_world_bar.map_view = map_view
	_world_bar.describe = wilds_line
	root.add_child(_world_bar)
	_rebellion_bars = RebellionBars.new()
	root.add_child(_rebellion_bars)
	_rebellion_bars.goto_requested.connect(_go_to)
	_rebellion_bars.window_requested.connect(open_rebellion)

	commander_panel = CommanderPanel.new()
	root.add_child(commander_panel)
	commander_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	commander_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	commander_panel.offset_top = 48

	_army_list = ArmyList.new()
	_army_list.map_view = map_view
	_army_list.equipment_requested.connect(func(army: int) -> void: equipment_requested.emit(army))
	root.add_child(_army_list)
	_army_list.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_army_list.offset_top = 48

	_chronicle = Chronicle.new()
	root.add_child(_chronicle)
	_chronicle.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_chronicle.offset_top = 92
	_chronicle.offset_left = 250

	_goals = GoalsPanel.new()
	root.add_child(_goals)
	_goals.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_goals.offset_top = 92
	_goals.offset_left = 700
	_relations = RelationsPanel.new()
	root.add_child(_relations)
	_relations.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_relations.offset_top = 150
	_relations.offset_left = 260
	_imperial = ImperialPanel.new()
	root.add_child(_imperial)
	_imperial.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_imperial.offset_top = 150
	_imperial.offset_left = 260

	_goal_banner = _outlined_label(17)
	_goal_banner.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	_goal_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_goal_banner)

	_tile_info = TileBar.new()
	root.add_child(_tile_info)
	_tile_info.tile_pressed.connect(func(pos: WorldPos) -> void: _tile_window.open(pos))
	_tile_info.region_pressed.connect(func(world: int, region: int) -> void: _region_window.open(world, region))
	_tile_info.economy_pressed.connect(open_economy)

	_help = _outlined_label(12)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_help.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_help.text = Lang.t("Right click: select an army, again: its troops, others' troops: look at them, a site: all about it, on the ground: drop the way or the selection   Left click: look at a tile, or draw the way there, again: go   Shift+click: select more armies   WASD / arrows / middle drag: pan\nTab: next army   Space: back to your army   N: overview map   M: move on   Q / T / U / I / E: rituals, troops, equipment, stats, through a portal   B: recruit   V: build   K: economy   R: report   G: goals   O: relations   P: Empire   C: map view   L: chronicle   PgUp / PgDn: switch world   Wheel: zoom   F3: fps")
	root.add_child(_help)
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	_help_button = _button(Lang.t("Controls (F1)"), func() -> void: show_controls(not _help.visible))
	_help_button.add_theme_font_size_override("font_size", 12)
	root.add_child(_help_button)
	_help_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_build_visions(root)
	_build_overview(root)
	show_controls(UserSettings.show_controls, false)

	_fps = FpsLabel.add_to(root, 58)

	_message = _outlined_label(20)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.visible = false
	root.add_child(_message)

	_build_layout(root)

	_stats = BattleStats.new()
	root.add_child(_stats)
	_stats.view_requested.connect(func(battle: Dictionary) -> void: battle_view_requested.emit(battle))
	_stats.goto_requested.connect(_go_to)
	_report = RoundReport.new()
	root.add_child(_report)
	_report.view_requested.connect(func(battle: Dictionary) -> void: battle_view_requested.emit(battle))
	_report.stats_requested.connect(_stats.open)
	_report.goto_requested.connect(_go_to)
	# The statistics open over the report.
	root.move_child(_stats, -1)

	_world_info = WorldInfo.new()
	_world_info.describe = wilds_line
	root.add_child(_world_info)
	_world_bar.info_requested.connect(_world_info.open)
	_rebellion_window = RebellionWindow.new()
	root.add_child(_rebellion_window)
	_rebellion_window.goto_requested.connect(_go_to)
	_throne_window = ThroneWindow.new()
	root.add_child(_throne_window)
	_recruit_window = RecruitWindow.new()
	root.add_child(_recruit_window)
	_land_window = LandWindow.new()
	root.add_child(_land_window)
	_land_window.place_requested.connect(func(army: int, building: String) -> void:
		_land_window.close()
		map_view.start_placing(army, Game.content.get_site(building)))
	_economy_window = EconomyWindow.new()
	root.add_child(_economy_window)
	_region_window = RegionWindow.new()
	root.add_child(_region_window)
	_tile_window = TileWindow.new()
	root.add_child(_tile_window)
	_economy_window.region_requested.connect(_region_window.open)
	_economy_window.judge_requested.connect(_throne_window.open)
	_region_window.tile_requested.connect(_tile_window.open)
	_region_window.goto_requested.connect(_go_to)
	_region_window.food_requested.connect(func() -> void: open_economy(EconomyWindow.FOOD))
	_tile_window.region_requested.connect(_region_window.open)
	_tile_window.goto_requested.connect(_go_to)
	_tile_window.onlook_requested.connect(onlook_requested.emit)
	_tile_window.swim_requested.connect(_choose_swim)
	_tile_window.recruit_requested.connect(func(site_id: int) -> void:
		_close_land_windows()
		_recruit_window.open(site_id, map_view.selected_army))
	commander_panel.build_requested.connect(func(_army: int) -> void: open_land())
	commander_panel.offer_requested.connect(func(army: int) -> void: Game.submit(OfferRelicCommand.create(Game.core.state.current().id, army)))

	_new_game_dialog = NewGameDialog.new()
	root.add_child(_new_game_dialog)
	_end_screen = EndScreen.new()
	root.add_child(_end_screen)
	_end_screen.new_game_requested.connect(_new_game)


## Everything [HudLayout] places, now and whenever one of them changes its size.
func _build_layout(root: Control) -> void:
	_layout = HudLayout.new()
	_layout.root = root
	_layout.rebellion = _rebellion_bars
	_layout.corner = (_overview as Control) if _overview.visible else (_vision_button as Control)
	_layout.inspector = _tile_info
	_layout.goals = _goal_banner
	_layout.help = _help
	_layout.message = _message
	root.resized.connect(_place_visions)
	for moved: Control in [root, _rebellion_bars, _tile_info]:
		moved.resized.connect(_place_soon)
	_tile_info.visibility_changed.connect(_place_soon)
	_layout.place()


## Places everything once when the next frame begins, however much changed its size until then.
func _place_soon() -> void:
	if not _layout.placing and is_inside_tree() and not get_tree().process_frame.is_connected(_layout.place):
		get_tree().process_frame.connect(_layout.place, CONNECT_ONE_SHOT)


## The map view button and its legend, bottom left.
func _build_overview(root: Control) -> void:
	_overview = OverviewMap.new()
	_overview.map_view = map_view
	_overview.visible = UserSettings.overview_map
	root.add_child(_overview)
	_overview.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_overview_button = IconButton.make("overview_map", 26.0, func() -> void: show_overview(not UserSettings.overview_map))
	_overview_button.explain(Lang.t("Overview map"), Lang.t("The whole world, as far as you know it. Click in it to look there. Gold: your armies, the others: your sites."), "N")
	_overview_button.lit = UserSettings.overview_map
	root.add_child(_overview_button)
	_overview_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)


## Shows or hides the overview map, now and ([param remember]) in later games.
func show_overview(on: bool, remember: bool = true) -> void:
	_overview.visible = on
	_overview_button.lit = on
	UserSettings.overview_map = on
	if remember:
		UserSettings.save_settings()
	_place_visions()
	_overview.refresh()
	_layout.place()


## Above the buttons in the lower left corner; its button on it, or alone in its place.
func _place_overview() -> void:
	var tiles: Vector2i = map_view.map_size_tiles() if Game.core != null else Vector2i.ONE
	var big: Vector2 = OverviewMap.size_for(get_viewport().get_visible_rect().size.y, tiles)
	var bottom: float = _help_button.offset_top - 8.0
	_overview.offset_left = 10.0
	_overview.offset_right = 10.0 + big.x
	_overview.offset_bottom = bottom
	_overview.offset_top = bottom - big.y
	_overview.queue_redraw()
	var side: float = 26.0
	_overview_button.offset_left = _overview.offset_right - side if _overview.visible else 8.0
	_overview_button.offset_right = _overview_button.offset_left + side
	_overview_button.offset_top = _overview.offset_top if _overview.visible else bottom + 2.0 - side
	_overview_button.offset_bottom = _overview_button.offset_top + side
	if _layout != null:
		_layout.corner = (_overview as Control) if _overview.visible else (_vision_button as Control)


func _build_visions(root: Control) -> void:
	_vision_button = MenuButton.new()
	_vision_button.flat = false
	_vision_button.focus_mode = Control.FOCUS_NONE
	_vision_button.add_theme_font_size_override("font_size", 12)
	_vision_button.tooltip_text = Lang.t("Shows data on the map, such as who controls which region. C: the next view")
	var choices: PopupMenu = _vision_button.get_popup()
	for id: String in MapVision.ids():
		choices.add_radio_check_item(MapVision.name_of(id))
	choices.index_pressed.connect(func(index: int) -> void: show_vision(MapVision.ids()[index]))
	root.add_child(_vision_button)
	_vision_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_vision_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_legend = PanelContainer.new()
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.06, 0.72)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	_legend.add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend.add_child(column)
	_legend_text = Label.new()
	_legend_text.add_theme_font_size_override("font_size", 12)
	_legend_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend_text.custom_minimum_size = Vector2(210, 0)
	column.add_child(_legend_text)
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array(range(MapVision.HEAT.size()).map(func(step: int) -> float: return step / (MapVision.HEAT.size() - 1.0)))
	ramp.colors = MapVision.HEAT
	var scale_art: GradientTexture2D = GradientTexture2D.new()
	scale_art.gradient = ramp
	scale_art.height = 10
	_legend_scale = TextureRect.new()
	_legend_scale.texture = scale_art
	_legend_scale.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_legend_scale.custom_minimum_size = Vector2(210, 10)
	column.add_child(_legend_scale)
	_legend_keys = VBoxContainer.new()
	_legend_keys.add_theme_constant_override("separation", 1)
	column.add_child(_legend_keys)
	root.add_child(_legend)
	_legend.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_show_vision_choice()


## The map view's name on its button, its mark in the menu and its legend.
func _show_vision_choice() -> void:
	var chosen: String = map_view.regions.vision if map_view.regions != null else MapVision.LAND
	_vision_button.text = Lang.t("Map view (C): %s") % MapVision.name_of(chosen)
	for index: int in MapVision.ids().size():
		_vision_button.get_popup().set_item_checked(index, MapVision.ids()[index] == chosen)
	_legend_text.text = MapVision.legend_of(chosen)
	_legend_scale.visible = chosen == MapVision.MINE
	for old: Node in _legend_keys.get_children():
		_legend_keys.remove_child(old)
		old.queue_free()
	if chosen == MapVision.GROUND:
		var kinds: Dictionary[String, Color] = MapVision.building_colors()
		for id: String in kinds:
			var key: HBoxContainer = HBoxContainer.new()
			var patch: ColorRect = ColorRect.new()
			patch.color = kinds[id]
			patch.custom_minimum_size = Vector2(14, 14)
			patch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			key.add_child(patch)
			key.add_child(Parchment.label(Game.content.get_site(id).name, Color(0.95, 0.92, 0.85), 12))
			_legend_keys.add_child(key)
	_legend.visible = _vision_button.visible and chosen != MapVision.LAND
	_place_visions()


## Beside the key help's button; the legend above.
func _place_visions() -> void:
	_vision_button.offset_left = _help_button.offset_left + _help_button.get_combined_minimum_size().x + 6.0
	_vision_button.offset_right = _vision_button.offset_left + _vision_button.get_combined_minimum_size().x
	_vision_button.offset_top = _help_button.offset_top
	_vision_button.offset_bottom = _help_button.offset_bottom
	_legend.reset_size()
	_legend.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	var height: float = _legend.size.y
	if _overview_button != null:
		_place_overview()
	_legend.offset_bottom = (_overview_button.offset_top if _overview_button != null else _help_button.offset_top) - 6.0
	_legend.offset_top = _legend.offset_bottom - height


## The Game menu in the top bar: 0 new game, 1 save, 2 load.
func _on_game_menu(id: int) -> void:
	if id == 0:
		_new_game()
	elif id == 1:
		_save()
	elif id == 2:
		await _load()


func _outlined_label(font_size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## One resource in the top bar: its icon, the stock, and under it, small, the monthly gain. [param missed]: what your
## sites make that does not reach you, [param tapped]: what you get from others' sites ([RegionControl]), [param used]:
## what is eaten or goes into upkeep ([Provision]).
func _stock(resource_id: String, amount: int, made: int, missed: int, tapped: int, used: int) -> HBoxContainer:
	var gain: int = made - used
	var cell: HBoxContainer = HBoxContainer.new()
	cell.add_theme_constant_override("separation", 2)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.tooltip_text = Lang.t("%s: %d, %+d each month") % [Economy.resource_name(resource_id).capitalize(), amount, gain] \
		+ "\n" + Game.content.resources[resource_id].description
	if used > 0:
		var spent: String = Lang.t("%d made, %d used for the upkeep of your buildings.")
		if resource_id == "food":
			spent = Lang.t("%d made, %d eaten by your people and soldiers.")
		elif resource_id == Classes.GOLD:
			spent = Lang.t("%d comes in, %d goes to your soldiers as wages.")
		cell.tooltip_text += "\n" + spent % [made, used]
	if missed > 0:
		cell.tooltip_text += "\n" + Lang.t("Your sites make %d more each month that does not reach you: your control there is too weak.") % missed
	if tapped > 0:
		cell.tooltip_text += "\n" + Lang.t("%d of it comes from other players' sites, through your control there.") % tapped
	var icon: ResourceIcon = ResourceIcon.make(resource_id, 20.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.tooltip_text = cell.tooltip_text
	cell.add_child(icon)
	var numbers: VBoxContainer = VBoxContainer.new()
	numbers.add_theme_constant_override("separation", -7)
	numbers.alignment = BoxContainer.ALIGNMENT_CENTER
	numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for line: int in 2:
		var number: Label = Label.new()
		number.text = "%d" % amount if line == 0 else "%+d" % gain
		number.add_theme_font_size_override("font_size", 14 if line == 0 else 10)
		if line == 1:
			number.add_theme_color_override("font_color", Color(0.6, 0.85, 0.55) if gain > 0 else (Color(0.95, 0.5, 0.45) if gain < 0 else Color(0.6, 0.6, 0.58)))
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		numbers.add_child(number)
	cell.add_child(numbers)
	return cell


## All captives of the player of a cult, behind the resources; the tooltip tells where they are.
func _captives(player: PlayerState) -> HBoxContainer:
	var places: Dictionary[String, int] = Cult.whereabouts(Game.content, Game.core.state, player.id)
	var all: int = places["held"] + places["working"] + places["dragged"]
	var cell: HBoxContainer = HBoxContainer.new()
	cell.add_theme_constant_override("separation", 2)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.tooltip_text = Lang.t("Captives: %d") % all
	if places["held"] > 0:
		cell.tooltip_text += "\n" + Lang.t("In docks and pens: %d") % places["held"]
	if places["working"] > 0:
		cell.tooltip_text += "\n" + Lang.t("In other buildings: %d") % places["working"]
	if places["dragged"] > 0:
		cell.tooltip_text += "\n" + Lang.t("With your armies: %d") % places["dragged"]
	cell.add_child(TileBar.icon("slave", 20.0))
	var number: Label = Label.new()
	number.text = "%d" % all
	number.add_theme_font_size_override("font_size", 14)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(number)
	return cell


func _button(text: String, action: Callable, key: String = "") -> Button:
	var button: Button = Button.new()
	button.text = text
	if not key.is_empty():
		button.tooltip_text = Lang.t("Key: %s") % key
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button


func _refresh() -> void:
	if Game.core == null:
		return
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var month: ContentDB.Month = Game.content.month_for_turn(state.turn)
	var faction: FactionDef = Game.content.get_faction(player.faction_id)
	var income: Dictionary[String, int] = Economy.income_of(Game.content, state, player.id)
	var missed: Dictionary[String, int] = Economy.missed_of(Game.content, state, player.id)
	var tapped: Dictionary[String, int] = Economy.tapped_of(Game.content, state, player.id)
	var used: Dictionary[String, int] = Provision.forecast(Game.content, state, player).taken
	for child: Node in _treasury.get_children():
		_treasury.remove_child(child)
		child.queue_free()
	for resource_id: String in Economy.shown_to(Game.content, player):
		_treasury.add_child(_stock(resource_id, player.resources[resource_id] if player.resources.has(resource_id) else 0,
			income[resource_id] if income.has(resource_id) else 0,
			missed[resource_id] if missed.has(resource_id) else 0, tapped[resource_id] if tapped.has(resource_id) else 0,
			used[resource_id] if used.has(resource_id) else 0))
	if Cult.of(Game.content, player) != null:
		_treasury.add_child(_captives(player))
	_vision_button.visible = state.regions
	_show_vision_choice()
	_world_bar.refresh()
	_place_visions()
	_overview.refresh()
	_rebellion_bars.refresh()
	if _rebellion_window.visible:
		_rebellion_window.refresh()
	_status.text = Lang.t("  %s, Year %d  | ") % [month.name, Game.content.year_for_turn(state.turn)]
	_refresh_goal_banner()
	_goals.refresh()
	_relations.refresh()
	_imperial_button.visible = Imperium.lord_seat(Game.content, state, player) != null
	if not _imperial_button.visible:
		_imperial.visible = false
	_imperial.selected_army = map_view.selected_army
	_imperial.refresh()
	if _imperial_button.visible:
		var rank: int = Imperium.rank_of(Game.content, state, player)
		_imperial_button.text = Lang.t("Empire: noble") if player.noble else Lang.t("Empire: rank %d, favor %d") % [rank, player.favor]
		if player.rebel:
			_imperial_button.text = Lang.t("Empire: rebel")
		elif player.owed > 0:
			_imperial_button.text = Lang.t("Empire: %d gold owed") % player.owed
		_imperial_button.tooltip_text = Imperium.rank_name(Game.content, state, player) + "\n" + Lang.t("Key: %s") % "P"
	_status.tooltip_text = Lang.t("%s, %d sites") % [faction.name if faction != null else player.faction_id, state.sites_of(player.id).size()]
	if Game.content.chaos_enabled:
		_status.tooltip_text += "\n" + Lang.t(
			"Chaos %d of %d: each month you have a %.0f%% chance of a random event, and worse events become possible as it rises.") % [
			state.chaos, Game.content.chaos_max, WorldEvents.event_chance(Game.content, state)]
	_recruit_button.disabled = RecruitWindow.recruit_sites().is_empty()
	_recruit_button.tooltip_text = Lang.t("You hold no site that recruits.") if _recruit_button.disabled else ""
	if _recruit_window.visible:
		_recruit_window.refresh()
	_economy_button.visible = LandWindow.has_people()
	if _land_window.visible:
		_land_window.refresh()
	if _economy_window.visible:
		_economy_window.refresh()
	if _region_window.visible:
		_region_window.refresh()
	if _tile_window.visible:
		_tile_window.refresh()
	_on_selection_changed(map_view.selected_army)
	_on_hover(_hovered)


## The line about the wilds of world [param world] for its tooltip and window: how many wild armies and sites are
## left, or that it is tamed.
func wilds_line(world: int) -> String:
	if Game.core == null:
		return ""
	var state: GameState = Game.core.state
	# Counting the wilds looks at every wild army and site: done again only when something moved or changed hands.
	var key: Array = [state.turn, ArmyState.moves, SiteState.changes, state.armies.size(), state.sites.size()]
	if key != _wild_key:
		_wild_key = key
		_wild.clear()
	if not _wild.has(world):
		_wild[world] = ConquestRules.wild_left(Game.content, state, world)
	var wild: int = _wild[world]
	return Lang.t("Wild armies and sites left: %d") % wild if wild > 0 else Lang.t("Tamed: nothing wild is left.")


## Opens the recruit window: at the selected site when it recruits, else at the site of the selected army, else at
## the first of your sites that recruit.
func open_recruit() -> void:
	if Game.core == null or Game.core.state.is_over():
		return
	var site_id: int = map_view.selected_site
	var army: ArmyState = Game.core.state.get_army(map_view.selected_army)
	if site_id < 0 and army != null:
		var site: SiteState = Game.core.state.site_at(army.pos)
		site_id = site.id if site != null else -1
	_recruit_window.open(site_id, map_view.selected_army)


## Opens the window about the land and its people: at the selected army's region, else at the selected site's or home.
func open_land() -> void:
	if LandWindow.has_people() and not Game.core.state.is_over():
		_land_window.open(map_view.selected_army, map_view.selected_site)


## Opens the economy window at [param page] ([constant EconomyWindow.PAGES]); "": where it was.
func open_economy(page: String = "") -> void:
	if LandWindow.has_people() and not Game.core.state.is_over():
		_economy_window.open(page)


## Opens the window about the region of [param pos], or with [param tile] the one about the tile itself.
func open_place(pos: WorldPos, tile: bool) -> void:
	if tile:
		_tile_window.open(pos)
	elif RegionControl.on(Game.core.state, pos.world) != null:
		_region_window.open(pos.world, RegionControl.on(Game.core.state, pos.world).region_at(pos.cell))


## Opens the window about the rebels of seat [param seat] (-1: those who have fought the player longest).
func open_rebellion(seat: int = RebellionBar.OLDEST) -> void:
	if Game.core != null and not Game.core.state.is_over():
		_rebellion_window.open(seat)


func _close_land_windows() -> void:
	_rebellion_window.close()
	_economy_window.close()
	_region_window.close()
	_tile_window.close()


## Opens the window about world [param world] (an index), as a right click on its planet does.
func open_world_info(world: int) -> void:
	_world_info.open(world)


## Shows or hides the key help along the bottom; [param remember]: kept for the next game.
func show_controls(on: bool, remember: bool = true) -> void:
	_help.visible = on
	_help_button.text = Lang.t("Hide controls (F1)") if on else Lang.t("Controls (F1)")
	# The button sits above the help when the help shows, in the bottom left corner when it does not.
	_help_button.offset_top = -_help_button.get_combined_minimum_size().y - 8.0 - (48.0 if on else 0.0)
	_help_button.offset_bottom = -8.0 - (48.0 if on else 0.0)
	_place_visions()
	if _layout != null:
		_layout.place()
	if remember:
		UserSettings.show_controls = on
		UserSettings.save_settings()


## Shows map view [param id] ([MapVision]).
func show_vision(id: String) -> void:
	if Game.core == null or not Game.core.state.regions or not MapVision.ids().has(id):
		return
	map_view.regions.show_vision(id)
	_show_vision_choice()
	_on_hover(_hovered)


## Shows where [param pos] is on the map.
func _go_to(pos: WorldPos) -> void:
	_close_land_windows()
	_report.close()
	_stats.close()
	map_view.go_to(pos)


## A message for the player: shown at once during their turn, gathered for the report at a month's end.
func _say(text: String) -> void:
	if _collecting:
		_news.append(text)
	else:
		show_message(text)


func _on_events(events: Array[GameEvent]) -> void:
	_refresh()
	var human: int = Game.core.state.current().id
	_collecting = false
	for event: GameEvent in events:
		_collecting = _collecting or event.type == GameEvent.MONTH_STARTED
	_news.clear()
	var battles: Array[Dictionary] = []
	var heading: String = Lang.t("Messages")
	var healed: int = 0
	var weathered: int = 0
	for event: GameEvent in events:
		var player_id: int = DictRead.get_int(event.data, "player", -99)
		match event.type:
			GameEvent.MONTH_STARTED:
				var turn: int = DictRead.get_int(event.data, "turn")
				var date: String = Lang.t("%s, Year %d") % [Game.content.month_for_turn(turn).name, Game.content.year_for_turn(turn)]
				show_message(date)
				heading = Lang.t("Messages: %s") % date
			GameEvent.BATTLE:
				var owners: Array = DictRead.get_array(event.data, "owners")
				if owners.has(human) or owners.has(float(human)):
					battles.append(event.data)
					_chronicle.add(Lang.t("Battle at %s: %s") % [BattleStats.place_name(event.data), BattleStats.outcome(event.data, human)])
			GameEvent.ATTACK_ORDERED:
				if DictRead.get_int(event.data, "owner") == human:
					show_message(Lang.t("Attack ordered: the battle is fought when the month ends."))
				elif DictRead.get_int(event.data, "owner") == GameState.NEUTRAL or _are_rebels(DictRead.get_int(event.data, "owner")) \
						or Pirates.is_seat(Game.content, Game.core.state, DictRead.get_int(event.data, "owner")):
					var warning: String = _threat_text(event.data, human)
					if not warning.is_empty():
						_say(warning)
			GameEvent.SITE_RAIDED, GameEvent.CAMP_RETURNED, GameEvent.CAMP_FOUNDED:
				var told: String = _band_text(event, human)
				if not told.is_empty():
					_say(told)
					_chronicle.add(told)
			GameEvent.MINDS_SLIPPED:
				if DictRead.get_int(event.data, "owner", -99) == human:
					var slipped: String = minds_text(event)
					_say(slipped)
					_chronicle.add(slipped)
			GameEvent.QUEEN_FELL, GameEvent.QUEEN_CROWNED, GameEvent.DYNASTY_FELL, GameEvent.RELIC_OFFERED, GameEvent.QUEEN_TRAVELS:
				var heard: String = dynasty_text(event, human)
				if not heard.is_empty():
					_say(heard)
					_chronicle.add(heard)
			GameEvent.TRESPASS, GameEvent.ALARM_RAISED, GameEvent.PLACE_STARVES, GameEvent.BAND_ROBBED, GameEvent.PLACE_FLED, GameEvent.PLACE_REBUILT:
				var realm_news: String = realm_text(event, human)
				if not realm_news.is_empty():
					_say(realm_news)
					_chronicle.add(realm_news)
			GameEvent.PEOPLE_EATEN, GameEvent.DEAD_EATEN:
				var meal_news: String = meal_text(event, human)
				if not meal_news.is_empty():
					_say(meal_news)
					_chronicle.add(meal_news)
			GameEvent.PEOPLE_TAKEN, GameEvent.CAPTIVES_FREED:
				var horde_news: String = horde_text(event, human)
				if not horde_news.is_empty():
					_say(horde_news)
					_chronicle.add(horde_news)
			GameEvent.STRANGERS_RULED:
				if player_id == human:
					var ruled: String = Lang.t("%s: the %s there obey you now. Decide how they live (K, Population).") % [
						RegionInfo.name_of(DictRead.get_int(event.data, "world"), DictRead.get_int(event.data, "region")), RegionInfo.race_name(DictRead.get_string(event.data, "race"))]
					_say(ruled)
					_chronicle.add(ruled)
			GameEvent.QUEEN_WED:
				if player_id == human:
					var wed: String = Lang.t("The Queen of the %s is your faction's now, with all her land, people and armies.") % RegionInfo.race_name(DictRead.get_string(event.data, "race"))
					_say(wed)
					_chronicle.add(wed)
			GameEvent.CARAVAN_LOST:
				if player_id == human:
					var gone: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
					_say(Lang.t("The kelp caravan of %s did not come back. The next one is bigger and better guarded.") % (TownNames.of(Game.content, gone) if gone != null else ""))
			GameEvent.MERCHANTS_PAID, GameEvent.CARAVAN_HOME, GameEvent.MERCHANTS_BANNED, GameEvent.CARAVAN_RAISED, GameEvent.MERCHANTS_BACK:
				if player_id == human:
					var trade_news: String = trade_text(event)
					if event.type != GameEvent.MERCHANTS_PAID:
						_say(trade_news)
					_chronicle.add(trade_news)
			GameEvent.PIRATES_RETURNED:
				if not Game.core.state.players[human].is_ai:
					var sails: String = Lang.t("Black sails are seen again: the pirates have a new hideout somewhere by the sea.")
					_say(sails)
					_chronicle.add(sails)
			GameEvent.PIRATES_PAID, GameEvent.PIRATES_HIRED, GameEvent.SLAVES_BOUGHT, GameEvent.PIRATES_BACK:
				if player_id == human:
					var pirate_news: String = pirate_text(event)
					_say(pirate_news)
					_chronicle.add(pirate_news)
			GameEvent.SHIP_BUILT:
				if player_id == human:
					var berth: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
					_say(Lang.t("%s built: it waits on the water at (%d, %d).") % [Game.content.get_unit(DictRead.get_string(event.data, "unit")).name, berth.cell.x, berth.cell.y])
			GameEvent.SHIPS_TAKEN:
				if human in [player_id, DictRead.get_int(event.data, "from", -99)]:
					var ships: int = DictRead.get_int(event.data, "count")
					var bay: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
					var stolen: String = Lang.n("You took %d ship at (%d, %d).", "You took %d ships at (%d, %d).", ships) % [ships, bay.cell.x, bay.cell.y]
					if player_id != human:
						stolen = Lang.n("%s took %d of your ships at (%d, %d).", "%s took %d of your ships at (%d, %d).", ships) % [_owner_name(player_id), ships, bay.cell.x, bay.cell.y]
					_say(stolen)
					_chronicle.add(stolen)
			GameEvent.SHIP_SUNK:
				if DictRead.get_int(event.data, "owner", -99) == human:
					var grave: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
					var sank: String = Lang.t("Your ship sank at (%d, %d).") % [grave.cell.x, grave.cell.y]
					_say(sank)
					_chronicle.add(sank)
			GameEvent.VENGEANCE:
				if player_id == human:
					var paid_back: String = vengeance_text(event)
					_say(paid_back)
					_chronicle.add(paid_back)
			GameEvent.CARAVANS_SET:
				if player_id == human:
					_say(Lang.t("The Naga send caravans for kelp again.") if DictRead.get_bool(event.data, "on") else Lang.t("The caravans come home. Your store feeds the Naga now."))
			GameEvent.STANDING_SET:
				if player_id == human:
					_chronicle.add(Lang.t("The %s in your regions live as %s from now on.") % [RegionInfo.race_name(DictRead.get_string(event.data, "race")),
						Game.content.classes.standing_named(DictRead.get_string(event.data, "standing")).name])
			GameEvent.EGGS_TAKEN:
				if player_id == human:
					var eaten: int = DictRead.get_int(event.data, "food")
					_say(Lang.t("The eggs of the nest are food now: +%d food.") % eaten)
			GameEvent.SWARM_CALLED:
				if DictRead.get_int(event.data, "against") == human:
					var called: String = swarm_text(event)
					_say(called)
					_chronicle.add(called)
			GameEvent.SITE_BLOCKED:
				if DictRead.get_int(event.data, "owner", -99) == human:
					var settled: String = _blocked_text(event)
					_say(settled)
					_chronicle.add(settled)
			GameEvent.SITE_CAPTURED:
				var site: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
				var def: SiteDef = Game.content.get_site(site.def_id) if site != null else null
				if player_id == human:
					_say(Lang.t("%s taken.") % (def.name if def != null else Lang.t("Site")))
				elif DictRead.get_int(event.data, "from", -99) == human:
					_chronicle.add(Lang.t("Your %s was lost to %s.") % [def.name if def != null else "site", _owner_name(player_id) if player_id >= 0 else "rebels"])
					if _are_rebels(player_id):
						_say(Lang.t("%s took your %s (%d, %d).") % [_owner_name(player_id), def.name if def != null else "", site.pos.cell.x, site.pos.cell.y])
			GameEvent.ITEMS_LEFT:
				if player_id == human:
					var left: int = DictRead.get_int(event.data, "count")
					var lie: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
					_say(Lang.n("A full baggage: %d item was left at (%d, %d).", "A full baggage: %d items were left at (%d, %d).", left) % [left, lie.cell.x, lie.cell.y])
			GameEvent.SITE_PLUNDERED:
				if player_id == human:
					var emptied: SiteDef = Game.content.get_site(DictRead.get_string(event.data, "def"))
					var taken: Dictionary[String, int] = _int_dict(DictRead.get_dict(event.data, "goods"))
					_say(Lang.t("%s: you took %s.") % [emptied.name, Economy.describe(taken)] if not taken.is_empty() else Lang.t("%s: nothing was left in it.") % emptied.name)
			GameEvent.ITEM_USED:
				if player_id == human:
					var used: String = _used_text(event)
					_say(used)
					_chronicle.add(used)
			GameEvent.WHALE_FELL:
				var sunk: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
				if DictRead.get_array(event.data, "told").has(human):
					var fall: String = Lang.t("A dead giant sank into the deep at (%d, %d). There is food for months, and what hunts down there will smell it.") % [sunk.cell.x, sunk.cell.y]
					_say(fall)
					_chronicle.add(fall)
			GameEvent.WHALE_GONE:
				if player_id == human:
					var bare: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
					_say(Lang.t("Nothing is left of the dead giant at (%d, %d).") % [bare.cell.x, bare.cell.y])
			GameEvent.LAIR_CLEARED:
				if player_id == human:
					_say(Lang.t("Lair cleared! Bounty: %s") % Economy.describe(_int_dict(DictRead.get_dict(event.data, "bounty"))))
			GameEvent.WORLD_TAMED:
				if player_id == human:
					_say(Lang.t("%s is tamed: no wild guards or lairs remain.") % MapView.world_name(DictRead.get_int(event.data, "world")))
			GameEvent.WORLD_EVENT:
				if player_id == human:
					var text: String = DictRead.get_string(event.data, "text")
					_say(text)
					_chronicle.add(text)
			GameEvent.ITEM_FOUND:
				if player_id == human:
					var item: ItemDef = Game.content.get_item(DictRead.get_string(event.data, "def"))
					var found: String = Lang.t("Found %s (%s).") % [item.name, item.describe()] if item != null else Lang.t("Found an item.")
					if DictRead.get_string(event.data, "source") != "event":
						_say(found)
					_chronicle.add(found)
			GameEvent.MERCENARIES_OFFERED:
				if player_id == human:
					var offers: PackedStringArray = PackedStringArray()
					for offer_id: String in DictRead.get_string_array(event.data, "offers"):
						var offer: MercenaryDef = Game.content.get_mercenary(offer_id)
						if offer != null:
							offers.append(Mercenaries.describe(Game.content, Game.core.state, human, offer))
					_say(Lang.t("Mercenaries offer their swords (B to hire them): %s.") % "; ".join(offers))
			GameEvent.MERCENARY_HIRED:
				if player_id == human:
					var hired: UnitDef = Game.content.get_unit(DictRead.get_string(event.data, "unit"))
					var told: String = Lang.t("Hired %d x %s.") % [DictRead.get_int(event.data, "count"), Mercenaries.name_of(Game.content, hired, DictRead.get_int(event.data, "level")) if hired != null else "mercenaries"]
					_say(told)
					_chronicle.add(told)
			GameEvent.RITUAL_CAST:
				if player_id == human:
					var ritual: RitualDef = Game.content.get_ritual(DictRead.get_string(event.data, "ritual"))
					var caster: ArmyState = Game.core.state.get_army(DictRead.get_int(event.data, "army"))
					if ritual != null and ritual.kind == RitualDef.WAKE and caster != null and caster.rite != null:
						_say("%s: %s" % [ritual.name, RitualMenu.rite_going(caster)])
					else:
						_say("%s: %s" % [ritual.name, RitualMenu.describe(ritual)] if ritual != null else Lang.t("Ritual cast."))
			GameEvent.CAPTIVES_TAKEN, GameEvent.WATER_TURNED, GameEvent.HERALD_CHANGED, GameEvent.CUBE_LOST, GameEvent.CUBE_RISEN, GameEvent.POOL_SPAWNED, GameEvent.ALTAR_FED, \
					GameEvent.STARS_ASK, GameEvent.CULTIST_MADE, GameEvent.CULTIST_RITE, GameEvent.FLESH_WOVEN, GameEvent.DREAMT, \
					GameEvent.STARS_READ, GameEvent.OFFERING_ANSWERED, GameEvent.GOD_TOOK_BACK, GameEvent.ANCIENTS_JOINED, GameEvent.LOST_JOINED, GameEvent.GHOULS_ROSE, GameEvent.RITE_BROKEN, GameEvent.DEEP_ANSWERED, \
					GameEvent.RUINS_SEARCHED:
				if event.type == GameEvent.LOST_JOINED and DictRead.get_int(event.data, "from", -99) == human:
					var gone_over: int = DictRead.get_int(event.data, "count")
					var bad_news: String = Lang.n("%d of your soldiers lost his mind in battle. He is a Deep One now and fights for %s.",
						"%d of your soldiers lost their minds in battle. They are Deep Ones now and fight for %s.", gone_over) % [gone_over, _owner_name(player_id)]
					_say(bad_news)
					_chronicle.add(bad_news)
				if player_id == human:
					var dreamt: String = cult_text(event)
					_say(dreamt)
					var in_vain: bool = event.type == GameEvent.RUINS_SEARCHED and DictRead.get_string(event.data, "item").is_empty()
					if not in_vain and not [GameEvent.CAPTIVES_TAKEN, GameEvent.ALTAR_FED, GameEvent.STARS_ASK, GameEvent.STARS_READ].has(event.type):
						_chronicle.add(dreamt)
			GameEvent.AGENT_HID, GameEvent.SECRET_SITE_FOUND, GameEvent.AGENT_FOUND, GameEvent.TOWN_RISES, GameEvent.CHANGING_CAME, GameEvent.CHANGING_ROSE, \
					GameEvent.SITE_SABOTAGED, GameEvent.CHANGING_FOUND, GameEvent.CHANGING_PURGED, GameEvent.VEIL_PIERCED, GameEvent.DOCK_FOUND, GameEvent.STRANGER_FELT:
				var whispered: String = secret_text(event, human)
				if not whispered.is_empty():
					_say(whispered)
					_chronicle.add(whispered)
			GameEvent.FLEET_LURED, GameEvent.FLEET_WOKE, GameEvent.FLEET_WRECKED:
				var shone: String = light_text(event, human)
				if not shone.is_empty():
					_say(shone)
					_chronicle.add(shone)
			GameEvent.LEVIATHAN_FOUND, GameEvent.LEVIATHAN_FED, GameEvent.LEVIATHAN_SWALLOWED, GameEvent.LEVIATHAN_TAKEN, GameEvent.LEVIATHAN_STARVES, \
					GameEvent.LEVIATHAN_FREE:
				var stirred: String = leviathan_text(event, human)
				if not stirred.is_empty():
					_say(stirred)
					_chronicle.add(stirred)
			GameEvent.SECRET_LEARNED:
				if player_id == human:
					var secret: SecretDef = Game.content.get_secret(DictRead.get_string(event.data, "secret"))
					var told: String = secret.text if secret != null and not secret.text.is_empty() else Lang.t("You learned a secret.")
					_say(told)
					_chronicle.add(told)
			GameEvent.WAY_OPENED:
				var opened_to: String = MapView.world_name(DictRead.get_int(event.data, "world"))
				if player_id == human:
					_say(Lang.t("The way is open: a rift leads to %s.") % opened_to)
					_chronicle.add(Lang.t("You opened a rift to %s.") % opened_to)
				else:
					_chronicle.add(Lang.t("%s tore open a rift to somewhere hidden.") % _owner_name(player_id))
			GameEvent.GOAL_PROGRESS:
				var goal: VictoryDef = Game.content.get_victory(DictRead.get_string(event.data, "goal"))
				var months: int = DictRead.get_int(event.data, "months")
				var needed: int = DictRead.get_int(event.data, "needed")
				if goal != null and player_id == human:
					_chronicle.add(Lang.t("%s: held for %d of %d months.") % [goal.name, months, needed])
				elif goal != null and months == 1:
					_say(Lang.t("%s holds all it needs for %s! %d months until they win.") % [_owner_name(player_id), goal.name, needed - months])
					_chronicle.add(Lang.t("%s began counting months toward %s.") % [_owner_name(player_id), goal.name])
			GameEvent.GOAL_BROKEN:
				var lost: VictoryDef = Game.content.get_victory(DictRead.get_string(event.data, "goal"))
				if lost != null:
					var whose: String = Lang.t("Your") if player_id == human else _owner_name(player_id) + "'s"
					_say(Lang.t("%s hold on %s is broken.") % [whose, lost.name])
					_chronicle.add(Lang.t("%s hold on %s was broken.") % [whose, lost.name])
			GameEvent.PLAYER_ELIMINATED:
				_say(Lang.t("You are out of the game.") if player_id == human else Lang.t("%s is out of the game.") % _owner_name(player_id))
			GameEvent.GAME_WON:
				_end_screen.show_result()
			GameEvent.FAVOR_CHANGED:
				var from_rank: int = DictRead.get_int(event.data, "from_rank")
				var to_rank: int = DictRead.get_int(event.data, "rank")
				if player_id == human and from_rank != to_rank and to_rank > 0:
					var risen: String = Lang.t("You rose to %s.") if to_rank > from_rank else Lang.t("You fell to %s.")
					var told_rank: String = risen % Imperium.rank_name(Game.content, Game.core.state, Game.core.state.players[human])
					_say(told_rank)
					_chronicle.add(told_rank)
			GameEvent.TITLE_LOST:
				var lost_title: String = Lang.t("You lost your title and are a noble now.") if player_id == human \
					else Lang.t("%s lost the title of senator.") % _owner_name(player_id)
				_say(lost_title)
				_chronicle.add(lost_title)
			GameEvent.ARMY_LENT:
				if player_id == human:
					var lent: String = Lang.t("The Empire gives you command of one of its armies until month %d.") % DictRead.get_int(event.data, "until")
					if DictRead.get_string(event.data, "why") == "bought":
						lent = Lang.t("An Imperial army you bought serves you until month %d.") % DictRead.get_int(event.data, "until")
					_say(lent)
					_chronicle.add(lent)
			GameEvent.COMPENSATION_DEMANDED:
				if player_id == human:
					var demanded: String = Lang.t("The Empire demands %d gold for the damage you did, by month %d. Unpaid, you are a rebel.") % [
						DictRead.get_int(event.data, "gold"), DictRead.get_int(event.data, "until")]
					_say(demanded)
					_chronicle.add(demanded)
			GameEvent.REBEL_DECLARED:
				var rebel_told: String = Lang.t("You are declared a rebel: the Empire orders your termination.") if player_id == human \
					else Lang.t("%s is declared a rebel of the Empire.") % _owner_name(player_id)
				_say(rebel_told)
				_chronicle.add(rebel_told)
			GameEvent.SENATOR_SUBMITTED:
				var submitted: String = Lang.t("%s took the villa of %s, who submits and joins its coalition.") % [
					_owner_name(DictRead.get_int(event.data, "to")), _owner_name(player_id)]
				if player_id == human:
					submitted = Lang.t("%s took your villa: you submit and join its coalition, and pay it tribute.") % _owner_name(DictRead.get_int(event.data, "to"))
				_say(submitted)
				_chronicle.add(submitted)
			GameEvent.FEUD_STARTED:
				if DictRead.get_int(event.data, "against") == human:
					var feud: String = Lang.t("%s starts a feud with you: its army marches on your villa.") % _owner_name(player_id)
					_say(feud)
					_chronicle.add(feud)
			GameEvent.SENATE_SOON, GameEvent.SENATE_MET:
				var serving: PlayerState = Imperium.overlord(Game.content, Game.core.state, Game.core.state.players[human])
				if serving != null and serving.id == DictRead.get_int(event.data, "by"):
					var senate_told: String = senate_text(event, human)
					_say(senate_told)
					_chronicle.add(senate_told)
			GameEvent.DECREE_ISSUED, GameEvent.DECREE_ENDED:
				var me_now: PlayerState = Game.core.state.players[human]
				var lord_now: PlayerState = Imperium.overlord(Game.content, Game.core.state, me_now)
				if lord_now != null and lord_now.id == DictRead.get_int(event.data, "by"):
					var told_decree: String = decree_text(event)
					_say(told_decree)
					_chronicle.add(told_decree)
			GameEvent.ARMY_RETURNED:
				if player_id == human:
					_say(Lang.t("An Imperial army's service is over: it returns to the Empire."))
			GameEvent.RELATION_CHANGED:
				var told_relation: String = relation_text(event.data, human)
				if not told_relation.is_empty():
					if not ["gift", "trespass"].has(DictRead.get_string(event.data, "why")):
						# The gift and the warning themselves say it better ([method dynasty_text], [method realm_text]).
						_say(told_relation)
					_chronicle.add(told_relation)
			GameEvent.GATE_CROSSED:
				if DictRead.get_int(event.data, "owner") == human:
					var into: int = DictRead.get_int(event.data, "to")
					var out_of: int = DictRead.get_int(event.data, "from")
					var crossed: String = Lang.t("Your army passes through the gate into %s.")
					if Game.core.state.worlds[into].above == out_of:
						crossed = Lang.t("Your army dives down into %s.")
					elif Game.core.state.worlds[out_of].above == into:
						crossed = Lang.t("Your army comes up to %s again.")
					_say(crossed % MapView.world_name(into))
			GameEvent.ARMY_WORN, GameEvent.ARMY_BURNED:
				if DictRead.get_int(event.data, "owner") == human:
					var dead: bool = DictRead.get_int(event.data, "lost") > 0
					if not dead and DictRead.get_string(event.data, "why") in ["cold", "fire", "pressure", "dry"]:
						weathered += 1
					else:
						var worn: String = worn_text(event)
						_say(worn)
						if dead:
							_chronicle.add(worn)
			GameEvent.SITE_RUMBLES, GameEvent.SITE_ERUPTED, GameEvent.SITE_DRY:
				var shaken: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
				if shaken != null and _concerns(shaken, human):
					var told_site: String = site_text(event, shaken)
					_say(told_site)
					_chronicle.add(told_site)
			GameEvent.TERRAIN_CHANGED:
				var frozen: bool = DictRead.get_string(event.data, "why") == "frozen"
				var told_ice: String = Lang.t("The fjords of %s freeze over: armies can cross the ice until spring.") if frozen \
					else Lang.t("The ice on the fjords of %s breaks up.")
				told_ice = told_ice % MapView.world_name(DictRead.get_int(event.data, "world"))
				_say(told_ice)
				_chronicle.add(told_ice)
			GameEvent.BUILDING_STARTED, GameEvent.BUILDING_DONE:
				if player_id == human:
					var built: String = building_text(event)
					_say(built)
					_chronicle.add(built)
			GameEvent.WAY_STOPPED:
				if player_id == human:
					_say(stopped_text(event))
			GameEvent.BUILD_PLAN_DROPPED:
				if player_id == human:
					var given_up: String = Lang.t("Your builder cannot build the %s planned at (%d, %d): %s") % [Game.content.get_site(DictRead.get_string(event.data, "def")).name,
						WorldPos.from_dict(DictRead.get_dict(event.data, "pos")).cell.x, WorldPos.from_dict(DictRead.get_dict(event.data, "pos")).cell.y, DictRead.get_string(event.data, "why")]
					_say(given_up)
			GameEvent.FOOD_SHORT:
				if player_id == human:
					_say(Lang.t("Too little food: %d of your armies and %d of your regions go hungry.") % [
						DictRead.get_int(event.data, "armies"), DictRead.get_int(event.data, "regions")])
			GameEvent.UPKEEP_SHORT:
				if player_id == human:
					_say(Lang.t("Too little %s for the upkeep: %d of your buildings make less.") % [
						Economy.resource_name(DictRead.get_string(event.data, "good")), DictRead.get_int(event.data, "sites")])
			GameEvent.SITE_GROWS, GameEvent.SITE_GREW:
				if player_id == human:
					var grown: String = growing_text(event)
					_say(grown)
					_chronicle.add(grown)
			GameEvent.WAGES_SHORT:
				if player_id == human:
					_say(Lang.t("Too little gold: your soldiers get only %d%% of their wages.") % DictRead.get_int(event.data, "percent"))
			GameEvent.PEOPLE_FLED:
				if player_id == human or DictRead.get_int(event.data, "to") == human:
					var fled: String = fled_text(event, player_id == human)
					_say(fled)
					_chronicle.add(fled)
			GameEvent.UNREST:
				if player_id == human:
					var restless: String = unrest_text(event)
					_say(restless)
					_chronicle.add(restless)
			GameEvent.REBELLION_STARTED, GameEvent.REBELLION_ENDED, GameEvent.REBELLION_LASTS, GameEvent.SOLDIERS_DESERTED, GameEvent.REBELS_PLUNDERED, GameEvent.REBELS_FLED, GameEvent.REBELS_GAVE_UP, GameEvent.REBEL_CAMP_DESTROYED, \
					GameEvent.CAPTIVES_SOLD, GameEvent.LOOT_RECOVERED, GameEvent.THRONE_HELD, GameEvent.USURPED, GameEvent.PEACE_OVER, GameEvent.LEADER_JUDGED, \
					GameEvent.PROMISE_KEPT, GameEvent.PROMISE_BROKEN:
				var uproar: String = rebellion_text(event) if player_id == human else ""
				if not uproar.is_empty():
					_say(uproar)
					if event.type != GameEvent.REBELS_FLED and event.type != GameEvent.SOLDIERS_DESERTED and event.type != GameEvent.REBELS_GAVE_UP and event.type != GameEvent.CAPTIVES_SOLD:
						_chronicle.add(uproar)
				if player_id == human and event.type == GameEvent.USURPED:
					_throne_window.usurper = DictRead.get_string(event.data, "def")
					_throne_window.overthrown = DictRead.get_string(event.data, "old")
			GameEvent.STARVED:
				if player_id == human:
					var starved: String = Lang.t("Hunger kills %d of your people and %d of your soldiers.") % [DictRead.get_int(event.data, "people"), DictRead.get_int(event.data, "soldiers")]
					_say(starved)
					_chronicle.add(starved)
			GameEvent.RULER_DIED:
				if player_id == human:
					var orphaned: String = Lang.t("Your ruler is dead, and your people are in turmoil. Choose a new one: Economy (K), Population.")
					_say(orphaned)
					_chronicle.add(orphaned)
			GameEvent.RULER_CHOSEN:
				if player_id == human:
					var crowned: String = Lang.t("%s rules your people now.") % PopulationPage.unit_name(Classes.ruler_of(Game.core.state, human))
					_say(crowned)
					_chronicle.add(crowned)
			GameEvent.CONTROL_CHANGED:
				if player_id == human:
					_say(RegionInfo.news(event))
					_chronicle.add(RegionInfo.news(event))
			GameEvent.ARMY_HALTED:
				if DictRead.get_int(event.data, "owner") == human:
					_say(Lang.t("Enemies were hidden on the way (%s): your army stops in front of them.") % _owner_name(DictRead.get_int(event.data, "by")))
			GameEvent.ARMY_REGROUPED:
				if DictRead.get_int(event.data, "owner") == human:
					var heir: UnitDef = Game.content.get_unit(DictRead.get_string(event.data, "leader"))
					var led_on: String = Lang.t("A commander fell: %s takes over the army.") % heir.name if heir != null \
						else Lang.n("A commander fell: %d survivor joins another commander.", "A commander fell: %d survivors join other commanders.",
						DictRead.get_int(event.data, "joined")) % DictRead.get_int(event.data, "joined")
					_say(led_on)
					_chronicle.add(led_on)
			GameEvent.ARMY_LEADERLESS:
				if DictRead.get_int(event.data, "owner") == human:
					var where: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
					var told: String = Lang.t("A commander fell: %d troops stand guard at (%d, %d) until another commander takes them in.") % [
						DictRead.get_int(event.data, "count"), where.cell.x, where.cell.y]
					_say(told)
					_chronicle.add(told)
			GameEvent.ARMY_DESTROYED:
				if DictRead.get_int(event.data, "owner") == human:
					_say(Lang.t("An army was lost (%s).") % DictRead.get_string(event.data, "reason"))
			GameEvent.TRAIT_ENDED:
				var ended: TraitDef = Game.content.get_trait(DictRead.get_string(event.data, "trait"))
				if DictRead.get_int(event.data, "owner") == human and ended != null and ended.wound:
					healed += 1
				elif DictRead.get_int(event.data, "owner") == human and ended != null:
					var army_ended: ArmyState = Game.core.state.get_army(DictRead.get_int(event.data, "army"))
					var leader_ended: UnitState = army_ended.commander() if army_ended != null else null
					var lead_def: UnitDef = Game.content.get_unit(leader_ended.def_id) if leader_ended != null else null
					_say(Lang.t("%s wore off for the army of %s.") % [ended.name, lead_def.name if lead_def != null else Lang.t("your troops")])
	if healed > 0:
		_say(Lang.n("%d wound healed with rest in your armies.", "%d wounds healed with rest in your armies.", healed) % healed)
	if weathered > 0:
		_say(Lang.n("The land wears down %d of your armies. A site of yours beside it shelters from cold and heat.",
			"The land wears down %d of your armies. A site of yours beside them shelters from cold and heat.", weathered) % weathered)
	_collecting = false
	if not battles.is_empty() or not _news.is_empty():
		_report.show_report(heading, battles, _news)
	var held: int = Game.core.state.players[human].prisoners.size()
	if held > _prisoners or not _throne_window.usurper.is_empty():
		_throne_window.open()
	_prisoners = held


func _on_selection_changed(army_id: int) -> void:
	_imperial.selected_army = army_id
	_imperial.refresh()
	_army_list.refresh()
	commander_panel.planned = map_view.has_route()
	commander_panel.show_for(army_id)


## The mouse is on [param cell]: the status bar tells about it, unless a tile is focused.
func _on_hover(cell: Vector2i) -> void:
	_hovered = cell
	if Game.core == null:
		return
	var state: GameState = Game.core.state
	var map: WorldMap = state.worlds[map_view.world_index]
	if map_view.placing < 0 and map_view.focused != null and map_view.focused.world == map_view.world_index:
		cell = map_view.focused.cell
	if not map.in_bounds(cell):
		_tile_info.visible = false
		return
	_tile_info.show_tile(WorldPos.at(map_view.world_index, cell), map_view.regions.vision != MapVision.LAND, map_view.offered_at(cell))
	_layout.place()
	_place_soon()


func toggle_relations() -> void:
	_relations.toggle()


## Whether what happens at [param site] matters to player [param viewer]: it is theirs, or an army of theirs is near.
func _concerns(site: SiteState, viewer: int) -> bool:
	if site.owner == viewer:
		return true
	var reach: int = Game.content.get_site(site.def_id).erupt_range
	for army: ArmyState in Game.core.state.armies_of(viewer, true):
		var gap: Vector2i = (army.pos.cell - site.pos.cell).abs()
		if army.pos.world == site.pos.world and maxi(gap.x, gap.y) <= reach:
			return true
	return false


## The message for a building begun or finished ([BuildCommand]).
func building_text(event: GameEvent) -> String:
	var site: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
	var called: String = TownNames.of(Game.content, site) if site != null else ""
	var cell: Vector2i = site.pos.cell if site != null else Vector2i.ZERO
	if event.type == GameEvent.BUILDING_DONE:
		return Lang.t("%s (%d, %d) is finished.") % [called, cell.x, cell.y]
	var months: int = DictRead.get_int(event.data, "months")
	return Lang.n("%s (%d, %d): finished in %d month.", "%s (%d, %d): finished in %d months.", months) % [called, cell.x, cell.y, months]


## The warning that a class is about to rise up ([constant GameEvent.UNREST]).
func unrest_text(event: GameEvent) -> String:
	var kind: ClassesDef.Kind = Game.content.classes.of(Game.core.state.players[DictRead.get_int(event.data, "player")].faction_id, DictRead.get_string(event.data, "class"))
	var region: int = DictRead.get_int(event.data, "region", -1)
	var percent: int = DictRead.get_int(event.data, "percent")
	var months: int = DictRead.get_int(event.data, "months", -1)
	var told: String = Lang.t("Unrest in %s: rebellion among the %s is at %d%%.") % [RegionInfo.name_of(DictRead.get_int(event.data, "world"), region), kind.name, percent] if region >= 0 \
		else Lang.t("Unrest: rebellion among your %s is at %d%%.") % [kind.name, percent]
	if months > 0:
		told += " " + Lang.n("At this pace it is complete in %d month.", "At this pace it is complete in %d months.", months) % months
	return told


## The message for an army that stopped on its planned way ([Orders]).
static func stopped_text(event: GameEvent) -> String:
	var army: ArmyState = Game.core.state.get_army(DictRead.get_int(event.data, "army"))
	var leader: UnitState = army.commander() if army != null else null
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	var who: String = def.name if def != null else Lang.t("An army")
	var at: Vector2i = WorldPos.from_dict(DictRead.get_dict(event.data, "pos")).cell
	match DictRead.get_string(event.data, "why"):
		Orders.ENEMY:
			return Lang.t("%s stops: enemies near the way at (%d, %d). It goes on next month, unless you decide otherwise.") % [who, at.x, at.y]
		Orders.FOE_AT_GOAL:
			return Lang.t("%s waits in front of the enemy at (%d, %d): the attack is yours to order.") % [who, at.x, at.y]
	return Lang.t("%s knows no way to (%d, %d) any more.") % [who, at.x, at.y]


## The player chooses on the map where the Leviathan swims.
func _choose_swim() -> void:
	var state: GameState = Game.core.state
	map_view.go_to(Leviathan.place(state))
	_say(Lang.t("Click a lit tile: the Leviathan swims there. A right click cancels."))
	map_view.pick_among(Leviathan.reach(Game.content, state), func(to: WorldPos) -> void:
		if to.world == Leviathan.place(state).world and Game.submit(LeviathanCommand.create(state.current().id, LeviathanCommand.SWIM, -1, to.cell)):
			map_view.go_to(to))


## The message for what the Leviathan does ([Leviathan]); "" for what [param human] does not notice.
static func leviathan_text(event: GameEvent, human: int) -> String:
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var mine: bool = DictRead.get_int(event.data, "player") == human
	var count: int = DictRead.get_int(event.data, "count")
	match event.type:
		GameEvent.LEVIATHAN_FOUND when mine:
			return Lang.t("These are no ruins. They breathe. You have found the Leviathan, at (%d, %d).") % [at.cell.x, at.cell.y]
		GameEvent.LEVIATHAN_FED when mine:
			if DictRead.get_bool(event.data, "tamed"):
				return Lang.t("The Leviathan has eaten enough. It opens its eyes, and waits for your word.")
			if event.data.has("belly"):
				return Lang.t("The Leviathan eats %d people. It has %d in its belly.") % [count, DictRead.get_int(event.data, "belly")]
			return Lang.t("The Leviathan eats %d people, %d so far. It sleeps on.") % [count, DictRead.get_int(event.data, "given")]
		GameEvent.LEVIATHAN_SWALLOWED:
			var crew: int = DictRead.get_int(event.data, "crew")
			var alive: int = DictRead.get_int(event.data, "alive")
			if mine:
				return Lang.n("The Leviathan swallows %d ship", "The Leviathan swallows %d ships", DictRead.get_int(event.data, "ships")) % DictRead.get_int(event.data, "ships") \
					+ " " + (Lang.t("with %d people. %d of them live, and stand inside it!") % [crew, alive] if alive > 0 else Lang.t("with %d people.") % crew)
			if DictRead.get_int(event.data, "owner") == human:
				return Lang.t("The sea opens at (%d, %d), and your ships are gone. %d of %d live, inside the Leviathan.") % [at.cell.x, at.cell.y, alive, crew]
		GameEvent.LEVIATHAN_TAKEN:
			if mine:
				return Lang.t("The Leviathan is yours: nobody else is left inside it.")
			if DictRead.get_int(event.data, "from") == human:
				return Lang.t("The Leviathan is lost: enemies are alone inside it.")
		GameEvent.LEVIATHAN_STARVES when mine:
			return Lang.t("The Leviathan starves and eats who is inside it. Without food it breaks free in %d months.") % DictRead.get_int(event.data, "months")
		GameEvent.LEVIATHAN_FREE when mine:
			return Lang.t("The Leviathan has broken free, and sleeps again.")
	return ""


## The message for what happens in secret ([Infiltration]); "" for what [param human] does not learn.
static func secret_text(event: GameEvent, human: int) -> String:
	var state: GameState = Game.core.state
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var site: SiteState = state.get_site(DictRead.get_int(event.data, "site"))
	var named: String = TownNames.of(Game.content, site) if site != null else ""
	var mine: bool = DictRead.get_int(event.data, "player") == human
	var hurt_us: bool = DictRead.get_int(event.data, "by", -1) == human
	var cult: String = state.players[DictRead.get_int(event.data, "player")].name
	var some: int = DictRead.get_int(event.data, "count")
	var land: String = RegionInfo.name_of(DictRead.get_int(event.data, "world"), DictRead.get_int(event.data, "region")) if event.data.has("region") else ""
	match event.type:
		GameEvent.CHANGING_CAME when mine:
			return Lang.n("%d person from %s has come to you in the night, and is a Deep One now.", "%d people from %s have come to you in the night, and are Deep Ones now.", some) % [some, land]
		GameEvent.CHANGING_ROSE:
			if mine:
				return Lang.t("%s rises: %d Deep Ones stand beside your commander.") % [land, some]
			if hurt_us:
				return Lang.t("Horror in %s: %d of your people have become monsters, and fight for %s.") % [land, some, cult]
		GameEvent.SITE_SABOTAGED:
			if mine:
				return Lang.t("%s lies in ruins and cannot be used until it is repaired.") % named
			if hurt_us:
				return Lang.t("Somebody set fire to %s in the night. A builder has to repair it. Who did it? Nobody knows.") % named
		GameEvent.CHANGING_FOUND:
			if mine:
				return Lang.t("The ruler of %s has discovered those who are changing: %d of them.") % [land, some]
			if hurt_us:
				return Lang.t("%d people in %s are turning into something else, for %s. Click the region to decide what happens to them.") % [some, land, cult]
		GameEvent.CHANGING_PURGED:
			if mine:
				return (Lang.t("%d of your changing were driven out of %s. They come to you.") if DictRead.get_bool(event.data, "out") else Lang.t("%d of your changing were killed in %s.")) % [some, land]
		GameEvent.VEIL_PIERCED when mine:
			return Lang.t("Somebody walked into your veiled army at (%d, %d), and sees it until the month ends.") % [at.cell.x, at.cell.y]
		GameEvent.DOCK_FOUND:
			if mine:
				return Lang.t("Your hidden dock at (%d, %d) has been found. Everybody sees it now.") % [at.cell.x, at.cell.y]
			if hurt_us:
				return Lang.t("At (%d, %d) your people stumbled upon a dock nobody had seen before. It belongs to %s.") % [at.cell.x, at.cell.y, cult]
		GameEvent.STRANGER_FELT:
			if mine:
				return Lang.t("The ruler of %s feels that somebody is there, but not who.") % land
			if hurt_us:
				return Lang.t("Somebody unknown wins influence in %s. Nobody has seen anyone.") % land
		GameEvent.AGENT_HID when mine:
			return Lang.t("He takes a room in %s, and a new name.") % named
		GameEvent.SECRET_SITE_FOUND:
			if mine:
				return Lang.t("Your %s at (%d, %d) has been discovered. Everybody knows of it now.") % [named, at.cell.x, at.cell.y]
			if hurt_us:
				return Lang.t("Your people have found something at (%d, %d): a %s of %s.") % [at.cell.x, at.cell.y, named, cult]
		GameEvent.AGENT_FOUND:
			var hunters: int = DictRead.get_int(event.data, "hunters")
			if mine and not DictRead.get_bool(event.data, "fled"):
				return Lang.t("Your cultist in %s was discovered, and is dead.") % named
			if mine:
				return Lang.t("Your cultist in %s was discovered. He got out.") % named + (" " + Lang.t("%d armed people hunt him!") % hunters if hunters > 0 else "")
			if hurt_us and DictRead.get_bool(event.data, "fled"):
				return Lang.t("A cultist of %s hid in %s. He got out, and %d of your people hunt him. They go home after some months.") % [cult, named, hunters]
			if hurt_us:
				return Lang.t("A cultist of %s hid in %s. Your people killed him.") % [cult, named]
		GameEvent.TOWN_RISES:
			var count: int = DictRead.get_int(event.data, "count")
			if mine:
				return Lang.t("%s rises: %d people with knives come out of their houses.") % [named, count]
			if hurt_us:
				return Lang.t("Treason! In the night %d people of %s have taken up arms, for %s.") % [count, named, cult]
	return ""


## The message for a fleet at a false light ([Cult]); "" for what is not [param human]'s.
static func light_text(event: GameEvent, human: int) -> String:
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var mine: bool = DictRead.get_int(event.data, "player") == human
	if not mine and DictRead.get_int(event.data, "owner") != human:
		return ""
	match event.type:
		GameEvent.FLEET_LURED:
			return (Lang.t("A fleet follows your false light, at (%d, %d).") if mine
				else Lang.t("Your fleet at (%d, %d) follows a light on the coast, and nobody on board wants to turn away.")) % [at.cell.x, at.cell.y]
		GameEvent.FLEET_WOKE:
			return (Lang.t("The fleet at (%d, %d) has seen through your false light.") if mine
				else Lang.t("Your fleet at (%d, %d) wakes: the light was false. Away from here!")) % [at.cell.x, at.cell.y]
	return Lang.t("A fleet breaks on the rocks below your false light: %d captives.") % DictRead.get_int(event.data, "count") if mine \
		else Lang.t("Your fleet at (%d, %d) breaks on the rocks below the light. Nobody comes home.") % [at.cell.x, at.cell.y]


## While the player chooses where a building goes, the message line tells how.
func _on_placing() -> void:
	_on_hover(_hovered)
	if map_view.placing >= 0:
		show_message(Lang.t("Click a coloured tile: the builder goes there and builds.   Shift+click: plan several   Right click: done"))
		_message_time = 1000000.0
	else:
		_message_time = minf(_message_time, 0.01)


## The message for the player about a rebellion against them ([Rebellions]).
func rebellion_text(event: GameEvent) -> String:
	var place: Vector2i = Vector2i(DictRead.get_int(event.data, "world"), DictRead.get_int(event.data, "region", -1))
	var called: String = RegionInfo.name_of(place.x, place.y) if place.y >= 0 else ""
	var at: Vector2i = WorldPos.from_dict(DictRead.get_dict(event.data, "pos")).cell if event.data.has("pos") else Vector2i.ZERO
	var count: int = DictRead.get_int(event.data, "count")
	match event.type:
		GameEvent.REBELLION_STARTED:
			var class_named: String = Game.content.classes.of(Game.core.state.players[DictRead.get_int(event.data, "player")].faction_id, DictRead.get_string(event.data, "class")).name
			if DictRead.get_string(event.data, "class") == ClassesDef.ELITES:
				return Lang.t("Rebellion in %s! %d elites turn against you with %d hired men. They hide near by and will raid your sites where the guards are weak.") % [called, count, DictRead.get_int(event.data, "men")]
			if DictRead.get_string(event.data, "class") == ClassesDef.LEADERS:
				return Lang.t("Treason! %s wants your throne and raises a camp in %s. %d of your soldiers follow, with %d hired men.") % [ThroneWindow.called(DictRead.get_string(event.data, "chief")), called, count, DictRead.get_int(event.data, "men")] \
					+ (" " + Lang.n("%d leader rebels in all.", "%d leaders rebel in all.", DictRead.get_int(event.data, "leaders")) % DictRead.get_int(event.data, "leaders") if DictRead.get_int(event.data, "leaders") > 1 else "")
			var seized: int = DictRead.get_int(event.data, "sites")
			var told: String = Lang.n("Rebellion in %s! %d %s take up arms against you in %d band.", "Rebellion in %s! %d %s take up arms against you in %d bands.", DictRead.get_int(event.data, "bands")) % [called, count, class_named, DictRead.get_int(event.data, "bands")]
			if seized > 0:
				told += " " + Lang.n("They seize %d of your sites.", "They seize %d of your sites.", seized) % seized
			if DictRead.get_int(event.data, "camp", -1) >= 0:
				told += " " + Lang.t("Their camp is at (%d, %d).") % [at.x, at.y]
			return told
		GameEvent.REBELLION_ENDED:
			if DictRead.get_bool(event.data, "free"):
				return Lang.t("The people who had made %s their own are beaten.") % called
			if DictRead.get_string(event.data, "class") == ClassesDef.SLAVES:
				match DictRead.get_string(event.data, "outcome"):
					Rebellions.BEATEN:
						return Lang.t("The rebellion of the slaves is beaten. The last %d are slaves again.") % DictRead.get_int(event.data, "returned")
					Rebellions.APPEASED:
						return Lang.t("The slaves are free: %d become commoners, and %d of them move away.") % [DictRead.get_int(event.data, "freed"), DictRead.get_int(event.data, "left")]
					Rebellions.WON:
						return Lang.t("The slaves have won: they are free, and %s belongs to them. They will defend it.") % called
			if DictRead.get_string(event.data, "class") == ClassesDef.SOLDIERS:
				match DictRead.get_string(event.data, "outcome"):
					Rebellions.BEATEN:
						return Lang.t("The soldiers' rebellion in %s is beaten. The last %d lay down their arms.") % [called, DictRead.get_int(event.data, "returned")]
					Rebellions.WON:
						return Lang.t("The rebel soldiers have won: %s is theirs. They make no peace and will raid your regions beside it.") % called
			if DictRead.get_string(event.data, "class") == ClassesDef.LEADERS:
				match DictRead.get_string(event.data, "outcome"):
					Rebellions.BEATEN:
						return Lang.t("The rebellion of your leaders in %s is beaten.") % called
					Rebellions.APPEASED:
						return Lang.t("The rebel leaders take your gold and serve you again with their armies.") if DictRead.get_bool(event.data, "landless") \
							else Lang.t("%s belongs to the rebel leaders now. They keep peace with you for %d months.") % [called, Game.content.rebellions.kinds[ClassesDef.LEADERS].peace]
			if DictRead.get_string(event.data, "class") == ClassesDef.ELITES:
				match DictRead.get_string(event.data, "outcome"):
					Rebellions.BEATEN:
						return Lang.t("The rebellion of the elites of %s is beaten: %d of them come home.") % [called, DictRead.get_int(event.data, "returned")] + _got_back(event)
					Rebellions.APPEASED:
						return Lang.t("The elites of %s have what they want: %d of them come home.") % [called, DictRead.get_int(event.data, "returned")] + _got_back(event)
				return Lang.t("The rebel elites of %s find nothing of yours to rob any more and scatter.") % called
			match DictRead.get_string(event.data, "outcome"):
				Rebellions.BEATEN:
					return Lang.t("The rebellion in %s is beaten. The last %d rebels go home.") % [called, DictRead.get_int(event.data, "returned")]
				Rebellions.APPEASED:
					return Lang.t("The rebels of %s have what they want: %d of them go home.") % [called, DictRead.get_int(event.data, "returned")]
				Rebellions.WON:
					return Lang.t("The rebels have won: %s belongs to its people now, and they will defend it.") % called
			return Lang.t("The rebels of %s no longer fight you: you do not rule there any more.") % called
		GameEvent.REBELLION_LASTS:
			if DictRead.get_bool(event.data, "raids") and DictRead.get_string(event.data, "class") == ClassesDef.ELITES:
				return Lang.t("The elites of %s have raided you for a year: they ride farther now, and others may rise up too.") % called
			if DictRead.get_bool(event.data, "raids"):
				return Lang.t("The rebellion in %s has lasted a year: its rebels start to raid the regions beside it, and others may rise up too.") % called
			return Lang.t("The rebellion in %s goes on: unrest spreads to all your other people, more every month.") % called
		GameEvent.THRONE_HELD:
			return Lang.n("The usurper holds your home! In %d month the throne is theirs. Take it back!", "The usurper holds your home! In %d months the throne is theirs. Take it back!", DictRead.get_int(event.data, "months")) % DictRead.get_int(event.data, "months")
		GameEvent.USURPED:
			return Lang.t("%s took your throne.") % ThroneWindow.called(DictRead.get_string(event.data, "def"))
		GameEvent.PEACE_OVER:
			return Lang.t("The lords of %s no longer keep peace with you.") % called
		GameEvent.LEADER_JUDGED:
			var judged: String = ThroneWindow.called(DictRead.get_string(event.data, "def"))
			if not DictRead.get_bool(event.data, "spared"):
				return Lang.t("%s is executed. Your other leaders are less loyal now.") % judged
			var changed: TraitDef = Game.content.get_trait(DictRead.get_string(event.data, "trait"))
			return Lang.t("%s serves you again (%s).") % [judged, changed.name if changed != null else ""]
		GameEvent.SOLDIERS_DESERTED:
			return Lang.n("%d soldier in %s deserts to the rebels.", "%d soldiers in %s desert to the rebels.", count) % [count, called]
		GameEvent.REBELS_PLUNDERED:
			var robbed: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
			var goods: Dictionary[String, int] = _taken(event)
			var where: String = TownNames.of(Game.content, robbed) if robbed != null else Lang.t("a site")
			return Lang.t("Rebels plunder your %s at (%d, %d): %s.") % [where, at.x, at.y, Economy.describe(goods) if not goods.is_empty() else Lang.t("there was nothing to take")] \
				+ (" " + Lang.n("They carry off %d of your people.", "They carry off %d of your people.", DictRead.get_int(event.data, "people")) % DictRead.get_int(event.data, "people") if DictRead.get_int(event.data, "people") > 0 else "")
		GameEvent.CAPTIVES_SOLD:
			return Lang.n("Rebel elites sell %d of your people. They still hold %d.", "Rebel elites sell %d of your people. They still hold %d.", count) % [count, DictRead.get_int(event.data, "left")]
		GameEvent.LOOT_RECOVERED:
			return (Lang.t("You beat a band of rebel elites.") if DictRead.get_int(event.data, "victor") == DictRead.get_int(event.data, "player") else Lang.t("Somebody beat a band of rebel elites.")) + _got_back(event)
		GameEvent.REBELS_FLED:
			return Lang.n("%d beaten rebel flees to the others.", "%d beaten rebels flee to the others.", count) % count
		GameEvent.REBELS_GAVE_UP:
			return Lang.n("%d rebel gives up and goes home.", "%d rebels give up and go home.", count) % count
		GameEvent.REBEL_CAMP_DESTROYED:
			return Lang.t("You destroyed the rebels' camp at (%d, %d).") % [at.x, at.y]
		GameEvent.PROMISE_KEPT:
			return Lang.t("The people of %s see that you kept your promise.") % called
	return Lang.t("You broke your promise to the people of %s: they are ready to rise up again.") % called


## What was taken or given back, by resource.
static func _taken(event: GameEvent) -> Dictionary[String, int]:
	var goods: Dictionary[String, int] = {}
	for good: Variant in DictRead.get_dict(event.data, "taken"):
		goods[str(good)] = DictRead.get_int(DictRead.get_dict(event.data, "taken"), str(good))
	return goods


## Who comes home and what the player gets back from rebel elites; "" for nothing.
static func _got_back(event: GameEvent) -> String:
	var told: String = ""
	var people: int = DictRead.get_int(event.data, "people")
	if people > 0:
		told += " " + Lang.n("%d of your people is free again.", "%d of your people are free again.", people) % people
	var goods: Dictionary[String, int] = _taken(event)
	if not goods.is_empty() and DictRead.get_int(event.data, "victor", DictRead.get_int(event.data, "player")) == DictRead.get_int(event.data, "player"):
		told += " " + Lang.t("You get back %s.") % Economy.describe(goods)
	return told


## Whether player [param id] is a seat of rebels.
static func _are_rebels(id: int) -> bool:
	return id >= 0 and id < Game.core.state.players.size() and Game.core.state.players[id].rebellion != null


## The message for people who left a region that has a new master ([method Migration.flee]); [param mine]: to the player.
func fled_text(event: GameEvent, mine: bool) -> String:
	var called: String = RegionInfo.name_of(DictRead.get_int(event.data, "world"), DictRead.get_int(event.data, "region"))
	var people: int = DictRead.get_int(event.data, "people")
	var elites: int = DictRead.get_int(event.data, "elites")
	if mine:
		return Lang.t("%s is lost. Loyal to you, %d commoners and %d Elites flee to your other regions.") % [called, people, elites]
	return Lang.t("%s obeys you now, but %d commoners and %d Elites fled to their old ruler.") % [called, people, elites]


## The message for a settlement that begins to grow or has grown ([GrowCommand]).
func growing_text(event: GameEvent) -> String:
	var site: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
	var cell: Vector2i = site.pos.cell if site != null else Vector2i.ZERO
	if event.type == GameEvent.SITE_GREW and site != null and not site.name.is_empty():
		return Lang.t("%s (%d, %d) has grown: it is a %s now, called %s.") % [Game.content.get_site(DictRead.get_string(event.data, "from")).name, cell.x, cell.y,
			Game.content.get_site(site.def_id).name, site.name]
	if event.type == GameEvent.SITE_GREW:
		return Lang.t("%s (%d, %d) has grown: it is a %s now.") % [Game.content.get_site(DictRead.get_string(event.data, "from")).name, cell.x, cell.y,
			Game.content.get_site(site.def_id).name if site != null else ""]
	var months: int = DictRead.get_int(event.data, "months")
	return Lang.n("%s (%d, %d) will be a %s in %d month.", "%s (%d, %d) will be a %s in %d months.", months) % [
		Game.content.get_site(site.def_id).name if site != null else "", cell.x, cell.y, Game.content.get_site(DictRead.get_string(event.data, "to")).name, months]


## The message for a site that rumbles, erupted or ran dry ([Perils]).
func site_text(event: GameEvent, site: SiteState) -> String:
	var called: String = TownNames.of(Game.content, site)
	match event.type:
		GameEvent.SITE_RUMBLES:
			return Lang.t("%s (%d, %d) rumbles: it will erupt at the end of this month. Get your armies away.") % [called, site.pos.cell.x, site.pos.cell.y]
		GameEvent.SITE_ERUPTED:
			return Lang.t("%s (%d, %d) erupts and burns everything around it.") % [called, site.pos.cell.x, site.pos.cell.y]
	return Lang.t("%s (%d, %d) has run dry.") % [called, site.pos.cell.x, site.pos.cell.y]


## The message for an army the land hurt ([Perils], burning ground).
func worn_text(event: GameEvent) -> String:
	var place: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var told: String = Lang.t("Burning ground hurts your army at (%d, %d).")
	match DictRead.get_string(event.data, "why"):
		"cold":
			told = Lang.t("The cold wears down your army at (%d, %d).")
		"fire":
			told = Lang.t("The heat wears down your army at (%d, %d).")
		"pressure":
			told = Lang.t("The weight of the deep sea wears down your army at (%d, %d).")
		"dry":
			told = Lang.t("The land dries out your Naga at (%d, %d): they need the sea.")
		"eaten":
			told = Lang.t("Something here eats your people, at (%d, %d).")
		"salt":
			told = Lang.t("Away from the sea the Herald withers, at (%d, %d).")
		"drowning":
			told = Lang.t("Your army at (%d, %d) has run out of air and drowns: it must come up at once.")
		"water":
			told = Lang.t("Soldiers of yours are in the water at (%d, %d) and drown: get them ashore.")
		"siren":
			told = Lang.t("The song of the Sirens lures your army off its path, to (%d, %d).")
		"eruption":
			told = Lang.t("The eruption burns your army at (%d, %d).")
		"thaw":
			told = Lang.t("The ice breaks under your army: it struggles ashore at (%d, %d).")
	told = told % [place.cell.x, place.cell.y]
	var lost: int = DictRead.get_int(event.data, "lost")
	if lost > 0:
		told += " " + Lang.n("%d unit died.", "%d units died.", lost) % lost
	return told


## The message for the Senate meeting soon or having met ([Senate]).
func senate_text(event: GameEvent, human: int) -> String:
	var lord: PlayerState = Game.core.state.players[DictRead.get_int(event.data, "by")]
	var def: SenateDef = Game.content.get_faction(lord.faction_id).senate
	var proposal: SenateDef.Proposal = def.proposal(DictRead.get_string(event.data, "proposal"))
	var what: String = proposal.name if proposal != null else ""
	if event.type == GameEvent.SENATE_SOON:
		return Lang.t("The Senate meets in month %d to vote on %s: bring your senator to the Capitolum.") % [
			DictRead.get_int(event.data, "at"), what]
	var came: bool = DictRead.get_array(event.data, "attended").has(human)
	var told: String = Lang.t("The Senate met, and you were there.") if came else Lang.t("The Senate met without you: you lose favor.")
	match DictRead.get_string(event.data, "outcome"):
		"passed":
			told += " " + Lang.t("%s passed, %d to %d.") % [what, DictRead.get_int(event.data, "for"), DictRead.get_int(event.data, "against")]
		"vetoed":
			told += " " + Lang.t("%s passed, but the Kaiser vetoed it.") % what
		_:
			told += " " + Lang.t("%s was rejected, %d to %d.") % [what, DictRead.get_int(event.data, "for"), DictRead.get_int(event.data, "against")]
	return told


## The message for a decree issued or ended ([Decrees]).
func decree_text(event: GameEvent) -> String:
	var decree: DecreeState = DecreeState.from_dict(DictRead.get_dict(event.data, "decree"))
	var what: String = Decrees.describe(Game.content, Game.core.state, decree)
	if event.type == GameEvent.DECREE_ISSUED:
		return Lang.t("The Kaiser decrees: %s, within %d months.") % [what, decree.until - decree.issued]
	var doer: int = DictRead.get_int(event.data, "player", -1)
	var by_whom: String = _owner_name(doer) if doer >= 0 else ""
	match DictRead.get_string(event.data, "outcome"):
		"done":
			return Lang.t("%s carried out the Kaiser's decree.") % by_whom
		"kept":
			return Lang.t("The Kaiser's decree of peace is over.")
		"broken":
			return Lang.t("%s broke the Kaiser's decree of peace.") % by_whom
		"lapsed":
			return Lang.t("The Kaiser's decree lapsed unfulfilled: every senator loses favor.")
	return Lang.t("The Kaiser's decree is void: its target is gone.")


func toggle_imperial() -> void:
	_imperial.toggle()


## What a change of relation ([constant GameEvent.RELATION_CHANGED]) means for [param viewer], or "" when it is
## not one of the two players: "Dusk Conclave declared war on you.", "You are now neutral with Dusk Conclave."
static func relation_text(data: Dictionary, viewer: int) -> String:
	var pair: Array = DictRead.get_array(data, "players")
	if pair.size() != 2:
		return ""
	var first: int = roundi(DictRead.to_float(pair[0], -1.0))
	var second: int = roundi(DictRead.to_float(pair[1], -1.0))
	if viewer != first and viewer != second:
		return ""
	var other: int = second if viewer == first else first
	if other < 0 or other >= Game.core.state.players.size():
		return ""
	var other_name: String = Game.core.state.players[other].name
	var by: int = DictRead.get_int(data, "by", -1)
	if DictRead.get_string(data, "why") == "war":
		return Lang.t("You declared war on %s.") % other_name if by == viewer else Lang.t("%s declared war on you.") % other_name
	return Lang.t("You are now %s with %s.") % [RelationsPanel.level_name(DictRead.get_string(data, "to")), other_name]


## The warning about independents ([Bands]) going to attack something of [param viewer]'s when the month ends; "" when it
## is nothing of theirs.
func _threat_text(data: Dictionary, viewer: int) -> String:
	var army: ArmyState = Game.core.state.get_army(DictRead.get_int(data, "army"))
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(data, "target"))
	if army == null or (army.band == null and not _are_rebels(army.owner)):
		return ""
	var who: String = Bands.name_of(Game.content, army) if army.band != null else _owner_name(army.owner)
	var site: SiteState = Game.core.state.site_at(at)
	if site != null and site.owner == viewer:
		return Lang.t("%s are about to attack your %s (%d, %d): the battle is fought when this month ends.") % [
			who, TownNames.of(Game.content, site), at.cell.x, at.cell.y]
	for other: ArmyState in Game.core.state.armies_at(at):
		if other.owner == viewer:
			return Lang.t("%s are about to attack your army at (%d, %d): the battle is fought when this month ends.") % [
				who, at.cell.x, at.cell.y]
	return ""


## The news about the rulers of an NPC faction ([Dynasty]) and its lost treasure ([Relics]) for [param viewer]; "" when they never heard of
## that faction: they have seen none of its places.
static func dynasty_text(event: GameEvent, viewer: int) -> String:
	var state: GameState = Game.core.state
	var seat: PlayerState = state.players[DictRead.get_int(event.data, "faction")]
	var by: int = DictRead.get_int(event.data, "by", -1)
	if seat.id == viewer:
		# The line of a queen who married into their own faction.
		var left: int = DictRead.get_int(event.data, "heirs")
		return Lang.n("Your Queen is dead. %d princess is left to follow her.", "Your Queen is dead. %d princesses are left to follow her.", left) % left \
			if event.type == GameEvent.QUEEN_FELL else Lang.t("A princess of yours has been crowned Queen.")
	if by != viewer and not state.sites.values().any(func(site: SiteState) -> bool:
			return Game.content.get_site(site.def_id) != null and Game.content.get_site(site.def_id).faction == seat.faction_id and Sight.explored(state, viewer, site.pos)):
		return ""
	var heirs: int = DictRead.get_int(event.data, "heirs")
	match event.type:
		GameEvent.QUEEN_FELL:
			return Lang.n("The Queen of %s is dead. %d princess is left to follow her.", "The Queen of %s is dead. %d princesses are left to follow her.", heirs) % [seat.name, heirs]
		GameEvent.QUEEN_CROWNED:
			return Lang.t("%s have crowned a new Queen.") % seat.name if heirs > 0 else Lang.t("%s have crowned a new Queen, the last of her line.") % seat.name
		GameEvent.QUEEN_TRAVELS:
			var temple: SiteState = state.get_site(DictRead.get_int(event.data, "to"))
			return Lang.t("The Queen of %s has left her palace for the %s. Much of the palace guard goes with her.") % [seat.name, TownNames.of(Game.content, temple)] if temple != null else ""
		GameEvent.DYNASTY_FELL:
			return Lang.t("The Queen and every princess are dead: %s have fallen.") % seat.name
	var item: ItemDef = Game.content.get_item(DictRead.get_string(event.data, "item"))
	if by == viewer:
		return Lang.t("The %s is home. %s will never forget what you did for them.") % [item.name, seat.name]
	return Lang.t("%s have found the %s and brought it home.") % [seat.name, item.name] if by == seat.id else Lang.t("%s brought the %s home to %s.") % [state.players[by].name if by >= 0 else "", item.name, seat.name]


## The news of merchants ([Merchants]) for the player they concern.
static func trade_text(event: GameEvent) -> String:
	var site: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
	var place: String = TownNames.of(Game.content, site) if site != null else ""
	match event.type:
		GameEvent.MERCHANTS_PAID:
			return Lang.t("Merchants trade in %s: %d gold for you.") % [place, DictRead.get_int(event.data, "gold")]
		GameEvent.CARAVAN_HOME:
			var goods: Dictionary[String, int] = {}
			var held: Dictionary = DictRead.get_dict(event.data, "goods")
			for good: Variant in held:
				goods[str(good)] = DictRead.get_int(held, str(good))
			return Lang.t("Your caravan is back at the %s and brings %s.") % [place, Economy.describe(goods)]
		GameEvent.CARAVAN_RAISED:
			return Lang.t("Your caravan is ready and sets out next month.")
		GameEvent.MERCHANTS_BACK:
			return Lang.t("The Merchant Guild has forgiven you. Its merchants come to you again.")
	return Lang.t("You took the %s from the merchants. Their guild trades with you no more.") % place


## The news of deals with the pirates ([Pirates]) for the player who made them.
static func pirate_text(event: GameEvent) -> String:
	var until: int = DictRead.get_int(event.data, "until")
	match event.type:
		GameEvent.PIRATES_PAID:
			return Lang.t("The pirates take your gold and leave you alone until %s, Year %d.") % [Game.content.month_for_turn(until).name, Game.content.year_for_turn(until)]
		GameEvent.PIRATES_HIRED:
			return Lang.t("The pirates take your gold. Until %s, Year %d they go for %s.") % [Game.content.month_for_turn(until).name, Game.content.year_for_turn(until),
				Game.core.state.players[DictRead.get_int(event.data, "against")].name]
		GameEvent.SLAVES_BOUGHT:
			var count: int = DictRead.get_int(event.data, "count")
			if Cult.of(Game.content, Game.core.state.players[DictRead.get_int(event.data, "player")]) != null:
				return Lang.n("The pirates bring you %d captive.", "The pirates bring you %d captives.", count) % count
			return Lang.n("You bought %d slave from the pirates.", "You bought %d slaves from the pirates.", count) % count
	return Lang.t("You attacked the pirates: your peace with them is over.") if DictRead.get_bool(event.data, "broken") \
		else Lang.t("The peace you paid the pirates for is over. They come again, unless you pay again.")


## The news of how an NPC faction guards its land and lives in it ([Heartland], [Alarm], [Caravans], [Settlers]) for [param viewer]; "" when it does not
## concern them and they do not see it.
static func realm_text(event: GameEvent, viewer: int) -> String:
	var state: GameState = Game.core.state
	if event.type == GameEvent.BAND_ROBBED:
		var from: SiteState = state.get_site(DictRead.get_int(event.data, "home", -1))
		if DictRead.get_int(event.data, "player") != viewer:
			if from == null or from.owner != viewer or from.larder == SiteState.NO_LARDER:
				return ""
			var left: int = maxi(from.larder, 0)
			return Lang.n("The kelp caravan of %s was robbed. It has food for %d more month, then your store must feed it.",
				"The kelp caravan of %s was robbed. It has food for %d more months, then your store must feed it.", left) % [TownNames.of(Game.content, from), left]
		var goods: Dictionary[String, int] = {}
		var held: Dictionary = DictRead.get_dict(event.data, "goods")
		for good: Variant in held:
			goods[str(good)] = DictRead.get_int(held, str(good))
		var robbed: String = Lang.t("%s were robbed: %s.") % [Game.content.bands[DictRead.get_string(event.data, "band")].name, Economy.describe(goods)]
		var home: SiteState = state.get_site(DictRead.get_int(event.data, "home", -1))
		if home == null or home.larder == SiteState.NO_LARDER:
			return robbed
		var months: int = maxi(home.larder, 0)
		return robbed + " " + Lang.n("%s has food for %d more month.", "%s has food for %d more months.", months) % [TownNames.of(Game.content, home), months]
	var seat: PlayerState = state.players[DictRead.get_int(event.data, "faction")]
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var site: SiteState = state.get_site(DictRead.get_int(event.data, "site", -1))
	var place: String = TownNames.of(Game.content, site) if site != null else ""
	match event.type:
		GameEvent.TRESPASS:
			if DictRead.get_int(event.data, "owner") != viewer:
				return ""
			match DictRead.get_string(event.data, "why"):
				"warned":
					return Lang.t("%s tell your army at (%d, %d): turn around and leave. If it goes farther in, you are their enemy.") % [seat.name, at.cell.x, at.cell.y]
				"sacred":
					return Lang.t("Your army at (%d, %d) came too near to a sacred place: you are an enemy of %s now.") % [at.cell.x, at.cell.y, seat.name]
			return Lang.t("Your army at (%d, %d) did not listen to the warning: you are an enemy of %s now.") % [at.cell.x, at.cell.y, seat.name]
		GameEvent.ALARM_RAISED:
			if DictRead.get_int(event.data, "against") != viewer or site == null:
				return ""
			return Lang.t("%s raise the alarm against your army at (%d, %d): they gather at %s (%d, %d).") % [seat.name, at.cell.x, at.cell.y, place, site.pos.cell.x, site.pos.cell.y]
		GameEvent.PLACE_STARVES:
			if seat.id == viewer:
				return Lang.t("%s (%d, %d) has no kelp left: your store must feed its people now.") % [place, at.cell.x, at.cell.y] if site != null and site.larder == 0 else ""
			return Lang.t("The people of %s (%d, %d) begin to starve.") % [place, at.cell.x, at.cell.y] if site != null and site.larder == 0 and Sight.explored(state, viewer, at) else ""
		GameEvent.PLACE_FLED:
			var to: SiteState = state.get_site(DictRead.get_int(event.data, "to", -1))
			if (DictRead.get_int(event.data, "by") != viewer and not Sight.sees(Game.content, state, viewer, at)) or to == null:
				return ""
			var folk: int = DictRead.get_int(event.data, "folk")
			return Lang.n("%d person flees from %s to %s.", "%d people flee from %s to %s.", folk) % [folk, place, TownNames.of(Game.content, to)]
	return Lang.t("%s have rebuilt %s (%d, %d).") % [seat.name, place, at.cell.x, at.cell.y] if Sight.explored(state, viewer, at) else ""


## The news that an independent people pays the player back ([Vengeance]).
static func vengeance_text(event: GameEvent) -> String:
	var seat: String = Game.core.state.players[DictRead.get_int(event.data, "faction")].name
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var count: int = DictRead.get_int(event.data, "count")
	match DictRead.get_string(event.data, "what"):
		"hunters":
			return Lang.t("%s will not let you rob them any longer: they gather hunters, who search the sea for you.") % seat
		"raid":
			return Lang.t("%s have had enough of you: their warriors set out for your coast.") % seat
		"ashore":
			return Lang.t("%d warriors of %s climb out of the sea at (%d, %d)! The land dries them out: they cannot stay for long.") % [count, seat, at.cell.x, at.cell.y]
	return Lang.t("The warriors of %s turn back to the sea.") % seat


## What came of an item that was used up; the map goes to the place a treasure map shows.
func _used_text(event: GameEvent) -> String:
	if event.data.has("found"):
		return Lang.t("You dig and find something!") if DictRead.get_bool(event.data, "found") else Lang.t("You dig and find nothing.")
	if event.data.has("pos"):
		var place: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
		map_view.go_to(place)
		return Lang.t("The map shows a treasure buried at (%d, %d). It takes a shovel to dig it up.") % [place.cell.x, place.cell.y]
	var was: UnitDef = Game.content.get_unit(DictRead.get_string(event.data, "unit_def"))
	return Lang.t("Now a commander: %s.") % (was.name if was != null else "")


## The message for what happens in a cult ([Cult]).
static func cult_text(event: GameEvent) -> String:
	var count: int = DictRead.get_int(event.data, "count")
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	match event.type:
		GameEvent.CAPTIVES_TAKEN:
			return Lang.n("Your army drags off %d captive.", "Your army drags off %d captives.", count) % count
		GameEvent.POOL_SPAWNED:
			var made: Dictionary = DictRead.get_dict(event.data, "units")
			var came: PackedStringArray = PackedStringArray()
			for unit_id: Variant in made:
				came.append("%d x %s" % [DictRead.get_int(made, str(unit_id)), Game.content.get_unit(str(unit_id)).name])
			return Lang.t("%d captives go into the pool. Out of it come: %s.") % [count, ", ".join(came)]
		GameEvent.FLESH_WOVEN:
			return Lang.t("%d Deep Ones go into the loom, and one comes out: %s.") % [count, Game.content.get_unit(DictRead.get_string(event.data, "unit")).name]
		GameEvent.DREAMT:
			var dreamt: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
			return Lang.t("A sleeper dreams of a place he never saw: %s, at (%d, %d).") % [
				Game.content.get_site(dreamt.def_id).name if dreamt != null else Lang.t("a ruin"), at.cell.x, at.cell.y]
		GameEvent.STARS_ASK:
			return Lang.t("The stars have moved: they ask the pool at (%d, %d) for %d captives.") % [at.cell.x, at.cell.y, count]
		GameEvent.RUINS_SEARCHED:
			var relic: ItemDef = Game.content.get_item(DictRead.get_string(event.data, "item"))
			return Lang.t("The Herald has searched the ruins all month and found nothing.") if relic == null \
				else Lang.t("The Herald has found it in the ruins: %s. Open his equipment and let him use it.") % relic.name
		GameEvent.STARS_READ:
			var phase: String = DictRead.get_string(event.data, "phase")
			return Lang.t("The Deep One looks up for a long time. The stars tell it nothing.") if phase.is_empty() else RitualMenu.phase_text(phase, DictRead.get_int(event.data, "months"))
		GameEvent.OFFERING_ANSWERED:
			var given: TraitDef = Game.content.get_trait(DictRead.get_string(event.data, "trait"))
			var answer: String = Lang.t("The god takes the Offering and is silent.")
			if given != null:
				answer = (Lang.t("The god blesses the Herald: %s.") if DictRead.get_bool(event.data, "good") else Lang.t("The god curses the Herald: %s.")) % given.name
			return (Lang.t("The god hungers no more.") + " " if DictRead.get_bool(event.data, "fed") else "") + answer
		GameEvent.GOD_TOOK_BACK:
			var lost: TraitDef = Game.content.get_trait(DictRead.get_string(event.data, "trait"))
			return Lang.t("The god has waited too long for another Offering and takes a blessing back: %s.") % lost.name if lost != null \
				else Lang.t("The god has waited too long for another Offering, but the Herald has no blessing to lose.")
		GameEvent.ANCIENTS_JOINED:
			return Lang.n("%d of the ancient Deep Ones knew the Herald and follows him now.", "%d of the ancient Deep Ones knew the Herald and follow him now.", count) % count
		GameEvent.DEEP_ANSWERED:
			if DictRead.get_string(event.data, "answer") == CallingDef.FISH:
				return Lang.t("Only a swarm of fish answers the call: %d food.") % DictRead.get_int(event.data, "food")
			var answered: String = Lang.t("The deep answers: %d x %s join the army.") % [count, Game.content.get_unit(DictRead.get_string(event.data, "unit")).name]
			var waiting: int = DictRead.get_int(event.data, "left")
			return answered if waiting == 0 else answered + " " + Lang.n("%d of them waits here: nobody can lead it.", "%d of them wait here: nobody can lead them.", waiting) % waiting
		GameEvent.RITE_BROKEN:
			return Lang.t("The ritual is broken off. Nobody stands up again.")
		GameEvent.GHOULS_ROSE:
			var died: int = DictRead.get_int(event.data, "died")
			if died < 0:
				return Lang.n("%d of the dead stands up again: a ghoul.", "%d of the dead stand up again: ghouls.", count) % count
			return Lang.n("The ritual is done: %d ghoul stands up.", "The ritual is done: %d ghouls stand up.", count) % count \
				+ (" " + Lang.n("%d only died.", "%d only died.", died) % died if died > 0 else "")
		GameEvent.LOST_JOINED:
			return Lang.n("%d enemy lost his mind in battle. He is a Deep One now and fights for you.", "%d enemies lost their minds in battle. They are Deep Ones now and fight for you.", count) % count
		GameEvent.CULTIST_MADE:
			return Lang.t("%d captives die, and one stands up again: %s.") % [count, Game.content.get_unit(DictRead.get_string(event.data, "unit")).name]
		GameEvent.CULTIST_RITE:
			var into: UnitDef = Game.content.get_unit(DictRead.get_string(event.data, "unit"))
			if into != null:
				return Lang.t("After %d sacrifices the deep answers him: he is a %s now.") % [count, into.name]
			return Lang.t("The deep is silent. He has sacrificed %d so far.") % count
		GameEvent.ALTAR_FED:
			return Lang.n("%d captive dies on the altar at (%d, %d). The Cube counts.", "%d captives die on the altar at (%d, %d). The Cube counts.", count) % [count, at.cell.x, at.cell.y]
		GameEvent.WATER_TURNED:
			var left: int = DictRead.get_int(event.data, "left")
			return Lang.n("The water has changed %d captive at your dock.", "The water has changed %d captives at your dock.", count) % count \
				+ (" " + Lang.n("It lasts %d month more.", "It lasts %d months more.", left) % left if left > 0 else "")
		GameEvent.HERALD_CHANGED:
			if DictRead.get_bool(event.data, "again"):
				return Lang.t("He opens his eyes, and they are the Herald's. He remembers every ritual. The Cube begins to count anew.")
			var level: int = DictRead.get_int(event.data, "level")
			return Lang.t("The Cube has had enough. The Herald changes: level %d.") % level if level < 3 \
				else Lang.t("The Cube takes it in. The Herald changes: he is a Deep One now, level %d.") % level
		GameEvent.CUBE_LOST:
			var months: int = DictRead.get_int(event.data, "months")
			return Lang.n("The Herald is dead, and the Cube is gone. In %d month it swims up again, at a dock of yours or in the depths. Have a commander there.",
				"The Herald is dead, and the Cube is gone. In %d months it swims up again, at a dock of yours or in the depths. Have a commander there.", months) % months
	return Lang.t("The Cube is back, with your commander at (%d, %d). Open the equipment and let a commander use it: they become the Herald.") % [at.cell.x, at.cell.y]


## The message for people whom the ancient Deep Ones drag off, or who are free again ([Horde]); "" for what the viewer does not see.
static func horde_text(event: GameEvent, viewer: int) -> String:
	var state: GameState = Game.core.state
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var seen: bool = Sight.sees(Game.content, state, viewer, at)
	if event.type == GameEvent.PEOPLE_TAKEN:
		var count: int = DictRead.get_int(event.data, "count")
		if not seen or count <= 0:
			return ""
		if DictRead.get_int(event.data, "by") == viewer:
			return Lang.n("Your army takes %d person captive in %s.", "Your army takes %d people captive in %s.", count) % [
				count, RegionInfo.name_of(DictRead.get_int(event.data, "world"), DictRead.get_int(event.data, "region"))]
		return Lang.n("%s take %d person captive at (%d, %d): %s.", "%s take %d people captive at (%d, %d): %s.", count) % [
			state.players[DictRead.get_int(event.data, "by")].name, count, at.cell.x, at.cell.y, RegionInfo.race_name(DictRead.get_string(event.data, "race"))]
	var freed: Dictionary = DictRead.get_dict(event.data, "freed")
	var all: int = 0
	var who: PackedStringArray = PackedStringArray()
	for race: Variant in freed:
		all += DictRead.get_int(freed, str(race))
		who.append(RegionInfo.race_name(str(race)))
	if all <= 0:
		return ""
	if DictRead.get_int(event.data, "player") == viewer:
		return Lang.n("You set %d captive free (%s). They go home.", "You set %d captives free (%s). They go home.", all) % [all, ", ".join(who)]
	return Lang.n("%d captive is free again at (%d, %d): %s.", "%d captives are free again at (%d, %d): %s.", all) % [all, at.cell.x, at.cell.y, ", ".join(who)] if seen else ""


## The message for Deep Ones who ate people of a region or the dead of a battle ([Hunger]); "" for what [param viewer] does not see.
static func meal_text(event: GameEvent, viewer: int) -> String:
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var food: int = DictRead.get_int(event.data, "food")
	if event.type == GameEvent.DEAD_EATEN:
		return Lang.t("Your Deep Ones eat the fallen enemies: +%d food.") % food if DictRead.get_int(event.data, "player") == viewer else ""
	var count: int = DictRead.get_int(event.data, "count")
	var by: int = DictRead.get_int(event.data, "by")
	var where: String = RegionInfo.name_of(DictRead.get_int(event.data, "world"), DictRead.get_int(event.data, "region"))
	if by == viewer:
		return Lang.n("Your Deep Ones eat %d person in %s: +%d food.", "Your Deep Ones eat %d people in %s: +%d food.", count) % [count, where, food]
	return Lang.n("%s eat %d person in %s.", "%s eat %d people in %s.", count) % [Game.core.state.players[by].name, count, where] if Sight.sees(Game.content, Game.core.state, viewer, at) else ""


## The message for an alarm shell that sounded against the viewer ([Swarm]).
static func swarm_text(event: GameEvent) -> String:
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var who: String = Game.content.bands[DictRead.get_string(event.data, "band")].name
	var sounded: String = Lang.t("%s sounded the alarm at (%d, %d).") % [who, at.cell.x, at.cell.y]
	var groups: int = DictRead.get_int(event.data, "groups")
	if groups == 0:
		return sounded
	return sounded + " " + Lang.n("They come from %d place around. Leave the corals!", "They come from %d places around. Leave the corals!", groups) % groups


## The message for madness that took hold in an army of yours ([Madness]).
static func minds_text(event: GameEvent) -> String:
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var parts: PackedStringArray = PackedStringArray()
	var rose: Dictionary = DictRead.get_dict(event.data, "rose")
	for trait_id: String in Madness.TRAITS:
		var count: int = DictRead.get_int(rose, trait_id)
		if count > 0:
			parts.append(Lang.n("%d unit is now %s.", "%d units are now %s.", count) % [count, Game.content.get_trait(trait_id).name])
	var turned: int = DictRead.get_int(event.data, "turned")
	if turned > 0:
		parts.append((Lang.n("%d is Lost: it became a Deep One and serves you.", "%d are Lost: they became Deep Ones and serve you.", turned) if DictRead.get_bool(event.data, "kept")
			else Lang.n("%d is Lost: it became a Deep One and left you.", "%d are Lost: they became Deep Ones and left you.", turned)) % turned)
	var left: int = DictRead.get_int(event.data, "left")
	if left > 0:
		parts.append(Lang.n("%d walked off toward the Drowned Ruins.", "%d walked off toward the Drowned Ruins.", left) % left)
	return Lang.t("Madness in your army at (%d, %d): %s") % [at.cell.x, at.cell.y, " ".join(parts)]


## Gatherers of an NPC faction settled at a site of yours.
func _blocked_text(event: GameEvent) -> String:
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var site: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
	var months: int = DictRead.get_int(event.data, "months")
	return Lang.n("%s settle at your %s (%d, %d): for %d month all it makes is theirs.", "%s settle at your %s (%d, %d): for %d months all it makes is theirs.", months) % [
		Game.content.bands[DictRead.get_string(event.data, "band")].name, TownNames.of(Game.content, site), at.cell.x, at.cell.y, months]


## What [param viewer] hears about independents who raided a site, came back to a camp or founded one; "" when it does
## not concern them or they do not see it.
func _band_text(event: GameEvent, viewer: int) -> String:
	var kind: BandDef = Game.content.bands[DictRead.get_string(event.data, "band")]
	var at: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
	var site: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
	var named: String = Game.content.get_site(site.def_id).name if site != null else Lang.t("Site")
	match event.type:
		GameEvent.CAMP_RETURNED:
			if DictRead.get_int(event.data, "from", -99) == viewer:
				return Lang.t("%s took back the %s (%d, %d) you left without troops.") % [kind.name, named, at.cell.x, at.cell.y]
			return ""
		GameEvent.CAMP_FOUNDED:
			if Sight.sees(Game.content, Game.core.state, viewer, at):
				return Lang.t("%s: a new %s appeared at (%d, %d).") % [kind.name, named, at.cell.x, at.cell.y]
			return ""
	if DictRead.get_int(event.data, "owner", -99) != viewer:
		return ""
	var parts: PackedStringArray = PackedStringArray([Lang.t("%s raided your %s (%d, %d).") % [kind.name, named, at.cell.x, at.cell.y]])
	var taken: Dictionary[String, int] = _int_dict(DictRead.get_dict(event.data, "taken"))
	var died: int = DictRead.get_int(event.data, "died")
	if not taken.is_empty():
		parts.append(Lang.t("They took: %s.") % Economy.describe(taken))
	if died > 0:
		parts.append(Lang.n("%d person was killed.", "%d people were killed.", died) % died)
	var dragged: int = DictRead.get_int(event.data, "people")
	if dragged > 0:
		parts.append(Lang.n("%d person was dragged off, to be sold as a slave.", "%d people were dragged off, to be sold as slaves.", dragged) % dragged)
	if DictRead.get_bool(event.data, "lost"):
		parts.append(Lang.t("You no longer hold it."))
	return " ".join(parts)


func _owner_name(owner_id: int) -> String:
	if owner_id == GameState.NEUTRAL:
		return Lang.t("Independents")
	if owner_id < 0 or owner_id >= Game.core.state.players.size():
		return Lang.t("Nobody")
	return Game.core.state.players[owner_id].name


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		result[str(key)] = DictRead.get_int(source, str(key))
	return result


func _end_turn() -> void:
	if Game.core != null:
		await Game.begin_end_turn()


## The New game window.
func open_new_game() -> void:
	_new_game()


func _new_game() -> void:
	_new_game_dialog.open()


## One line per player counting months toward a win, above the map.
func _refresh_goal_banner() -> void:
	var state: GameState = Game.core.state
	var lines: PackedStringArray = PackedStringArray()
	for player: PlayerState in state.players:
		if player.eliminated:
			continue
		for goal_id: String in player.goal_months:
			var goal: VictoryDef = Game.content.get_victory(goal_id)
			if goal == null:
				continue
			var held: int = player.goal_months[goal_id]
			if player.id == state.current().id:
				lines.append(Lang.t("You hold %s: %d of %d months. Keep it!") % [goal.name, held, goal.months])
			else:
				lines.append(Lang.t("%s holds %s: %d of %d months. Take one of its sites to stop them!") % [player.name, goal.name, held, goal.months])
	_goal_banner.text = "\n".join(lines)
	_goal_banner.visible = not lines.is_empty()
	_layout.place()


func _save() -> void:
	var error: String = Game.save_game()
	show_message(error if not error.is_empty() else Lang.t("Game saved."))


func _load() -> void:
	var error: String = await Game.begin_loading()
	show_message(error if not error.is_empty() else Lang.t("Game loaded."))

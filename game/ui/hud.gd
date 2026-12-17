class_name Hud
extends CanvasLayer
## The on-screen interface: month and player bar with income, the world switcher, turn and save buttons, the
## selected army panel, the recruit panel for a selected site, the ritual and item panels for a selected army,
## the banner for players counting months toward a win, the ways to win, the Chaos level, the chronicle of
## events, tile info under the mouse, messages, the key help, the new game dialog and the end screen; the list of
## your armies on the selected tile; the report of the last month (battles first) and battle statistics.
## Built in code so it needs no hand-made scene while everything is placeholder.

## The player asked to watch a battle (BATTLE event data).
signal battle_view_requested(battle: Dictionary)

const MESSAGE_SECONDS: float = 3.0
const FPS_EVERY: float = 0.5
const FPS_LOW: float = 50.0
const FPS_BAD: float = 30.0

var map_view: MapView
var _status: Label
var _world_label: Label
var _army_info: Label
var _tile_info: Label
var _message: Label
var _message_time: float = 0.0
## The frame rate, bottom right (F3 shows or hides it): frames per second over the last half second and the
## slowest frame in it, amber below FPS_LOW and red below FPS_BAD, so a stutter shows even when the average is good.
var _fps: Label
var _fps_time: float = 0.0
var _fps_frames: int = 0
var _fps_slowest: float = 0.0
var _recruit_panel: PanelContainer
var _recruit_list: VBoxContainer
## The selected army's commander: buttons for its rituals, troops and stats (top right).
var commander_panel: CommanderPanel
var _item_panel: ItemPanel
var _chronicle: Chronicle
var _goals: GoalsPanel
var _goal_banner: Label
var _new_game_dialog: NewGameDialog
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
	map_view.selection_changed.connect(_on_selection_changed)
	map_view.site_selected.connect(func(_site_id: int) -> void: _refresh_recruit())
	map_view.hover_changed.connect(_on_hover)
	map_view.world_changed.connect(func(_world: int) -> void: _refresh())


func _on_game_started() -> void:
	_end_screen.visible = false
	_chronicle.clear()
	_refresh()
	if Game.core.state.is_over():
		_end_screen.show_result()


func show_message(text: String) -> void:
	_message.text = text
	_message.visible = true
	_message_time = MESSAGE_SECONDS
	_message.reset_size()
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 110)


func _process(delta: float) -> void:
	_count_frame(delta)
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
			_end_turn()
		KEY_TAB:
			map_view.select_next_army()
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
		KEY_Q:
			_ask_commander(commander_panel.rituals_requested, commander_panel.has_rituals_now())
		KEY_T:
			_ask_commander(commander_panel.troops_requested, true)
		KEY_I:
			_ask_commander(commander_panel.stats_requested, commander_panel.has_leader_now())
		KEY_E:
			_ask_commander(commander_panel.portal_requested, commander_panel.has_portal_now())
		KEY_F3:
			_fps.visible = not _fps.visible
		KEY_F5:
			_save()
		KEY_F9:
			_load()
		_:
			return
	get_viewport().set_input_as_handled()


func fps_shown() -> bool:
	return _fps.visible


func show_fps(on: bool) -> void:
	_fps.visible = on


## Counts one frame of [param delta] seconds and shows the frame rate every [constant FPS_EVERY] seconds.
func _count_frame(delta: float) -> void:
	_fps_time += delta
	_fps_frames += 1
	_fps_slowest = maxf(_fps_slowest, delta)
	if _fps_time < FPS_EVERY:
		return
	var rate: float = _fps_frames / _fps_time
	_fps.text = "%d fps   slowest frame %d ms" % [roundi(rate), roundi(_fps_slowest * 1000.0)]
	var worst: float = minf(rate, 1.0 / maxf(_fps_slowest, 0.001))
	_fps.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if worst < FPS_BAD else (Color(1.0, 0.78, 0.35) if worst < FPS_LOW else Color(1, 1, 1, 0.6)))
	_fps_time = 0.0
	_fps_frames = 0
	_fps_slowest = 0.0


## Passes a key press on to the commander panel's button, when the panel is shown and the button usable.
func _ask_commander(request: Signal, usable: bool) -> void:
	if commander_panel.visible and usable:
		request.emit(commander_panel.army_id)


func _build() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var top: PanelContainer = PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	root.add_child(top)
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	top.add_child(bar)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	bar.add_child(_status)
	bar.add_child(_button("Report (R)", func() -> void: _report.reopen()))
	bar.add_child(_button("Goals (G)", func() -> void: _goals.toggle()))
	bar.add_child(_button("Chronicle (L)", func() -> void: _chronicle.toggle()))
	bar.add_child(_button("New game", _new_game))
	bar.add_child(_button("Save (F5)", _save))
	bar.add_child(_button("Load (F9)", _load))
	bar.add_child(_button("End turn (Enter)", _end_turn))

	var world_panel: PanelContainer = PanelContainer.new()
	root.add_child(world_panel)
	var world_row: HBoxContainer = HBoxContainer.new()
	world_row.add_theme_constant_override("separation", 8)
	world_panel.add_child(world_row)
	var previous: Button = _button("<", func() -> void: map_view.step_world(-1))
	previous.tooltip_text = "Previous world (PgUp)"
	world_row.add_child(previous)
	_world_label = Label.new()
	world_row.add_child(_world_label)
	var next: Button = _button(">", func() -> void: map_view.step_world(1))
	next.tooltip_text = "Next world (PgDn)"
	world_row.add_child(next)
	world_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	world_panel.offset_top = 44

	var army_panel: PanelContainer = PanelContainer.new()
	root.add_child(army_panel)
	_army_info = Label.new()
	_army_info.custom_minimum_size = Vector2(280, 0)
	army_panel.add_child(_army_info)
	army_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	army_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)

	commander_panel = CommanderPanel.new()
	root.add_child(commander_panel)
	commander_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	commander_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	commander_panel.offset_top = 48

	_recruit_panel = PanelContainer.new()
	root.add_child(_recruit_panel)
	_recruit_list = VBoxContainer.new()
	_recruit_list.custom_minimum_size = Vector2(320, 0)
	_recruit_panel.add_child(_recruit_list)
	_recruit_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_recruit_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	_recruit_panel.offset_top = 48
	_recruit_panel.visible = false

	var side: VBoxContainer = VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	side.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(side)
	_item_panel = ItemPanel.new()
	side.add_child(_item_panel)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.grow_vertical = Control.GROW_DIRECTION_BEGIN
	side.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	side.offset_bottom = -64

	_army_list = ArmyList.new()
	_army_list.map_view = map_view
	root.add_child(_army_list)
	_army_list.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	_army_list.offset_top = 92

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

	_goal_banner = _outlined_label(17)
	_goal_banner.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	_goal_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_goal_banner)

	_tile_info = _outlined_label(14)
	_tile_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_tile_info)

	var help: Label = _outlined_label(14)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	help.text = "Left click: select / move / attack   Shift+click: select more armies   Right click: on your army: its troops, elsewhere: move there or deselect\nTab: next army   Q / T / I / E: rituals, troops, stats, through a portal   R: report   G: goals   L: chronicle   PgUp / PgDn: switch world   WASD / arrows / middle drag: pan   Wheel: zoom   F3: fps"
	root.add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)

	_fps = _outlined_label(13)
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	_fps.text = "-- fps"
	root.add_child(_fps)
	_fps.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 8)
	_fps.offset_top = -78
	_fps.offset_bottom = -58
	_fps.offset_left = -320

	_message = _outlined_label(20)
	_message.visible = false
	root.add_child(_message)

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

	_new_game_dialog = NewGameDialog.new()
	root.add_child(_new_game_dialog)
	_end_screen = EndScreen.new()
	root.add_child(_end_screen)
	_end_screen.new_game_requested.connect(_new_game)


func _outlined_label(font_size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _button(text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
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
	var stock: PackedStringArray = PackedStringArray()
	for resource_id: String in player.resources:
		var gain: int = income[resource_id] if income.has(resource_id) else 0
		stock.append("%s %d (+%d)" % [resource_id.capitalize(), player.resources[resource_id], gain])
	var wild: int = ConquestRules.wild_left(Game.content, state, map_view.world_index)
	var shown: Array[int] = MapView.shown_worlds()
	var place: String = "World %d of %d: %s" % [shown.find(map_view.world_index) + 1, shown.size(), MapView.world_name(map_view.world_index)]
	_world_label.text = "%s   |   wilds left %d" % [place, wild] if wild > 0 else "%s   |   tamed" % place
	_status.text = "  %s, Year %d  |  %s  |  %s  |  Sites %d" % [
		month.name, Game.content.year_for_turn(state.turn), player.name, "  ".join(stock), state.sites_of(player.id).size()]
	_world_label.text += "   |   Chaos %d" % state.chaos
	_world_label.tooltip_text = "Chaos %d of %d: each month you have a %.0f%% chance of a random event, and worse events become possible as it rises." % [
		state.chaos, Game.content.chaos_max, WorldEvents.event_chance(Game.content, state)]
	_world_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_refresh_goal_banner()
	_goals.refresh()
	_status.tooltip_text = faction.name if faction != null else player.faction_id
	_on_selection_changed(map_view.selected_army)
	_refresh_recruit()


## Shows where [param pos] is on the map.
func _go_to(pos: WorldPos) -> void:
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
	var heading: String = "Messages"
	for event: GameEvent in events:
		var player_id: int = DictRead.get_int(event.data, "player", -99)
		match event.type:
			GameEvent.MONTH_STARTED:
				var turn: int = DictRead.get_int(event.data, "turn")
				var date: String = "%s, Year %d" % [Game.content.month_for_turn(turn).name, Game.content.year_for_turn(turn)]
				show_message(date)
				heading = "Messages: %s" % date
			GameEvent.BATTLE:
				var owners: Array = DictRead.get_array(event.data, "owners")
				if owners.has(human) or owners.has(float(human)):
					battles.append(event.data)
					_chronicle.add("Battle at %s: %s" % [BattleStats.place_name(event.data), BattleStats.outcome(event.data, human)])
			GameEvent.ATTACK_ORDERED:
				if DictRead.get_int(event.data, "owner") == human:
					show_message("Attack ordered: the battle is fought when the month ends.")
			GameEvent.SITE_CAPTURED:
				var site: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
				var def: SiteDef = Game.content.get_site(site.def_id) if site != null else null
				if player_id == human:
					_say("%s taken." % (def.name if def != null else "Site"))
				elif DictRead.get_int(event.data, "from", -99) == human:
					_chronicle.add("Your %s was lost to %s." % [def.name if def != null else "site", _owner_name(player_id) if player_id >= 0 else "rebels"])
			GameEvent.LAIR_CLEARED:
				if player_id == human:
					_say("Lair cleared! Bounty: %s" % Economy.describe(_int_dict(DictRead.get_dict(event.data, "bounty"))))
			GameEvent.WORLD_TAMED:
				if player_id == human:
					_say("%s is tamed: no wild guards or lairs remain." % MapView.world_name(DictRead.get_int(event.data, "world")))
			GameEvent.WORLD_EVENT:
				if player_id == human:
					var text: String = DictRead.get_string(event.data, "text")
					_say(text)
					_chronicle.add(text)
			GameEvent.ITEM_FOUND:
				if player_id == human:
					var item: ItemDef = Game.content.get_item(DictRead.get_string(event.data, "def"))
					var found: String = "Found %s (%s)." % [item.name, item.describe()] if item != null else "Found an item."
					if DictRead.get_string(event.data, "source") != "event":
						_say(found)
					_chronicle.add(found)
			GameEvent.MERCENARIES_OFFERED:
				if player_id == human:
					var offers: PackedStringArray = PackedStringArray()
					for offer_id: String in DictRead.get_string_array(event.data, "offers"):
						var offer: MercenaryDef = Game.content.get_mercenary(offer_id)
						if offer != null:
							offers.append(Mercenaries.describe(Game.content, offer))
					_say("Mercenaries offer their swords (hire them at a citadel): %s." % "; ".join(offers))
			GameEvent.MERCENARY_HIRED:
				if player_id == human:
					var hired: UnitDef = Game.content.get_unit(DictRead.get_string(event.data, "unit"))
					var told: String = "Hired %d x %s." % [DictRead.get_int(event.data, "count"), hired.name if hired != null else "mercenaries"]
					_say(told)
					_chronicle.add(told)
			GameEvent.RITUAL_CAST:
				if player_id == human:
					var ritual: RitualDef = Game.content.get_ritual(DictRead.get_string(event.data, "ritual"))
					_say("%s: %s" % [ritual.name, RitualMenu.describe(ritual)] if ritual != null else "Ritual cast.")
			GameEvent.SECRET_LEARNED:
				if player_id == human:
					var secret: SecretDef = Game.content.get_secret(DictRead.get_string(event.data, "secret"))
					var told: String = secret.text if secret != null and not secret.text.is_empty() else "You learned a secret."
					_say(told)
					_chronicle.add(told)
			GameEvent.WAY_OPENED:
				var opened_to: String = MapView.world_name(DictRead.get_int(event.data, "world"))
				if player_id == human:
					_say("The way is open: a rift leads to %s." % opened_to)
					_chronicle.add("You opened a rift to %s." % opened_to)
				else:
					_chronicle.add("%s tore open a rift to somewhere hidden." % _owner_name(player_id))
			GameEvent.GOAL_PROGRESS:
				var goal: VictoryDef = Game.content.get_victory(DictRead.get_string(event.data, "goal"))
				var months: int = DictRead.get_int(event.data, "months")
				var needed: int = DictRead.get_int(event.data, "needed")
				if goal != null and player_id == human:
					_chronicle.add("%s: held for %d of %d months." % [goal.name, months, needed])
				elif goal != null and months == 1:
					_say("%s holds all it needs for %s! %d months until they win." % [_owner_name(player_id), goal.name, needed - months])
					_chronicle.add("%s began counting months toward %s." % [_owner_name(player_id), goal.name])
			GameEvent.GOAL_BROKEN:
				var lost: VictoryDef = Game.content.get_victory(DictRead.get_string(event.data, "goal"))
				if lost != null:
					var whose: String = "Your" if player_id == human else _owner_name(player_id) + "'s"
					_say("%s hold on %s is broken." % [whose, lost.name])
					_chronicle.add("%s hold on %s was broken." % [whose, lost.name])
			GameEvent.PLAYER_ELIMINATED:
				_say("%s %s out of the game." % [_owner_name(player_id), "are" if player_id == human else "is"])
			GameEvent.GAME_WON:
				_end_screen.show_result()
			GameEvent.GATE_CROSSED:
				if DictRead.get_int(event.data, "owner") == human:
					_say("Your army passes through the gate into %s." % MapView.world_name(DictRead.get_int(event.data, "to")))
			GameEvent.ARMY_LEADERLESS:
				if DictRead.get_int(event.data, "owner") == human:
					var where: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
					var told: String = "A commander fell: %d troops wait leaderless at (%d, %d) for another commander." % [
						DictRead.get_int(event.data, "count"), where.cell.x, where.cell.y]
					_say(told)
					_chronicle.add(told)
			GameEvent.ARMY_DESTROYED:
				if DictRead.get_int(event.data, "owner") == human:
					_say("An army was lost (%s)." % DictRead.get_string(event.data, "reason"))
	_collecting = false
	if not battles.is_empty() or not _news.is_empty():
		_report.show_report(heading, battles, _news)


func _on_selection_changed(army_id: int) -> void:
	_army_list.refresh()
	commander_panel.show_for(army_id)
	_place_recruit_panel()
	_item_panel.show_for(army_id)
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	if army == null:
		_army_info.text = "No army selected"
		return
	var counts: Dictionary[String, int] = {}
	var order: PackedStringArray = PackedStringArray()
	for unit: UnitState in army.units:
		if not counts.has(unit.def_id):
			order.append(unit.def_id)
		counts[unit.def_id] = (counts[unit.def_id] if counts.has(unit.def_id) else 0) + 1
	var lines: PackedStringArray = PackedStringArray()
	var leader_state: UnitState = army.commander()
	var leader: UnitDef = Game.content.get_unit(leader_state.def_id) if leader_state != null else null
	var faction: FactionDef = Game.content.get_faction(Game.core.state.players[army.owner].faction_id) if army.owner >= 0 else null
	if faction != null:
		lines.append(faction.name)
	if army.leaderless():
		lines.append("No commander: these troops cannot move.")
		lines.append("Another commander on this tile can take them in (T).")
	else:
		lines.append("Commander: %s" % (leader.name if leader != null else "?"))
	lines.append("Movement: %d / %d   Strength: %d" % [army.ap, army.max_ap(Game.content), roundi(ConquestBot.army_power(Game.content, army))])
	if army.attack_target != null:
		lines.append("Attacks (%d, %d) when the month ends" % [army.attack_target.cell.x, army.attack_target.cell.y])
	var together: int = map_view.selected_armies().size()
	if together > 1:
		lines.append("%d armies selected: they move together" % together)
	lines.append("Troops:")
	for def_id: String in order:
		var def: UnitDef = Game.content.get_unit(def_id)
		lines.append("  %d x %s" % [counts[def_id], def.name if def != null else def_id])
	if not army.items.is_empty():
		lines.append("Items:")
		for item: ItemState in army.items:
			var item_def: ItemDef = Game.content.get_item(item.def_id)
			lines.append("  %s%s" % [item_def.name if item_def != null else item.def_id, "" if item.bearer != ItemState.BAGGAGE else " (baggage)"])
	_army_info.text = "\n".join(lines)


func _on_hover(cell: Vector2i) -> void:
	if Game.core == null:
		return
	var state: GameState = Game.core.state
	var map: WorldMap = state.worlds[map_view.world_index]
	if not map.in_bounds(cell):
		_tile_info.text = ""
		return
	var pos: WorldPos = WorldPos.at(map_view.world_index, cell)
	var terrain: TerrainDef = Game.content.get_terrain(map.terrain_at(cell))
	var parts: PackedStringArray = PackedStringArray()
	parts.append("%s (move %d)" % [terrain.name, terrain.move_cost] if terrain.passable else "%s (impassable)" % terrain.name)
	var site: SiteState = state.site_at(pos)
	if site != null:
		var def: SiteDef = Game.content.get_site(site.def_id)
		var held: String = _owner_name(site.owner) if site.owner >= 0 else "unclaimed"
		if site.link != null:
			parts.append("%s, leads to %s (%d, %d)" % [def.name, MapView.world_name(site.link.world), site.link.cell.x, site.link.cell.y])
		else:
			var paid: Dictionary[String, int] = WorldRules.site_income(Game.content, state, site)
			var income: String = Economy.describe(paid) if not paid.is_empty() else "no income"
			parts.append("%s%s, %s, %s/month" % [def.name, " (holy)" if def.holy else "", held, income])
	for army: ArmyState in state.armies_at(pos):
		parts.append("%s: %d units, strength %d" % [_owner_name(army.owner), army.units.size(), roundi(ConquestBot.army_power(Game.content, army))])
	_tile_info.text = "   |   ".join(parts)
	_tile_info.reset_size()
	_tile_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 54)


## The recruit panel sits under the commander panel when both are shown.
func _place_recruit_panel() -> void:
	_recruit_panel.offset_top = 48.0
	if commander_panel.visible:
		_recruit_panel.offset_top += commander_panel.get_combined_minimum_size().y + 8.0


func _refresh_recruit() -> void:
	for child: Node in _recruit_list.get_children():
		child.queue_free()
	var state: GameState = Game.core.state if Game.core != null else null
	var site: SiteState = state.get_site(map_view.selected_site) if state != null else null
	var def: SiteDef = Game.content.get_site(site.def_id) if site != null else null
	if site == null or def == null or not def.recruit or site.owner != state.current().id:
		_recruit_panel.visible = false
		return
	_recruit_panel.visible = true
	var slots: int = site.slots_left(def.recruit_slots, state.turn)
	var title: Label = Label.new()
	title.text = "%s: recruit (%d of %d left this month)" % [def.name, slots, def.recruit_slots]
	_recruit_list.add_child(title)
	var player: PlayerState = state.current()
	var faction: FactionDef = Game.content.get_faction(player.faction_id)
	var has_army: bool = RecruitCommand.army_here(state, site, player.id) != null
	var offered: PackedStringArray = faction.recruits.duplicate()
	for candidate: UnitDef in Game.content.units.values():
		if RecruitCommand.debug_recruit(Game.content, state, player.id, candidate):
			offered.append(candidate.id)
	for unit_id: String in offered:
		var unit: UnitDef = Game.content.get_unit(unit_id)
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var label: String = "%s x%d" % [unit.name, unit.recruit_count] if not unit.commander else "%s (new army)" % unit.name
		button.text = "%s  -  %s" % [label, Economy.describe(unit.cost) if not unit.cost.is_empty() else "free"]
		button.disabled = slots <= 0 or not Economy.can_afford(player, unit.cost) or (not unit.commander and not has_army)
		if not unit.commander and not has_army:
			button.tooltip_text = "Troops need a commander on this site."
		var site_id: int = site.id
		var player_id: int = player.id
		button.pressed.connect(func() -> void: Game.submit(RecruitCommand.create(player_id, site_id, unit_id)))
		_recruit_list.add_child(button)
	_list_mercenaries(player, site)


## This month's mercenary offers under the recruits: hired at this site, into the army here.
func _list_mercenaries(player: PlayerState, site: SiteState) -> void:
	var heading: Label = Label.new()
	heading.text = "Mercenaries this month" if not player.offers.is_empty() else "No mercenaries this month"
	heading.add_theme_color_override("font_color", Color(0.85, 0.8, 0.65))
	_recruit_list.add_child(heading)
	for offer_id: String in player.offers:
		var offer: MercenaryDef = Game.content.get_mercenary(offer_id)
		if offer == null:
			continue
		var command: HireMercenaryCommand = HireMercenaryCommand.create(player.id, offer_id, site.id)
		var check: CommandResult = command.validate(Game.content, Game.core.state)
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "Hire %s" % Mercenaries.describe(Game.content, offer)
		button.disabled = not check.ok
		var hired: UnitDef = Game.content.get_unit(offer.unit)
		var joins: String = "Leads a new army on this site." if hired != null and hired.commander else "Joins the army on this site."
		button.tooltip_text = joins + " Gone once hired, or when the month ends." if check.ok else check.reason
		button.pressed.connect(func() -> void: Game.submit(command))
		_recruit_list.add_child(button)


func _owner_name(owner_id: int) -> String:
	if owner_id == GameState.NEUTRAL:
		return "Independents"
	if owner_id < 0 or owner_id >= Game.core.state.players.size():
		return "Nobody"
	return Game.core.state.players[owner_id].name


static func _int_dict(source: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for key: Variant in source.keys():
		result[str(key)] = DictRead.get_int(source, str(key))
	return result


func _end_turn() -> void:
	if Game.core != null:
		Game.end_turn()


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
				lines.append("You hold %s: %d of %d months. Keep it!" % [goal.name, held, goal.months])
			else:
				lines.append("%s holds %s: %d of %d months. Take one of its sites to stop them!" % [player.name, goal.name, held, goal.months])
	_goal_banner.text = "\n".join(lines)
	_goal_banner.visible = not lines.is_empty()
	_goal_banner.reset_size()
	_goal_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 44)


func _save() -> void:
	var error: String = Game.save_game()
	show_message(error if not error.is_empty() else "Game saved.")


func _load() -> void:
	var error: String = Game.load_game()
	show_message(error if not error.is_empty() else "Game loaded.")

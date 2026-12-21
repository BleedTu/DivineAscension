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
## Room the help text along the bottom takes (two lines).
const HELP_HEIGHT: float = 44.0

## The wilds left on each world counted so far, and what they were counted for ([method _refresh_world_label]).
var _wild: Dictionary[int, int] = {}
var _wild_key: Array = []
var map_view: MapView
var _status: Label
var _world_label: Label
var _army_info: Label
var _tile_info: Label
var _message: Label
var _message_time: float = 0.0
## The frame rate, bottom right (F3 shows or hides it here and on the battle screen).
var _fps: FpsLabel
var _recruit_panel: PanelContainer
var _recruit_list: VBoxContainer
## The selected army's commander: buttons for its rituals, troops and stats (top right).
var commander_panel: CommanderPanel
var _item_panel: ItemPanel
var _chronicle: Chronicle
var _goals: GoalsPanel
var _relations: RelationsPanel
var _imperial: ImperialPanel
var _imperial_button: Button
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
	# Only the world's line changes with the world shown.
	map_view.world_changed.connect(func(_world: int) -> void: _refresh_world_label())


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
		KEY_O:
			_relations.toggle()
		KEY_P:
			if _imperial_button.visible:
				_imperial.toggle()
		KEY_Q:
			_ask_commander(commander_panel.rituals_requested, commander_panel.has_rituals_now())
		KEY_T:
			_ask_commander(commander_panel.troops_requested, true)
		KEY_I:
			_ask_commander(commander_panel.stats_requested, commander_panel.has_leader_now())
		KEY_E:
			_ask_commander(commander_panel.portal_requested, commander_panel.has_portal_now())
		KEY_F3:
			FpsLabel.toggle()
		KEY_F5:
			_save()
		KEY_F9:
			_load()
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
	bar.add_child(_button(Lang.t("Report (R)"), func() -> void: _report.reopen()))
	bar.add_child(_button(Lang.t("Goals (G)"), func() -> void: _goals.toggle()))
	bar.add_child(_button(Lang.t("Chronicle (L)"), func() -> void: _chronicle.toggle()))
	bar.add_child(_button(Lang.t("New game"), _new_game))
	bar.add_child(_button(Lang.t("Save (F5)"), _save))
	bar.add_child(_button(Lang.t("Load (F9)"), _load))
	bar.add_child(_button(Lang.t("End turn (Enter)"), _end_turn))

	var world_panel: PanelContainer = PanelContainer.new()
	root.add_child(world_panel)
	var world_row: HBoxContainer = HBoxContainer.new()
	world_row.add_theme_constant_override("separation", 8)
	world_panel.add_child(world_row)
	var previous: Button = _button("<", func() -> void: map_view.step_world(-1))
	previous.tooltip_text = Lang.t("Previous world (PgUp)")
	world_row.add_child(previous)
	_world_label = Label.new()
	world_row.add_child(_world_label)
	var next: Button = _button(">", func() -> void: map_view.step_world(1))
	next.tooltip_text = Lang.t("Next world (PgDn)")
	world_row.add_child(next)
	world_row.add_child(_button(Lang.t("Relations (O)"), func() -> void: _relations.toggle()))
	_imperial_button = _button(Lang.t("Empire (P)"), func() -> void: _imperial.toggle())
	world_row.add_child(_imperial_button)
	world_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	world_panel.offset_top = 44

	var army_panel: PanelContainer = PanelContainer.new()
	root.add_child(army_panel)
	_army_info = Label.new()
	_army_info.custom_minimum_size = Vector2(280, 0)
	army_panel.add_child(_army_info)
	army_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	army_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 8)
	# Above the two lines of help along the bottom, which reach almost across the screen.
	army_panel.offset_top -= HELP_HEIGHT
	army_panel.offset_bottom -= HELP_HEIGHT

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

	_tile_info = _outlined_label(14)
	_tile_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_tile_info)

	var help: Label = _outlined_label(14)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	help.text = Lang.t("Left click: select / move / attack   Shift+click: select more armies   Right click: on your army: its troops, elsewhere: move there or deselect\nTab: next army   Q / T / I / E: rituals, troops, stats, through a portal   R: report   G: goals   O: relations   P: Empire   L: chronicle   PgUp / PgDn: switch world   WASD / arrows / middle drag: pan   Wheel: zoom   F3: fps")
	root.add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)

	_fps = FpsLabel.add_to(root, 58)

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
		stock.append("%s %d (+%d)" % [Economy.resource_name(resource_id).capitalize(), player.resources[resource_id], gain])
	_refresh_world_label()
	_status.text = Lang.t("  %s, Year %d  |  %s  |  %s  |  Sites %d") % [
		month.name, Game.content.year_for_turn(state.turn), player.name, "  ".join(stock), state.sites_of(player.id).size()]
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
		_imperial_button.text = Lang.t("Empire: noble (P)") if player.noble else Lang.t("Empire: rank %d, favor %d (P)") % [rank, player.favor]
		if player.rebel:
			_imperial_button.text = Lang.t("Empire: rebel (P)")
		elif player.owed > 0:
			_imperial_button.text = Lang.t("Empire: %d gold owed (P)") % player.owed
		_imperial_button.tooltip_text = Imperium.rank_name(Game.content, state, player)
	_status.tooltip_text = faction.name if faction != null else player.faction_id
	_on_selection_changed(map_view.selected_army)
	_refresh_recruit()


## The line naming the world shown: which of the player's worlds, above or beneath which, its wilds, the chaos.
func _refresh_world_label() -> void:
	if Game.core == null:
		return
	var state: GameState = Game.core.state
	# Counting the wilds looks at every wild army and site: done again only when something moved or changed hands.
	var key: Array = [state.turn, ArmyState.moves, SiteState.changes, state.armies.size(), state.sites.size()]
	if key != _wild_key:
		_wild_key = key
		_wild.clear()
	if not _wild.has(map_view.world_index):
		_wild[map_view.world_index] = ConquestRules.wild_left(Game.content, state, map_view.world_index)
	var wild: int = _wild[map_view.world_index]
	var shown: Array[int] = MapView.shown_worlds()
	var place: String = Lang.t("World %d of %d: %s") % [shown.find(map_view.world_index) + 1, shown.size(), MapView.world_name(map_view.world_index)]
	var world_def: WorldDef = Game.content.get_world(state.worlds[map_view.world_index].def_id)
	var parent: int = state.world_index_of(world_def.subworld_of) if world_def != null and not world_def.subworld_of.is_empty() else -1
	if parent >= 0:
		var where: String = Lang.t("above %s") if world_def.layer == WorldDef.ABOVE else Lang.t("beneath %s")
		place += " (%s)" % (where % MapView.world_name(parent))
	_world_label.text = Lang.t("%s   |   wilds left %d") % [place, wild] if wild > 0 else Lang.t("%s   |   tamed") % place
	_world_label.text += Lang.t("   |   Chaos %d") % state.chaos
	_world_label.tooltip_text = Lang.t("Chaos %d of %d: each month you have a %.0f%% chance of a random event, and worse events become possible as it rises.") % [
		state.chaos, Game.content.chaos_max, WorldEvents.event_chance(Game.content, state)]
	_world_label.mouse_filter = Control.MOUSE_FILTER_PASS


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
	var heading: String = Lang.t("Messages")
	var healed: int = 0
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
			GameEvent.SITE_CAPTURED:
				var site: SiteState = Game.core.state.get_site(DictRead.get_int(event.data, "site"))
				var def: SiteDef = Game.content.get_site(site.def_id) if site != null else null
				if player_id == human:
					_say(Lang.t("%s taken.") % (def.name if def != null else Lang.t("Site")))
				elif DictRead.get_int(event.data, "from", -99) == human:
					_chronicle.add(Lang.t("Your %s was lost to %s.") % [def.name if def != null else "site", _owner_name(player_id) if player_id >= 0 else "rebels"])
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
							offers.append(Mercenaries.describe(Game.content, offer))
					_say(Lang.t("Mercenaries offer their swords (hire them at a citadel): %s.") % "; ".join(offers))
			GameEvent.MERCENARY_HIRED:
				if player_id == human:
					var hired: UnitDef = Game.content.get_unit(DictRead.get_string(event.data, "unit"))
					var told: String = Lang.t("Hired %d x %s.") % [DictRead.get_int(event.data, "count"), hired.name if hired != null else "mercenaries"]
					_say(told)
					_chronicle.add(told)
			GameEvent.RITUAL_CAST:
				if player_id == human:
					var ritual: RitualDef = Game.content.get_ritual(DictRead.get_string(event.data, "ritual"))
					_say("%s: %s" % [ritual.name, RitualMenu.describe(ritual)] if ritual != null else Lang.t("Ritual cast."))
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
					_say(told_relation)
					_chronicle.add(told_relation)
			GameEvent.GATE_CROSSED:
				if DictRead.get_int(event.data, "owner") == human:
					_say(Lang.t("Your army passes through the gate into %s.") % MapView.world_name(DictRead.get_int(event.data, "to")))
			GameEvent.ARMY_LEADERLESS:
				if DictRead.get_int(event.data, "owner") == human:
					var where: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "pos"))
					var told: String = Lang.t("A commander fell: %d troops wait leaderless at (%d, %d) for another commander.") % [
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
	_collecting = false
	if not battles.is_empty() or not _news.is_empty():
		_report.show_report(heading, battles, _news)


func _on_selection_changed(army_id: int) -> void:
	_imperial.selected_army = army_id
	_imperial.refresh()
	_army_list.refresh()
	commander_panel.show_for(army_id)
	_place_recruit_panel()
	_item_panel.show_for(army_id)
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	if army == null:
		_army_info.text = Lang.t("No army selected")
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
		lines.append(Lang.t("No commander: these troops cannot move."))
		lines.append(Lang.t("Another commander on this tile can take them in (T)."))
	else:
		lines.append(Lang.t("Commander: %s") % (leader.name if leader != null else "?"))
	lines.append(Lang.t("Movement: %d / %d   Strength: %d") % [army.ap, army.max_ap(Game.content), roundi(ConquestBot.army_power(Game.content, army))])
	if army.attack_target != null:
		lines.append(Lang.t("Attacks (%d, %d) when the month ends") % [army.attack_target.cell.x, army.attack_target.cell.y])
	var together: int = map_view.selected_armies().size()
	if together > 1:
		lines.append(Lang.t("%d armies selected: they move together") % together)
	lines.append(Lang.t("Troops:"))
	for def_id: String in order:
		var def: UnitDef = Game.content.get_unit(def_id)
		lines.append("  %d x %s" % [counts[def_id], def.name if def != null else def_id])
	var wounds: Dictionary[String, int] = Wounds.count(army, Game.content)
	if not wounds.is_empty():
		var hurt: int = Wounds.wounded_units(army, Game.content).size()
		lines.append(Lang.n("Wounded: %d unit", "Wounded: %d units", hurt) % hurt)
		for trait_id: String in wounds:
			var wound_def: TraitDef = Game.content.get_trait(trait_id)
			lines.append("  %d x %s" % [wounds[trait_id], wound_def.name if wound_def != null else trait_id])
	if not army.items.is_empty():
		lines.append(Lang.t("Items:"))
		for item: ItemState in army.items:
			var item_def: ItemDef = Game.content.get_item(item.def_id)
			lines.append("  %s%s" % [item_def.name if item_def != null else item.def_id, "" if item.bearer != ItemState.BAGGAGE else Lang.t(" (baggage)")])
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
	parts.append(Lang.t("%s (move %d)") % [terrain.name, terrain.move_cost] if terrain.passable else Lang.t("%s (impassable)") % terrain.name)
	var site: SiteState = state.site_at(pos)
	if site != null:
		var def: SiteDef = Game.content.get_site(site.def_id)
		var held: String = _owner_name(site.owner) if site.owner >= 0 else "unclaimed"
		if site.link != null:
			parts.append(Lang.t("%s, leads to %s (%d, %d)") % [def.name, MapView.world_name(site.link.world), site.link.cell.x, site.link.cell.y])
		else:
			var paid: Dictionary[String, int] = WorldRules.site_income(Game.content, state, site)
			var income: String = Economy.describe(paid) if not paid.is_empty() else Lang.t("no income")
			parts.append(Lang.t("%s%s, %s, %s/month") % [def.name, Lang.t(" (holy)") if def.holy else "", held, income])
	for army: ArmyState in state.armies_at(pos):
		parts.append(Lang.t("%s: %d units, strength %d") % [_owner_name(army.owner), army.units.size(), roundi(ConquestBot.army_power(Game.content, army))])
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
	title.text = Lang.t("%s: recruit (%d of %d left this month)") % [def.name, slots, def.recruit_slots]
	_recruit_list.add_child(title)
	var player: PlayerState = state.current()
	var faction: FactionDef = Game.content.get_faction(player.faction_id)
	var offered: PackedStringArray = faction.recruits.duplicate()
	for candidate: UnitDef in Game.content.units.values():
		if RecruitCommand.debug_recruit(Game.content, state, player.id, candidate):
			offered.append(candidate.id)
	for unit_id: String in offered:
		var unit: UnitDef = Game.content.get_unit(unit_id)
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var label: String = "%s x%d" % [unit.name, unit.recruit_count] if not unit.commander else Lang.t("%s (new army)") % unit.name
		button.text = "%s  -  %s" % [label, Economy.describe(unit.cost)]
		# The command's own check: slots, money, a commander here with leadership to spare.
		var check: CommandResult = RecruitCommand.create(player.id, site.id, unit_id).validate(Game.content, state)
		button.disabled = not check.ok
		button.tooltip_text = check.reason if not check.ok else ""
		var site_id: int = site.id
		var player_id: int = player.id
		button.pressed.connect(func() -> void: Game.submit(RecruitCommand.create(player_id, site_id, unit_id)))
		_recruit_list.add_child(button)
	_list_mercenaries(player, site)


## This month's mercenary offers under the recruits: hired at this site, into the army here.
func _list_mercenaries(player: PlayerState, site: SiteState) -> void:
	var heading: Label = Label.new()
	heading.text = Lang.t("Mercenaries this month") if not player.offers.is_empty() else Lang.t("No mercenaries this month")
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
		button.text = Lang.t("Hire %s") % Mercenaries.describe(Game.content, offer)
		button.disabled = not check.ok
		var hired: UnitDef = Game.content.get_unit(offer.unit)
		var joins: String = Lang.t("Leads a new army on this site.") if hired != null and hired.commander else Lang.t("Joins the army on this site.")
		button.tooltip_text = joins + Lang.t(" Gone once hired, or when the month ends.") if check.ok else check.reason
		button.pressed.connect(func() -> void: Game.submit(command))
		_recruit_list.add_child(button)


func toggle_relations() -> void:
	_relations.toggle()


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
				lines.append(Lang.t("You hold %s: %d of %d months. Keep it!") % [goal.name, held, goal.months])
			else:
				lines.append(Lang.t("%s holds %s: %d of %d months. Take one of its sites to stop them!") % [player.name, goal.name, held, goal.months])
	_goal_banner.text = "\n".join(lines)
	_goal_banner.visible = not lines.is_empty()
	_goal_banner.reset_size()
	_goal_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 44)


func _save() -> void:
	var error: String = Game.save_game()
	show_message(error if not error.is_empty() else Lang.t("Game saved."))


func _load() -> void:
	var error: String = Game.load_game()
	show_message(error if not error.is_empty() else Lang.t("Game loaded."))

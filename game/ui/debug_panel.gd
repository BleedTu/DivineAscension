class_name DebugPanel
extends PanelContainer
## The cheats menu (F12): cheats and test options, only while data/rules.json debug_tools is on.
##
## Responsible for: turning buttons into [DebugCommand]s (so every cheat is logged and saved), test battles,
## letting the AI play, and display switches. Tiles are picked by clicking the map after pressing a button
## ([member MapView.picking]); "the army" is the army selected on the map.
## Must never: change the game state itself; everything that changes the game goes through [method Game.submit].
##
## Everything stands in a [Section] of one of the [constant PAGES], as tiles with a picture that all look alike. The search at the top looks
## through all pages at once: names, explanations and units. While a tile is picked the menu folds up, so the map can be seen.

const WIDTH: float = 452.0
const SPEEDS: Array[float] = [1.0, 3.0, 10.0]
## The pages, each with its picture.
const PAGES: Dictionary[String, String] = {"Realm": "crown", "Army": "swords", "Units": "recruits", "World": "ground", "Battle": "strength", "Game": "speed"}
## What pages of the menu before this one were called.
const FORMER: Dictionary[String, String] = {"cheats": "Realm", "map": "World", "time": "Game", "display": "Game"}
const RED: Color = Color(0.85, 0.35, 0.3)
const GOLD: Color = Color(0.93, 0.86, 0.68)
const FADED: Color = Color(0.68, 0.7, 0.74)

var map_view: MapView
var replay: BattleReplay
var hud: Hud
## The sky and light, for the night preview and switching them off.
var world_light: WorldLight
## Shows a made-up battle: (attack spec, defend spec, terrain, layout, seed) -> armies (main.gd show_arena).
var arena: Callable
## The AI plays every side for some months (main.gd autoplay).
var autoplay: Callable

var page: String = "Realm"
var _pages: Dictionary[String, VBoxContainer] = {}
var _page_buttons: Dictionary[String, Button] = {}
var _sections: Array[Section] = []
var _search: LineEdit
var _nothing: Label
## Everything but the title, and what is there instead while a tile is picked.
var _body: VBoxContainer
var _waiting: HBoxContainer
var _waiting_for: Label
## Buttons that need a selected army.
var _for_army: Array[Button] = []
var _army_frame: PanelContainer
var _army_face: TextureRect
var _army_name: Label
var _army_facts: Label
var _tile_label: Label
var _cheat_label: Label

## The units: how many, the list and the one picked in it.
var _spawn_bar: PanelContainer
var _spawn_count: SpinBox
var _unit_rows: Array[UnitRow] = []
var _spawn_unit: String = ""
var _spawn_label: Label
## What the Game Director thinks of the player: the pressure, and the rest in words.
var _pressure: ProgressBar
var _director_label: Label
var _item_pick: OptionButton
var _trait_pick: OptionButton
var _group_pick: OptionButton
var _owner_pick: OptionButton
var _relation_player: OptionButton
var _relation_level: OptionButton
var _worlds: GridContainer
var _months: SpinBox
var _attackers: LineEdit
var _defenders: LineEdit
var _arena_unit: OptionButton
var _arena_count: SpinBox
var _terrain_pick: OptionButton
var _battle_seed: SpinBox
var _last_battle: Dictionary = {}
var _fog: Switch
var _regions: Switch


## Cheats that belong together: a heading and what stands under it. Each thing in it can be found by its words.
class Section:
	extends VBoxContainer

	var words: Dictionary[Control, String] = {}
	var _title: String = ""


	func _init(title: String) -> void:
		_title = title
		add_theme_constant_override("separation", 5)
		var line: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		label.text = title
		label.add_theme_color_override("font_color", DebugPanel.GOLD)
		label.add_theme_font_size_override("font_size", 15)
		line.add_child(label)
		var rule: HSeparator = HSeparator.new()
		rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(rule)
		add_child(line)


	## Tiles side by side, [param columns] in a row, all equally wide.
	func grid(columns: int) -> GridContainer:
		var tiles: GridContainer = GridContainer.new()
		tiles.columns = columns
		tiles.add_theme_constant_override("h_separation", 5)
		tiles.add_theme_constant_override("v_separation", 5)
		add_child(tiles)
		return tiles


	func row() -> HBoxContainer:
		var side_by_side: HBoxContainer = HBoxContainer.new()
		side_by_side.add_theme_constant_override("separation", 5)
		add_child(side_by_side)
		return side_by_side


	## Shows only what has [param wanted] in its words, all of it when its heading has. Returns whether anything is left.
	func filter(wanted: String) -> bool:
		var all: bool = wanted.is_empty() or _title.containsn(wanted)
		var left: bool = all
		for thing: Control in words:
			thing.visible = all or words[thing].containsn(wanted)
			left = left or thing.visible
		visible = left
		return left


## A tile that is on or off, and says which.
class Switch:
	extends Button


	func _init(called: String, on: bool) -> void:
		text = called
		toggle_mode = true
		button_pressed = on
		DebugPanel.plate(self)
		# The lamp says enough: the plate stays as it is.
		add_theme_stylebox_override("pressed", get_theme_stylebox("normal"))
		add_theme_stylebox_override("hover_pressed", get_theme_stylebox("hover"))
		toggled.connect(func(_on: bool) -> void: queue_redraw())


	func _draw() -> void:
		var lamp: Rect2 = Rect2(size.x - 40.0, size.y * 0.5 - 8.0, 32.0, 16.0)
		var round_plate: StyleBoxFlat = StyleBoxFlat.new()
		round_plate.bg_color = Color(0.36, 0.62, 0.34) if button_pressed else Color(0.27, 0.29, 0.33)
		round_plate.set_corner_radius_all(8)
		draw_style_box(round_plate, lamp)
		draw_circle(Vector2(lamp.end.x - 8.0 if button_pressed else lamp.position.x + 8.0, lamp.get_center().y), 6.0, Color(0.95, 0.95, 0.92))


## A unit in the list: its picture (or its letter, without one) and its name.
class UnitRow:
	extends Button

	const SIDE: float = 40.0

	var def: UnitDef


	func _init(unit: UnitDef) -> void:
		def = unit
		toggle_mode = true
		DebugPanel.plate(self)
		custom_minimum_size = Vector2(0, SIDE + 4.0)
		tooltip_text = "%s (%s)" % [def.name, def.id]


	func _draw() -> void:
		var card: Rect2 = Rect2(3.0, 2.0, SIDE, SIDE)
		draw_rect(card, Color(0.36, 0.4, 0.44))
		var art: CanvasTexture = PlaceholderArt.smooth_texture("units", def.id)
		if art != null:
			PlaceholderArt.draw_in_card(self, art, card, 1, def.draw_size / 100.0)
		else:
			draw_string(ThemeDB.fallback_font, card.position + Vector2(0, SIDE * 0.7), def.symbol, HORIZONTAL_ALIGNMENT_CENTER, SIDE, 24)
		draw_string(ThemeDB.fallback_font, Vector2(card.end.x + 7.0, size.y * 0.5 + 5.0), def.name.trim_suffix(" (placeholder)"), HORIZONTAL_ALIGNMENT_LEFT,
			size.x - card.end.x - 10.0, 14)


func _ready() -> void:
	visible = false
	set_process(false)
	set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -WIDTH - 8.0
	offset_right = -8.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fold(false)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.97)
	style.border_color = RED
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.add_child(_title_line())
	_waiting = HBoxContainer.new()
	_waiting.visible = false
	column.add_child(_waiting)
	_waiting_for = _caption("")
	_waiting_for.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_waiting.add_child(_waiting_for)
	_waiting.add_child(_tile("close", "Cancel", "", func() -> void: map_view.picking = Callable()))
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	column.add_child(_body)
	_body.add_child(_search_line())
	_body.add_child(_page_line())
	_army_frame = _army_line()
	_body.add_child(_army_frame)
	var scroll: WheelScroll = WheelScroll.new()
	scroll.setup(false, 70.0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for named: String in PAGES:
		var sheet: VBoxContainer = VBoxContainer.new()
		sheet.add_theme_constant_override("separation", 14)
		sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pages[named] = sheet
		list.add_child(sheet)
	_fill_realm()
	_fill_army()
	_fill_units()
	_fill_world()
	_fill_battle()
	_fill_game()
	_nothing = _caption("Nothing here has that in its name.")
	list.add_child(_nothing)
	_spawn_bar = _spawn_line()
	_body.add_child(_spawn_bar)
	var foot: HBoxContainer = HBoxContainer.new()
	_body.add_child(foot)
	_tile_label = _caption("")
	_tile_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_tile_label)
	_cheat_label = _caption("")
	foot.add_child(_cheat_label)
	_show_page()
	Game.game_started.connect(_refresh)
	Game.events_happened.connect(_on_events)
	map_view.selection_changed.connect(func(_army_id: int) -> void: _refresh())
	map_view.hover_changed.connect(func(cell: Vector2i) -> void:
		_tile_label.text = "Tile %d, %d in world %d" % [cell.x, cell.y, map_view.world_index + 1])


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.physical_keycode != KEY_F12:
		return
	if Game.content.debug_tools:
		toggle()
	else:
		hud.show_message("Debug tools are off (data/rules.json debug_tools).")
	get_viewport().set_input_as_handled()


## While a tile is picked: the menu opens again once that is done or dropped.
func _process(_delta: float) -> void:
	if not map_view.picking.is_valid():
		_fold(false)


func toggle() -> void:
	visible = not visible
	if visible:
		_refresh()


## Opens the menu on the page called [param title] (one of [constant PAGES], or what it was called before).
func open_tab(title: String) -> void:
	visible = true
	for named: String in PAGES:
		if named.to_lower() == title.to_lower() or (FORMER.has(title.to_lower()) and FORMER[title.to_lower()] == named):
			page = named
	_search.text = ""
	_show_page()
	_refresh()


## Folds the menu up to its title while a tile is picked, or opens it again.
func _fold(folded: bool) -> void:
	set_process(folded)
	anchor_bottom = 0.0 if folded else 1.0
	offset_top = 44.0
	offset_bottom = 44.0 if folded else -8.0
	if _body != null:
		_body.visible = not folded
		_waiting.visible = folded


## Shows the page chosen, or while something is searched for whatever fits on all of them.
func _show_page() -> void:
	var wanted: String = _search.text.strip_edges()
	var any: bool = false
	for named: String in _pages:
		_page_buttons[named].set_pressed_no_signal(wanted.is_empty() and named == page)
		_pages[named].visible = not wanted.is_empty() or named == page
	for section: Section in _sections:
		any = section.filter(wanted) or any
	_nothing.visible = not any
	_army_frame.visible = not wanted.is_empty() or page in ["Army", "Units"]
	_spawn_bar.visible = wanted.is_empty() and page == "Units" or (not wanted.is_empty() and _unit_rows.any(func(row: UnitRow) -> bool: return row.visible))


# --- The frame ------------------------------------------------------------------------------------------------


func _title_line() -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	var title: Label = Label.new()
	title.text = "Cheats"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	line.add_child(_tile("skip", "End the month", "Many cheats show what they do when the month ends", func() -> void: await Game.begin_end_turn()))
	var close: Button = _tile("close", "", "Close (F12)", toggle)
	close.custom_minimum_size.x = 34.0
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	line.add_child(close)
	return line


func _search_line() -> LineEdit:
	_search = LineEdit.new()
	_search.placeholder_text = "Search all cheats and units"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 34)
	_search.text_changed.connect(func(_text: String) -> void: _show_page())
	return _search


func _page_line() -> GridContainer:
	var line: GridContainer = GridContainer.new()
	line.columns = 3
	line.add_theme_constant_override("h_separation", 5)
	line.add_theme_constant_override("v_separation", 5)
	for named: String in PAGES:
		var button: Button = _tile(PAGES[named], named, "", func() -> void:
			page = named
			_search.text = ""
			_show_page())
		button.toggle_mode = true
		_page_buttons[named] = button
		line.add_child(button)
	return line


## Who the cheats of the page Army are for.
func _army_line() -> PanelContainer:
	var frame: PanelContainer = _framed()
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	frame.add_child(line)
	_army_face = TextureRect.new()
	_army_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_army_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_army_face.custom_minimum_size = Vector2(34, 34)
	line.add_child(_army_face)
	_army_name = Label.new()
	_army_name.clip_text = true
	_army_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_army_name)
	_army_facts = _caption("")
	line.add_child(_army_facts)
	return frame


## Under the list of units: the one chosen, how many, and where they go.
func _spawn_line() -> PanelContainer:
	var frame: PanelContainer = _framed()
	var column: VBoxContainer = VBoxContainer.new()
	frame.add_child(column)
	var top: HBoxContainer = HBoxContainer.new()
	column.add_child(top)
	_spawn_label = Label.new()
	_spawn_label.text = "Click a unit"
	_spawn_label.clip_text = true
	_spawn_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_spawn_label)
	_spawn_count = _spin(1, 100, 1)
	_spawn_count.tooltip_text = "How many"
	top.add_child(_spawn_count)
	var actions: HBoxContainer = HBoxContainer.new()
	column.add_child(actions)
	actions.add_child(_tile("take", "Put on the map", "Then click a tile: they appear there as a new army of yours, with a commander if they have none", _spawn_on_map))
	actions.add_child(_army_tile("merge", "Into the selected army", "Commanders appear beside it, each with an army of their own", func() -> void:
		if _spawn_unit.is_empty():
			hud.show_message("Click a unit in the list first.")
			return
		var command: DebugCommand = _army_cheat("add_units")
		command.def_id = _spawn_unit
		command.count = int(_spawn_count.value)
		Game.submit(command)))
	return frame


# --- Pages ----------------------------------------------------------------------------------------------------


func _fill_realm() -> void:
	var stores: Section = _section("Realm", "Resources, some of each")
	var amounts: GridContainer = stores.grid(3)
	for amount: int in [100, 1000, 10000]:
		_add(stores, amounts, _tile("take", "+%d" % amount, "Gold, food, wood, stone, iron and all gems", func() -> void:
			var command: DebugCommand = _cheat("resources")
			command.amount = amount
			Game.submit(command)))
	var work: Section = _section("Realm", "Your sites")
	var works: GridContainer = work.grid(2)
	_add(work, works, _tile("hammer", "Finish buildings", "Everything you build is finished when this month ends", func() -> void: Game.submit(_cheat("finish_buildings"))))
	_add(work, works, _tile("recruits", "Recruit again", "Every site you hold can recruit its full number again this month, and build another ship", func() -> void: Game.submit(_cheat("refill_slots"))))
	var others: Section = _section("Realm", "Relations")
	var relation: HBoxContainer = others.row()
	_relation_player = _plain_picker()
	relation.add_child(_relation_player)
	_relation_level = _plain_picker()
	for level_id: String in Relations.LEVELS:
		_relation_level.add_item(level_id)
	_relation_level.select(Relations.LEVELS.find(Relations.NEUTRAL))
	relation.add_child(_relation_level)
	relation.add_child(_narrow(_tile("flag", "Set", "Your relation to the player chosen here becomes this level", func() -> void:
		var command: DebugCommand = _cheat("set_relation")
		command.owner = _relation_player.get_selected_id()
		command.def_id = Relations.LEVELS[_relation_level.selected]
		Game.submit(command))))
	others.words[relation] = "Set relation to a player: friend, ally, enemy, hostile, war, peace"
	var naga: Section = _section("Realm", "The Naga")
	var sea: GridContainer = naga.grid(2)
	_add(naga, sea, _tile("naga_heir", "Marry the Queen", "All land, people, armies and stores of the Naga are yours, and they are kin. The proposal itself comes with religion",
		func() -> void: Game.submit(_cheat("marry"))))
	_add(naga, sea, _tile("naga_grudge", "Anger them", "As if you had robbed their caravans for years: when the month ends hunters gather, and warriors set out for your coast if they can reach it",
		func() -> void: Game.submit(_cheat("anger")), true))
	var cult: Section = _section("Realm", "The Sunken City cult (selected army)")
	var sunken: GridContainer = cult.grid(2)
	_add(cult, sunken, _army_tile("slave", "50 captives", "The army drags 50 more people along", func() -> void:
		var command: DebugCommand = _army_cheat("captives")
		command.amount = 50
		Game.submit(command)))
	_add(cult, sunken, _army_tile("ocean", "500 sacrifices", "The Perfect Cube the army carries has counted 500 more. At 2000 the Herald changes", func() -> void:
		var command: DebugCommand = _army_cheat("sacrifices")
		command.amount = 500
		Game.submit(command)))
	_add(cult, sunken, _army_tile("unseen", "+20% corruption", "The region where the army stands is 20 percent more corrupted. Open the region's window (click its name below) for the orders", func() -> void:
		var command: DebugCommand = _army_cheat("corrupt")
		command.amount = 20
		Game.submit(command)))
	for phase: String in Stars.PHASES:
		_add(cult, sunken, _tile("stars", "Stars: " + phase, "The stars stand like this from this month on, and you know it", func() -> void:
			var command: DebugCommand = _cheat("stars")
			command.def_id = phase
			Game.submit(command)))
	var empire: Section = _section("Realm", "The Empire (playing the Senator)")
	var favors: GridContainer = empire.grid(3)
	for step: int in [-100, 100, 500]:
		_add(empire, favors, _tile("happy" if step > 0 else "unhappy", "Favor %+d" % step, "The Kaiser's favor", func() -> void:
			var command: DebugCommand = _cheat("add_favor")
			command.amount = step
			Game.submit(command)))
	var wrath: GridContainer = empire.grid(2)
	_add(empire, wrath, _tile("crown", "Kaiser's decree", "The Kaiser issues a decree to the Senator now", func() -> void: Game.submit(_cheat("decree"))))
	_add(empire, wrath, _tile("weak_shots", "Damage +300", "Into the Senator's damage ledger: past what is tolerated, the Empire demands compensation at month end", func() -> void:
		var command: DebugCommand = _cheat("add_damage")
		command.amount = 300
		Game.submit(command)))


func _fill_army() -> void:
	var body: Section = _section("Army", "The selected army")
	var tiles: GridContainer = body.grid(3)
	_add(body, tiles, _army_tile("healing_waters", "Heal", "Everybody is in full health", func() -> void: Game.submit(_army_cheat("heal"))))
	_add(body, tiles, _army_tile("boot", "Full move", "All its movement is back this month", func() -> void: Game.submit(_army_cheat("refill"))))
	_add(body, tiles, _army_tile("portal", "Teleport", "Then click where the army goes, in any world", func() -> void:
		var command: DebugCommand = _army_cheat("teleport")
		_pick_tile("Click where the army goes", func(pos: WorldPos) -> void:
			command.pos = pos
			Game.submit(command))))
	_add(body, tiles, _army_tile("growth", "Next level", "Every unit gets its next level of experience", func() -> void: Game.submit(_army_cheat("level_up"))))
	_add(body, tiles, _army_tile("madness", "Madder", "One more level of madness for every unit that is not immune. At the fifth they are Lost when the month ends", func() -> void:
		var command: DebugCommand = _army_cheat("madden")
		command.amount = Madness.STEP
		Game.submit(command)))
	_add(body, tiles, _army_tile("close", "Kill", "The whole army is gone", func() -> void: Game.submit(_army_cheat("kill")), true))
	var gifts: Section = _section("Army", "Give it something")
	var items: HBoxContainer = gifts.row()
	_item_pick = _picker(Game.content.items.keys(), func(id: String) -> String: return Game.content.get_item(id).name)
	items.add_child(_item_pick)
	items.add_child(_narrow(_army_tile("bag", "Give item", "Into the army's baggage", func() -> void:
		var command: DebugCommand = _army_cheat("give_item")
		command.def_id = _picked(_item_pick)
		Game.submit(command))))
	gifts.words[items] = "Give item, equipment: " + _names_in(_item_pick)
	var traits: HBoxContainer = gifts.row()
	_trait_pick = _picker(Game.content.trait_order, func(id: String) -> String: return Game.content.get_trait(id).name)
	traits.add_child(_trait_pick)
	traits.add_child(_narrow(_army_tile("happy", "Give trait", "To everybody in the army", func() -> void:
		var command: DebugCommand = _army_cheat("give_trait")
		command.def_id = _picked(_trait_pick)
		Game.submit(command))))
	gifts.words[traits] = "Give trait: " + _names_in(_trait_pick)
	var people: Section = _section("Army", "Where it stands")
	_add(people, people.grid(1), _army_tile("people", "100 more people", "100 more free people in the region where the army stands", func() -> void:
		var command: DebugCommand = _army_cheat("people")
		command.amount = 100
		Game.submit(command)))
	var revolt: Section = _section("Army", "Rebellion, when the month ends")
	var risen: GridContainer = revolt.grid(3)
	_add(revolt, risen, _rebellion("people", "Commoners", "", "The commoners of the region where the army stands rise up"))
	_add(revolt, risen, _rebellion("slave", "Slaves", ClassesDef.SLAVES, "Your slaves (at least 10, in regions and armies) rise up"))
	_add(revolt, risen, _rebellion("soldier", "Soldiers", ClassesDef.SOLDIERS, "Your soldiers (at least 34) rise up, garrisons first"))
	_add(revolt, risen, _rebellion("elite", "Elites", ClassesDef.ELITES, "The elites of the region where the army stands (at least 8 then) rise up"))
	_add(revolt, risen, _rebellion("leader", "A leader", ClassesDef.LEADERS, "The commander of the army (not your ruler), or a new one with 30 militia, turns against you"))
	_add(revolt, risen, _rebellion("round", "A year older", "older", "Every rebellion against you has lasted 12 months more: unrest spreads, they raid, and others may rise up"))


func _rebellion(icon: String, called: String, of: String, tip: String) -> Button:
	return _army_tile(icon, called, "Rebellion: " + tip, func() -> void:
		var command: DebugCommand = _army_cheat("rebellion")
		if not of.is_empty():
			command.def_id = of
		Game.submit(command), true)


## Every unit there is with its picture; the one clicked can be put on the map or into the selected army.
func _fill_units() -> void:
	var section: Section = _section("Units", "All units")
	var list: GridContainer = section.grid(2)
	var defs: Array[UnitDef] = []
	defs.assign(Game.content.units.values())
	defs.sort_custom(func(a: UnitDef, b: UnitDef) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0)
	var group: ButtonGroup = ButtonGroup.new()
	for def: UnitDef in defs:
		var row: UnitRow = UnitRow.new(def)
		row.button_group = group
		row.pressed.connect(func() -> void: _choose_unit(def.id))
		list.add_child(row)
		section.words[row] = def.name + " " + def.id
		_unit_rows.append(row)


func _choose_unit(unit_id: String) -> void:
	_spawn_unit = unit_id
	_spawn_label.text = Game.content.get_unit(unit_id).name


func _spawn_on_map() -> void:
	if _spawn_unit.is_empty():
		hud.show_message("Click a unit in the list first.")
		return
	_pick_tile("Click where they appear", func(pos: WorldPos) -> void:
		var command: DebugCommand = _cheat("spawn_units")
		command.def_id = _spawn_unit
		command.count = int(_spawn_count.value)
		command.pos = pos
		Game.submit(command))


func _fill_world() -> void:
	var sight: Section = _section("World", "What you see")
	var switches: GridContainer = sight.grid(1)
	_fog = Switch.new("Fog of war", true)
	_fog.tooltip_text = "Off: you see the whole map and every army. What you explored is kept"
	_fog.toggled.connect(func(on: bool) -> void:
		if Game.core != null and on != Game.core.state.fog and not Game.submit(_cheat("fog")):
			_refresh())
	_add(sight, switches, _fog)
	var minds: Switch = Switch.new("What bands know and want", false)
	minds.tooltip_text = "Bright patch: what a band sees. Orange line: a goal it knows. Violet, dashed: where the Director whispered there is something. Green: on its way home. Question mark: it knows of nothing"
	minds.toggled.connect(func(on: bool) -> void: map_view.minds.visible = on)
	_add(sight, switches, minds)
	var places: Section = _section("World", "Go to")
	_worlds = places.grid(2)
	places.words[_worlds] = "Go to world: " + ", ".join(Game.content.worlds.values().map(func(world: WorldDef) -> String: return world.name))
	var land: Section = _section("World", "Give land to a player")
	_owner_pick = _plain_picker()
	land.add_child(_owner_pick)
	var gifts: GridContainer = land.grid(2)
	_add(land, gifts, _tile("castle", "Give a site", "Then click a site on the map: it goes to the player chosen here", func() -> void:
		_pick_tile("Click a site", func(pos: WorldPos) -> void:
			var command: DebugCommand = _cheat("take_site")
			command.pos = pos
			command.owner = _owner_pick.get_selected_id()
			Game.submit(command))))
	_add(land, gifts, _tile("ground", "Give a region", "Then click a tile on the map: its region, with all sites and full control, goes to the player chosen here", func() -> void:
		_pick_tile("Click a region", func(pos: WorldPos) -> void:
			var command: DebugCommand = _cheat("take_region")
			command.pos = pos
			command.owner = _owner_pick.get_selected_id()
			Game.submit(command))))
	var wild: Section = _section("World", "Monsters and independents")
	var groups: HBoxContainer = wild.row()
	_group_pick = _picker(Game.content.groups.keys(), func(id: String) -> String: return id.capitalize())
	groups.add_child(_group_pick)
	groups.add_child(_narrow(_tile("take", "Put on the map", "Then click where the group appears", func() -> void:
		_pick_tile("Click where the group appears", func(pos: WorldPos) -> void:
			var command: DebugCommand = _cheat("spawn_group")
			command.pos = pos
			command.def_id = _picked(_group_pick)
			Game.submit(command)))))
	wild.words[groups] = "Spawn a group of monsters, put on the map: " + _names_in(_group_pick)
	var creatures: GridContainer = wild.grid(2)
	_add(wild, creatures, _tile("eggs", "Feed the nests", "Every nest of the Carapace Legion gets 100 food", func() -> void:
		var command: DebugCommand = _cheat("feed_nests")
		command.amount = 100
		Game.submit(command)))
	_add(wild, creatures, _tile("carapace_brood", "Every nest raids", "The Carapace Legion sets out from every nest", func() -> void: Game.submit(_cheat("send_nests"))))
	_add(wild, creatures, _tile("deep_view", "Dreamseers set out", "When this month ends, one circle of Deep Ones of every Sunken City goes to take people from the Naga", func() -> void: Game.submit(_cheat("send_horde"))))
	_add(wild, creatures, _tile("swords", "Pirates come", "Every pirate fleet goes for the nearest place of yours it can get to and beat; not while you pay them", func() -> void: Game.submit(_cheat("send_pirates"))))
	_add(wild, creatures, _tile("ocean", "A dead giant sinks", "Whale fall, somewhere in the Abyss; turn the fog of war off to find it", func() -> void: Game.submit(_cheat("sink_whale"))))
	_add(wild, wild.grid(1), _tile("close", "Kill every army on a tile", "Then click the tile to clear", func() -> void:
		_pick_tile("Click a tile to clear", func(pos: WorldPos) -> void:
			for army: ArmyState in Game.core.state.armies_at(pos):
				var command: DebugCommand = _cheat("kill")
				command.army_id = army.id
				if not Game.submit(command):
					return), true))
	var weather: Section = _section("World", "Weather and rules")
	var rules: GridContainer = weather.grid(1)
	_add(weather, rules, _tile("cold", "Frost / thaw", "The fjords in the north freeze over now, or thaw when they are frozen", func() -> void: Game.submit(_cheat("frost"))))
	_regions = Switch.new("Regions and control", true)
	_regions.tooltip_text = "Off: everything your sites pay reaches you, as in a game without regions"
	_regions.toggled.connect(func(on: bool) -> void:
		if Game.core != null and on != Game.core.state.regions and not Game.submit(_cheat("regions")):
			_refresh())
	_add(weather, rules, _regions)
	var director: Section = _section("World", "Game Director")
	_pressure = ProgressBar.new()
	_pressure.custom_minimum_size = Vector2(0, 18)
	_pressure.show_percentage = false
	for part: String in ["background", "fill"]:
		var bar: StyleBoxFlat = StyleBoxFlat.new()
		bar.bg_color = Color(0.8, 0.36, 0.24) if part == "fill" else Color(0.2, 0.19, 0.18)
		bar.set_corner_radius_all(3)
		_pressure.add_theme_stylebox_override(part, bar)
	_pressure.tooltip_text = "Pressure: raids, lost sites and battles, rebellions and hunger raise it, every month eases it. At its peak a breather begins"
	director.add_child(_pressure)
	_director_label = _caption("")
	director.add_child(_director_label)


func _fill_battle() -> void:
	var made_up: Section = _section("Battle", "Test battle, not part of the game")
	_attackers = _troops_line(made_up, "Attackers", "dawn_swordsman*6")
	_defenders = _troops_line(made_up, "Defenders", "militia*8")
	var adder: HBoxContainer = made_up.row()
	_arena_unit = _picker(Game.content.units.keys(), func(id: String) -> String: return Game.content.get_unit(id).name)
	adder.add_child(_arena_unit)
	_arena_count = _spin(1, 40, 6)
	adder.add_child(_arena_count)
	var to: GridContainer = made_up.grid(2)
	_add(made_up, to, _tile("up", "Add to the attackers", "The unit and number chosen above", func() -> void: _add_to(_attackers)))
	_add(made_up, to, _tile("up", "Add to the defenders", "The unit and number chosen above", func() -> void: _add_to(_defenders)))
	var setting: HBoxContainer = made_up.row()
	_terrain_pick = _picker(Game.content.terrain_order, func(id: String) -> String: return Game.content.get_terrain(id).name)
	_terrain_pick.select(maxi(Array(_ids_of(_terrain_pick)).find("plains"), 0))
	_terrain_pick.tooltip_text = "Where it is fought. At sea, add a ship to a side"
	setting.add_child(_terrain_pick)
	var walls: OptionButton = _plain_picker()
	for named: String in ["No wall", "Palisade (town)", "Stone wall (citadel)", "Guard tower", "Anemones (Naga city)", "Anemones (outpost)", "Bone Reef (cult)"]:
		walls.add_item(named)
	walls.tooltip_text = "What the defenders stand behind"
	setting.add_child(walls)
	_battle_seed = _spin(1, 9999, 1)
	_battle_seed.tooltip_text = "Battle seed: the same seed fights the same battle"
	setting.add_child(_battle_seed)
	var charge: Switch = Switch.new("Defenders charge from the gate", false)
	_add(made_up, made_up.grid(1), charge)
	_add(made_up, made_up.grid(1), _tile("swords", "Fight", "Shows the test battle", func() -> void:
		arena.call(_attackers.text, _defenders.text, _picked(_terrain_pick), ["", "town_palisade", "citadel_walls", "guard_tower", "anemone_garden", "anemone_belt", "bone_reef"][walls.selected], int(_battle_seed.value),
			ArmyState.ORDER_SORTIE if charge.button_pressed else ArmyState.ORDER_AUTO)))
	var again: Section = _section("Battle", "Replays")
	_add(again, again.grid(1), _tile("restart", "Show the last battle again", "", func() -> void:
		if _last_battle.is_empty():
			hud.show_message("No battle yet.")
		else:
			replay.show_battle(_last_battle)))
	var speeds: GridContainer = again.grid(SPEEDS.size())
	for speed: float in SPEEDS:
		_add(again, speeds, _tile("speed", "Speed x%d" % int(speed), "How fast replays run", func() -> void: replay.set_speed(speed)))


## One side of the test battle: what it has, as text, and a button that empties it.
func _troops_line(section: Section, side: String, start: String) -> LineEdit:
	var line: HBoxContainer = section.row()
	var label: Label = _caption(side)
	label.custom_minimum_size = Vector2(76, 0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(label)
	var edit: LineEdit = LineEdit.new()
	edit.text = start
	edit.clear_button_enabled = true
	edit.tooltip_text = "unit*count, unit*count; a slash begins another army"
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(edit)
	return edit


func _fill_game() -> void:
	var time: Section = _section("Game", "Time")
	var row: HBoxContainer = time.row()
	_months = _spin(1, 200, 5)
	_months.tooltip_text = "Months"
	row.add_child(_months)
	row.add_child(_tile("play", "The AI plays these months", "The AI plays every side, yours too, then hands the game back", func() -> void: autoplay.call(int(_months.value))))
	time.words[row] = "The AI plays some months for you, autoplay, time, skip"
	var looks: Section = _section("Game", "Display")
	var switches: GridContainer = looks.grid(1)
	var wind: Switch = Switch.new("Trees sway in the wind", true)
	var water: Switch = Switch.new("Moving water", true)
	var effects: Callable = func(_on: bool) -> void: map_view.show_effects(wind.button_pressed, water.button_pressed)
	wind.toggled.connect(effects)
	water.toggled.connect(effects)
	var grid: Switch = Switch.new("Tile grid", true)
	grid.toggled.connect(map_view.show_grid)
	var fps: Switch = Switch.new("Frame rate (F3)", hud.fps_shown())
	fps.toggled.connect(hud.show_fps)
	var calm: Switch = Switch.new("Fewer frames while nothing moves", FrameLimit.on)
	calm.toggled.connect(FrameLimit.use)
	var light: Switch = Switch.new("Sky and light", true)
	light.toggled.connect(func(on: bool) -> void:
		if world_light != null:
			world_light.set_shown(on))
	var night: Switch = Switch.new("Night (preview; rituals will bring it)", false)
	night.toggled.connect(func(on: bool) -> void:
		if world_light != null:
			world_light.set_night(on))
	for switch: Switch in [wind, water, grid, fps, calm, light, night]:
		_add(looks, switches, switch)
	var files: Section = _section("Game", "Changed files")
	var reload: GridContainer = files.grid(2)
	_add(files, reload, _tile("restart", "Reload art", "Reads changed pictures again without restarting", func() -> void:
		PlaceholderArt.clear_cache()
		map_view.refresh_art()
		hud.show_message("Art reloaded (map decorations need a new game).")))
	_add(files, reload, _tile("restart", "Reload data", "Reads data/*.json again: changed stats and prices apply at once (new ids need a new game)", func() -> void:
		var problems: PackedStringArray = Game.reload_content()
		hud.show_message("Data reloaded." if problems.is_empty() else "Data problems: %s" % "; ".join(problems))
		map_view.refresh_art()))


# --- Helpers --------------------------------------------------------------------------------------------------


## What the [Director] remembers of the player in turn, and how many bands it lets go for them.
func _show_director(state: GameState) -> void:
	var me: int = state.current().id
	var memory: DirectorState = Director.memory_of(state, me)
	_pressure.visible = memory != null
	if memory == null:
		_director_label.text = "It paces only human players"
		return
	var def: DirectorDef = Game.content.director
	_pressure.value = memory.pressure
	var plan: Director.Plan = Director.plan_of(state)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Pressure %d of 100, a breather from %d on" % [memory.pressure, def.peak])
	lines.append("Bands after you: %d, it allows %d" % [plan.after[me] if plan.after.has(me) else 0, Director.room_for(Game.content, state, me)])
	if memory.breather > 0:
		lines.append("Breather: %d more months" % memory.breather)
	elif Director.too_calm(Game.content, state, me):
		lines.append("Too calm for %d months: it whispers precisely" % memory.calm)
	else:
		lines.append("Calm for %d months, too calm from %d on" % [memory.calm, def.calm])
	if memory.luck > 0:
		lines.append("Luck: +%d%% to find an item, %d more months" % [def.luck, memory.luck])
	_director_label.text = "\n".join(lines)


func _refresh() -> void:
	if Game.core == null or not visible:
		return
	var state: GameState = Game.core.state
	var army: ArmyState = state.get_army(map_view.selected_army)
	var leader: UnitState = army.commander() if army != null else null
	var leader_def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	_army_face.texture = PlaceholderArt.smooth_texture("units", leader_def.id) if leader_def != null else null
	_army_name.text = leader_def.name if leader_def != null else ("Troops" if army != null else "No army selected")
	_army_facts.text = "%d units, %d moves" % [army.size(), army.ap] if army != null else "Right click one on the map"
	for button: Button in _for_army:
		button.disabled = army == null
	_fog.set_pressed_no_signal(state.fog)
	_fog.queue_redraw()
	_regions.set_pressed_no_signal(state.regions)
	_regions.queue_redraw()
	_cheat_label.text = "%d cheats used in this game" % state.cheats
	_show_director(state)
	_keep_choice(_owner_pick, state, state.current().id, false)
	_keep_choice(_relation_player, state, -1, true)
	for child: Node in _worlds.get_children():
		_worlds.remove_child(child)
		child.queue_free()
	for index: int in state.worlds.size():
		var world: WorldDef = Game.content.get_world(state.worlds[index].def_id)
		_worlds.add_child(_tile("ocean" if state.worlds[index].above >= 0 else "ground", (world.name if world != null else "World %d" % (index + 1)).trim_suffix(" (placeholder)"), "",
			func() -> void: map_view.show_world(index)))


## Fills [param pick] with the players ([param others]: without the one in turn) and keeps the one chosen; at first [param start].
func _keep_choice(pick: OptionButton, state: GameState, start: int, others: bool) -> void:
	var chosen: int = pick.get_selected_id() if pick.selected >= 0 else start
	pick.clear()
	for player: PlayerState in state.players:
		if not others or player.id != state.current().id:
			pick.add_item(player.name, player.id)
	var at: int = pick.get_item_index(chosen)
	pick.select(maxi(at, 0) if pick.item_count > 0 else -1)


func _on_events(events: Array[GameEvent]) -> void:
	for event: GameEvent in events:
		if event.type == GameEvent.BATTLE:
			_last_battle = event.data
	_refresh()


func _cheat(action: String) -> DebugCommand:
	return DebugCommand.create(Game.core.state.current().id, action)


func _army_cheat(action: String) -> DebugCommand:
	var command: DebugCommand = _cheat(action)
	command.army_id = map_view.selected_army
	return command


func _pick_tile(hint: String, then: Callable) -> void:
	hud.show_message(hint + " (right click cancels)")
	_waiting_for.text = hint
	map_view.picking = then
	_fold(true)


func _add_to(line: LineEdit) -> void:
	var part: String = "%s*%d" % [_picked(_arena_unit), int(_arena_count.value)]
	line.text = part if line.text.strip_edges().is_empty() else line.text + "," + part


func _section(on_page: String, title: String) -> Section:
	var section: Section = Section.new(title)
	_pages[on_page].add_child(section)
	_sections.append(section)
	return section


## Puts [param thing] into [param tiles] of [param section], to be found by its name and its explanation.
static func _add(section: Section, tiles: Container, thing: Button) -> void:
	tiles.add_child(thing)
	section.words[thing] = thing.text + " " + thing.tooltip_text


## A button: picture, name, and what it does when the mouse rests on it. [param harms]: with a red edge.
func _tile(icon: String, text: String, tip: String, action: Callable, harms: bool = false) -> Button:
	var made: Button = ModalPanel.button(text, func() -> void:
		# So that keys work on the map again after something was typed.
		get_viewport().gui_release_focus()
		action.call())
	made.icon = PlaceholderArt.smooth_texture("ui", icon)
	made.tooltip_text = tip
	plate(made, harms)
	return made


## A button for the selected army; it cannot be pressed without one.
func _army_tile(icon: String, text: String, tip: String, action: Callable, harms: bool = false) -> Button:
	var made: Button = _tile(icon, text, tip, action, harms)
	_for_army.append(made)
	return made


## The look of every tile.
static func plate(of: Button, harms: bool = false) -> void:
	of.focus_mode = Control.FOCUS_NONE
	of.mouse_filter = Control.MOUSE_FILTER_PASS
	of.flat = false
	of.alignment = HORIZONTAL_ALIGNMENT_LEFT
	of.clip_text = true
	of.expand_icon = true
	of.add_theme_constant_override("icon_max_width", 20)
	of.add_theme_constant_override("h_separation", 7)
	of.add_theme_font_size_override("font_size", 14)
	of.custom_minimum_size = Vector2(0, 34)
	of.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var looks: Dictionary[String, Color] = {"normal": Color(0.16, 0.18, 0.21), "hover": Color(0.24, 0.26, 0.31), "pressed": Color(0.33, 0.29, 0.18),
		"hover_pressed": Color(0.38, 0.33, 0.21), "disabled": Color(0.11, 0.12, 0.14)}
	for state: String in looks:
		var face: StyleBoxFlat = StyleBoxFlat.new()
		face.bg_color = looks[state]
		face.border_color = (RED.darkened(0.25) if harms else Color(0.34, 0.37, 0.43)) if state == "normal" else (GOLD.darkened(0.15) if state != "disabled" else Color(0.2, 0.21, 0.24))
		face.set_border_width_all(1)
		face.set_corner_radius_all(5)
		face.content_margin_left = 8.0
		face.content_margin_right = 8.0
		face.content_margin_top = 4.0
		face.content_margin_bottom = 4.0
		of.add_theme_stylebox_override(state, face)
	of.add_theme_color_override("font_color", Color(0.93, 0.93, 0.9))
	of.add_theme_color_override("font_disabled_color", Color(0.45, 0.46, 0.5))
	of.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.3))


## [param button] beside a drop-down: as wide as it must be.
static func _narrow(button: Button) -> Button:
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.custom_minimum_size.x = 138.0
	return button


static func _framed() -> PanelContainer:
	var frame: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.13, 0.16)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(6)
	frame.add_theme_stylebox_override("panel", style)
	return frame


static func _caption(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", FADED)
	return label


func _spin(low: float, high: float, start: float) -> SpinBox:
	var spin: SpinBox = SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.value = start
	return spin


## An empty drop-down.
static func _plain_picker() -> OptionButton:
	var pick: OptionButton = OptionButton.new()
	pick.fit_to_longest_item = false
	plate(pick)
	return pick


## A drop-down of [param ids], sorted by the names [param name_of] gives them; the id is kept as metadata.
func _picker(ids: Array, name_of: Callable) -> OptionButton:
	var entries: Array[PackedStringArray] = []
	for value: Variant in ids:
		var id: String = str(value)
		entries.append(PackedStringArray([str(name_of.call(id)), id]))
	entries.sort_custom(func(a: PackedStringArray, b: PackedStringArray) -> bool: return a[0].naturalnocasecmp_to(b[0]) < 0)
	var pick: OptionButton = _plain_picker()
	for entry: PackedStringArray in entries:
		pick.add_item(entry[0])
		pick.set_item_metadata(pick.item_count - 1, entry[1])
	return pick


func _picked(pick: OptionButton) -> String:
	return str(pick.get_item_metadata(pick.selected)) if pick.selected >= 0 else ""


func _ids_of(pick: OptionButton) -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for index: int in pick.item_count:
		ids.append(str(pick.get_item_metadata(index)))
	return ids


func _names_in(pick: OptionButton) -> String:
	var names: PackedStringArray = PackedStringArray()
	for index: int in pick.item_count:
		names.append(pick.get_item_text(index))
	return ", ".join(names)

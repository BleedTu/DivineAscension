class_name NewGameDialog
extends PanelContainer
## Starts a new game against the AI: pick the map's size and the faction to play; the rival plays another. The
## map is random. Random events, and regions and control, can be switched off.

var _events: CheckBox
var _regions: CheckBox
var _size: OptionButton


func _ready() -> void:
	visible = false
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(340, 0)
	add_child(column)
	var title: Label = Label.new()
	title.text = Lang.t("New game: choose your faction")
	column.add_child(title)
	_events = CheckBox.new()
	_events.text = Lang.t("Random events")
	_events.button_pressed = true
	_events.focus_mode = Control.FOCUS_NONE
	_events.tooltip_text = Lang.t("Harvests, plagues, revolts, relics... more often as Chaos rises.")
	_events.visible = Game.content.chaos_enabled
	column.add_child(_events)
	_regions = CheckBox.new()
	_regions.text = Lang.t("Regions and control (trial)")
	_regions.button_pressed = true
	_regions.focus_mode = Control.FOCUS_NONE
	_regions.tooltip_text = Lang.t("The Mortal Realm is divided into regions, and every faction has a share of control on each tile. Of what a site makes, each gets as much as it controls of the site's tile. People live in the regions: they work in farms and mines you build, or become your soldiers.")
	column.add_child(_regions)
	var size_row: HBoxContainer = HBoxContainer.new()
	var size_label: Label = Label.new()
	size_label.text = Lang.t("Map size")
	size_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_row.add_child(size_label)
	_size = OptionButton.new()
	_size.focus_mode = Control.FOCUS_NONE
	_size.tooltip_text = Lang.t("The Mortal Realm's width and height in tiles. Its sky and underworld are as big.")
	for side: int in Game.content.map_sizes:
		_size.add_item(Lang.t("%d x %d") % [side, side], side)
		if side == Game.content.default_map_size:
			_size.select(_size.item_count - 1)
	size_row.add_child(_size)
	column.add_child(size_row)
	for faction_id: String in Game.content.faction_order:
		var faction: FactionDef = Game.content.get_faction(faction_id)
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.text = faction.name
		button.add_theme_color_override("font_color", faction.color)
		button.pressed.connect(func() -> void:
			visible = false
			var setup: GameSetup = Game.default_setup(randi(), faction_id, _size.get_selected_id())
			setup.random_events = _events.button_pressed
			setup.regions = _regions.button_pressed
			Game.start_new_game(setup))
		column.add_child(button)
	var cancel: Button = Button.new()
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.text = Lang.t("Cancel")
	cancel.pressed.connect(func() -> void: visible = false)
	column.add_child(cancel)


func open() -> void:
	visible = true
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

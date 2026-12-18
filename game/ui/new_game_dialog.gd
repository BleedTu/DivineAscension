class_name NewGameDialog
extends PanelContainer
## Starts a new game against the AI: pick the faction to play; the rival plays another. The map is random.
## Random events can be switched off.

var _events: CheckBox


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
	column.add_child(_events)
	for faction_id: String in Game.content.faction_order:
		var faction: FactionDef = Game.content.get_faction(faction_id)
		var button: Button = Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.text = faction.name
		button.add_theme_color_override("font_color", faction.color)
		button.pressed.connect(func() -> void:
			visible = false
			var setup: GameSetup = Game.default_setup(randi(), faction_id)
			setup.random_events = _events.button_pressed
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

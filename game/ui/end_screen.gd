class_name EndScreen
extends PanelContainer
## Shown when the game is won: who won and how, with a new game button. "Look at the map" closes it so the
## final state can be studied; the game accepts no more commands.

signal new_game_requested

var _title: Label
var _text: Label


func _ready() -> void:
	visible = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.09, 0.13, 0.96)
	style.border_color = Color(1.0, 0.85, 0.45, 0.8)
	style.set_border_width_all(2)
	style.set_content_margin_all(18)
	add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.custom_minimum_size = Vector2(440, 0)
	add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 28)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(440, 0)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_text)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	var again: Button = Button.new()
	again.text = Lang.t("New game")
	again.pressed.connect(func() -> void:
		visible = false
		new_game_requested.emit())
	buttons.add_child(again)
	var look: Button = Button.new()
	look.text = Lang.t("Look at the map")
	look.pressed.connect(func() -> void: visible = false)
	buttons.add_child(look)


## Shows the result of the running game, seen by the human player.
func show_result() -> void:
	var state: GameState = Game.core.state
	if not state.is_over():
		return
	var winner: PlayerState = state.players[state.winner]
	var faction: FactionDef = Game.content.get_faction(winner.faction_id)
	var faction_name: String = faction.name if faction != null else winner.faction_id
	var human_won: bool = not winner.is_ai
	_title.text = Lang.t("Victory!") if human_won else Lang.t("Defeat")
	var victory: VictoryDef = Game.content.get_victory(state.victory)
	var how: String = Lang.t("claimed %s and won") % victory.name if victory != null else Lang.t("conquered every rival")
	_text.text = Lang.t("%s (%s) %s in %s, Year %d.") % [winner.name, faction_name, how,
		Game.content.month_for_turn(state.turn).name, Game.content.year_for_turn(state.turn)]
	if state.victory == Usurpers.VICTORY:
		_title.text = Lang.t("Defeat")
		_text.text = Lang.t("Your ruler was overthrown in %s, Year %d. %s goes on without you.") % [Game.content.month_for_turn(state.turn).name, Game.content.year_for_turn(state.turn), faction_name]
	visible = true
	_center.call_deferred()


func _center() -> void:
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)

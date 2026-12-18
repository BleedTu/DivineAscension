class_name RoundReport
extends ModalPanel
## The messages at the start of a month: first the battles you fought when the last month ended, each with
## buttons to watch it, see its statistics or go to where it was fought; then everything else that happened to
## you. Opens by itself when there is news; R (or the top bar) opens the latest one again.

signal view_requested(battle: Dictionary)
signal stats_requested(battle: Dictionary)
signal goto_requested(pos: WorldPos)

const WIDTH: float = 640.0

var _heading: String = Lang.t("Messages")
var _battles: Array[Dictionary] = []
var _lines: PackedStringArray = PackedStringArray()


## Shows a new report: [param battles] are BATTLE event data, [param lines] the other news.
func show_report(heading: String, battles: Array[Dictionary], lines: PackedStringArray) -> void:
	_heading = heading
	_battles = battles.duplicate()
	_lines = lines.duplicate()
	reopen()


func reopen() -> void:
	clear_body()
	set_title(_heading)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(WIDTH, clampf(_battles.size() * 112.0 + _lines.size() * 30.0 + 80.0, 90.0, 480.0))
	body.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	scroll.add_child(column)
	if not _battles.is_empty():
		column.add_child(ModalPanel.header(Lang.t("Battle Report")))
	var viewer: int = Game.core.state.current().id if Game.core != null else -1
	for battle: Dictionary in _battles:
		column.add_child(_battle_entry(battle, viewer))
	if not _lines.is_empty():
		column.add_child(ModalPanel.header(Lang.t("Events")))
		for line: String in _lines:
			var label: Label = Label.new()
			label.text = line
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.custom_minimum_size = Vector2(WIDTH - 24.0, 0)
			column.add_child(label)
	if _battles.is_empty() and _lines.is_empty():
		var quiet: Label = Label.new()
		quiet.text = Lang.t("Nothing to report.")
		column.add_child(quiet)
	var ok: Button = ModalPanel.button(Lang.t("Ok"), close)
	ok.custom_minimum_size = Vector2(120, 0)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(ok)
	body.add_child(row)
	visible = true


func _battle_entry(battle: Dictionary, viewer: int) -> PanelContainer:
	var entry: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.155, 0.14)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(6)
	entry.add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	entry.add_child(column)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	column.add_child(line)
	line.add_child(MiniIcon.make(MiniIcon.Kind.SWORDS, 22.0))
	var text: Label = Label.new()
	text.text = Lang.t("There has been a battle at %s. %s") % [BattleStats.place_name(battle), BattleStats.outcome(battle, viewer)]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	buttons.add_child(ModalPanel.button(Lang.t("View"), func() -> void: view_requested.emit(battle)))
	buttons.add_child(ModalPanel.button(Lang.t("Stats"), func() -> void: stats_requested.emit(battle)))
	buttons.add_child(ModalPanel.button(Lang.t("Go to"), func() -> void:
		close()
		goto_requested.emit(WorldPos.from_dict(DictRead.get_dict(battle, "pos")))))
	column.add_child(buttons)
	return entry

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


## "Your troops kept 3 wounds: 2 x Lost eye, 1 x Deep cut." for the wounds [param viewer]'s units kept from
## [param battle] ("" for none).
static func wounds_text(battle: Dictionary, viewer: int) -> String:
	var owners: Array = DictRead.get_array(battle, "owners")
	var mine: Dictionary[int, bool] = {}
	for unit_data: Dictionary in DictRead.get_dict_array(battle, "units"):
		var side: int = DictRead.get_int(unit_data, "side")
		if side < owners.size() and roundi(DictRead.to_float(owners[side], -99.0)) == viewer:
			mine[DictRead.get_int(unit_data, "uid")] = true
	var counts: Dictionary[String, int] = {}
	var total: int = 0
	for wound: Dictionary in DictRead.get_dict_array(battle, "wounds"):
		if mine.has(DictRead.get_int(wound, "unit")):
			var trait_id: String = DictRead.get_string(wound, "trait")
			counts[trait_id] = (counts[trait_id] if counts.has(trait_id) else 0) + 1
			total += 1
	if total == 0:
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for trait_id: String in counts:
		var wound_def: TraitDef = Game.content.get_trait(trait_id)
		parts.append("%d x %s" % [counts[trait_id], wound_def.name if wound_def != null else trait_id])
	return Lang.n("Your troops kept %d wound: %s.", "Your troops kept %d wounds: %s.", total) % [total, ", ".join(parts)]


## "2 of your troops rose a level: 1 x Experienced, 1 x Veteran." for [param viewer]'s units that reached a new
## experience level in [param battle] ("" for none).
static func levels_text(battle: Dictionary, viewer: int) -> String:
	var owners: Array = DictRead.get_array(battle, "owners")
	var mine: Dictionary[int, bool] = {}
	for unit_data: Dictionary in DictRead.get_dict_array(battle, "units"):
		var side: int = DictRead.get_int(unit_data, "side")
		if side < owners.size() and roundi(DictRead.to_float(owners[side], -99.0)) == viewer:
			mine[DictRead.get_int(unit_data, "uid")] = true
	var counts: Dictionary[int, int] = {}
	var total: int = 0
	for entry: Dictionary in DictRead.get_dict_array(battle, "experience"):
		var level: int = DictRead.get_int(entry, "level")
		if level > 0 and mine.has(DictRead.get_int(entry, "unit")):
			counts[level] = (counts[level] if counts.has(level) else 0) + 1
			total += 1
	if total == 0:
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for level: int in range(Game.content.xp_levels.size(), 0, -1):
		if counts.has(level):
			parts.append("%d x %s" % [counts[level], Experience.level_def(Game.content, level).name])
	return Lang.n("%d of your troops rose a level: %s.", "%d of your troops rose a level: %s.", total) % [total, ", ".join(parts)]


## "Your army walked into an ambush." or the like; "" when nobody was ambushed.
static func ambush_text(battle: Dictionary, viewer: int) -> String:
	var side: int = DictRead.get_int(DictRead.get_dict(battle, "field"), "ambusher", -1)
	var owners: Array = DictRead.get_array(battle, "owners")
	if side < 0 or side >= owners.size():
		return ""
	if roundi(DictRead.to_float(owners[side], -9.0)) == viewer:
		return Lang.t("You struck from ambush.")
	return Lang.t("The enemy struck from ambush.")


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
	var ambush: String = ambush_text(battle, viewer)
	if not ambush.is_empty():
		text.text += " " + ambush
	var wounds: String = wounds_text(battle, viewer)
	if not wounds.is_empty():
		var hurt: Label = Label.new()
		hurt.text = wounds
		hurt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hurt.add_theme_color_override("font_color", TraitIcon.FLAW.lightened(0.2))
		column.add_child(hurt)
	var risen: String = levels_text(battle, viewer)
	if not risen.is_empty():
		var learned: Label = Label.new()
		learned.text = risen
		learned.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		learned.add_theme_color_override("font_color", TraitIcon.BOON.lightened(0.2))
		column.add_child(learned)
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

class_name BattleTopBar
extends Control
## The bar over the battle screen, in icons. In a battle: pause, speed, restart and skip with the round on the left, your troops
## against the enemy's in the middle, the switches (banners, damage numbers, overview map), help and close on the right. While
## it shows your troops ([method for_troops]) the left tells whether you attack or defend and how many stand on each side. Under
## it, only when there is something to say: a short notice, how a battle ended, or the help (F1).

signal pause_pressed
signal speed_pressed
signal restart_pressed
signal skip_pressed
signal banners_pressed
signal numbers_pressed
signal overview_pressed
signal close_pressed

const HEIGHT: float = 44.0
const SIDE: float = 32.0
const BACK: Color = Color(0.07, 0.065, 0.06, 0.93)
const RIM: Color = Color(0.35, 0.29, 0.17)
const BOX: Color = Color(0.05, 0.05, 0.06, 0.88)

var pause: IconButton
var speed: IconButton
var restart: IconButton
var skip: IconButton
var banners: IconButton
var numbers: IconButton
var overview: IconButton
var preview: IconButton
var help: IconButton
var close: IconButton

var _left: HBoxContainer
var _right: HBoxContainer
var _facts: HBoxContainer
var _round: Label
var _notice: PanelContainer
var _notice_text: Label
var _result: PanelContainer
var _help_box: PanelContainer
var _muster: bool = false
## The troop view is in Troop mode, else in Position mode.
var _troops: bool = false
## The troops shown are not yours: they can only be looked at.
var _looking: bool = false
var _names: PackedStringArray = PackedStringArray(["", ""])
var _colors: Array[Color] = [Color.BLUE, Color.RED]
var _counts: Vector2i = Vector2i.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_left = _row()
	_right = _row()
	pause = _add(_left, "pause", pause_pressed.emit)
	speed = _add(_left, "speed", speed_pressed.emit)
	restart = _add(_left, "restart", restart_pressed.emit).explain(Lang.t("Restart"), Lang.t("Play the battle again from the start."), "R")
	skip = _add(_left, "skip", skip_pressed.emit).explain(Lang.t("Skip"), Lang.t("Go straight to the result."), Lang.t("Space"))
	_facts = HBoxContainer.new()
	_facts.add_theme_constant_override("separation", 12)
	_left.add_child(_facts)
	_round = _label(16)
	_round.mouse_filter = Control.MOUSE_FILTER_STOP
	_round.tooltip_text = Lang.t("The round shown, of the most a battle can last.")
	_left.add_child(_icon("round", Lang.t("The round shown, of the most a battle can last.")))
	_left.add_child(_round)
	preview = _add(_right, "far_view", _toggle_preview)
	banners = _add(_right, "flag", banners_pressed.emit).explain(Lang.t("Banners"), Lang.t("A flag over each army with its commander and troops."), "B")
	numbers = _add(_right, "damage_numbers", numbers_pressed.emit)
	overview = _add(_right, "overview_map", overview_pressed.emit).explain(Lang.t("Map"), Lang.t("The whole field small in a corner. Click it to look there."), "M")
	help = _add(_right, "help", toggle_help).explain(Lang.t("Help"), Lang.t("All clicks and keys of this screen."), "F1")
	close = _add(_right, "close", close_pressed.emit)
	_notice = _box()
	_notice_text = _label(15)
	_notice.add_child(_notice_text)
	_result = _box()
	_help_box = _box()
	show_play(false, 1.0, false, false)
	show_numbers(0)
	_show_preview()


func _row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	return row


func _add(row: HBoxContainer, icon: String, action: Callable) -> IconButton:
	var button: IconButton = IconButton.make(icon, SIDE, action)
	row.add_child(button)
	return button


func _label(font_size: int, color: Color = Color(0.95, 0.92, 0.85)) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _icon(icon: String, tip: String, side: float = 20.0) -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.texture = PlaceholderArt.texture("ui", icon)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(side, side)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.tooltip_text = tip
	return picture


func _box() -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BOX
	style.border_color = RIM
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	box.add_theme_stylebox_override("panel", style)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.visible = false
	add_child(box)
	return box


## Puts everything in its place on a screen [param wide] across.
func fit(wide: float) -> void:
	position = Vector2.ZERO
	size = Vector2(wide, HEIGHT)
	_place()


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_place()


func _place() -> void:
	for row: HBoxContainer in [_left, _right] as Array[HBoxContainer]:
		row.size = row.get_combined_minimum_size()
		row.position.y = (HEIGHT - row.size.y) * 0.5
	_left.position.x = 10.0
	_right.position.x = size.x - _right.size.x - 10.0
	var under: float = HEIGHT + 8.0
	for box: PanelContainer in [_result, _notice] as Array[PanelContainer]:
		if box.visible:
			box.size = box.get_combined_minimum_size()
			box.position = Vector2((size.x - box.size.x) * 0.5, under)
			under += box.size.y + 6.0
	if _help_box.visible:
		_help_box.size = _help_box.get_combined_minimum_size()
		_help_box.position = Vector2(size.x - _help_box.size.x - 10.0, HEIGHT + 8.0)


## The bar of a battle between [param names] (yours first) in their [param colors].
func for_battle(names: PackedStringArray, colors: Array[Color]) -> void:
	_muster = false
	_names = names
	_colors = colors
	_counts = Vector2i(-1, -1)
	_result.visible = false
	_help_box.visible = false
	_switch()


## The bar over your troops ([param troop_mode]: in Troop mode): [param own] units in [param armies] armies, [param foes] enemies.
func for_troops(attacking: bool, own: int, armies: int, foes: int, troop_mode: bool) -> void:
	_muster = true
	_looking = false
	_troops = troop_mode
	if _help_box.visible:
		_fill_help()
	_result.visible = false
	for child: Node in _facts.get_children():
		_facts.remove_child(child)
		child.queue_free()
	_fact("order_advance" if attacking else "strength", "", Lang.t("You attack.") if attacking else Lang.t("You stand here and defend."))
	_fact("people", str(own), Lang.t("Your units on this field."))
	_fact("leader", str(armies), Lang.t("Your commanders with an army on this field."))
	if foes > 0:
		_fact("swords", str(foes), Lang.t("Enemy units on this field."), Color(1.0, 0.55, 0.48))
	_switch()
	preview.visible = attacking


## The bar over troops that are not yours: [param named] who they are, in [param color], with [param units] units, [param leaders]
## commanders and [param strength] fighting strength.
func for_look(named: String, color: Color, units: int, leaders: int, strength: int) -> void:
	_muster = true
	_looking = true
	if _help_box.visible:
		_fill_help()
	_result.visible = false
	for child: Node in _facts.get_children():
		_facts.remove_child(child)
		child.queue_free()
	_fact("far_view", named, Lang.t("You look at them from afar. Right click a unit to see its stats."), color)
	_fact("people", str(units), Lang.t("Their units here."))
	if leaders > 0:
		_fact("leader", str(leaders), Lang.t("Their commanders here."))
	_fact("swords", str(strength), Lang.t("Their fighting strength"))
	_switch()


func _switch() -> void:
	for button: IconButton in [pause, speed, restart, skip] as Array[IconButton]:
		button.visible = not _muster
	_facts.visible = _muster
	_round.visible = not _muster
	_left.get_child(_round.get_index() - 1).set("visible", not _muster)
	preview.visible = false
	queue_redraw()


func _fact(icon: String, text: String, tip: String, color: Color = Color(0.95, 0.92, 0.85)) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(_icon(icon, tip, 22.0))
	if not text.is_empty():
		var label: Label = _label(16, color)
		label.text = text
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.tooltip_text = tip
		row.add_child(label)
	_facts.add_child(row)


## How the battle is played now; [param last]: no other battle waits behind it.
func show_play(paused: bool, at_speed: float, done: bool, more: bool) -> void:
	pause.icon_id = "play" if paused else "pause"
	pause.lit = paused
	pause.disabled = done
	pause.explain(Lang.t("Play") if paused else Lang.t("Pause"), Lang.t("Stop or go on with the battle."), "P")
	speed.lit = at_speed > 1.0
	speed.mark = "x%d" % roundi(at_speed) if at_speed > 1.0 else ""
	speed.disabled = done
	speed.explain(Lang.t("Speed"), Lang.t("Three times as fast, or normal again."), "F")
	skip.disabled = done
	close.icon_id = "skip" if done and more else "close"
	close.explain(Lang.t("Next battle") if done and more else Lang.t("Close"), Lang.t("There is another battle to see.") if done and more else Lang.t("Back to the map."), Lang.t("Esc"))


func show_round(now: int, most: int) -> void:
	_round.text = "%d / %d" % [now, most] if most > 0 else str(now)


## Which numbers strikes show: 0 all, 1 only big ones, 2 none.
func show_numbers(which: int) -> void:
	numbers.lit = which < 2
	numbers.mark = "!" if which == 1 else ""
	var names: PackedStringArray = [Lang.t("Numbers: all"), Lang.t("Numbers: big"), Lang.t("Numbers: off")]
	numbers.explain(names[which],
		Lang.t("The damage of every strike, only kills, critical hits and spells, or none. A shield means the strike missed."), "N")


## Your troops and the enemy's still on the field.
func show_counts(yours: int, theirs: int) -> void:
	if _counts != Vector2i(yours, theirs):
		_counts = Vector2i(yours, theirs)
		queue_redraw()


## A short line under the bar; "" for none.
func say(text: String) -> void:
	_notice_text.text = text
	_notice.visible = not text.is_empty()


## How the battle ended: who won, and the fallen of both sides (yours first).
func show_result(winner: String, winner_color: Color, fallen: Vector2i) -> void:
	for child: Node in _result.get_children():
		_result.remove_child(child)
		child.queue_free()
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_icon("crown", "", 26.0))
	var name_label: Label = _label(18, winner_color.lightened(0.45))
	name_label.text = winner
	row.add_child(name_label)
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(14, 0)
	row.add_child(gap)
	for side: int in 2:
		row.add_child(_icon("fallen_warriors", "", 20.0))
		var count: Label = _label(17, _colors[side].lightened(0.45))
		count.text = str(fallen[side])
		row.add_child(count)
	_result.add_child(row)
	_result.visible = true


func toggle_help() -> void:
	_help_box.visible = not _help_box.visible
	help.lit = _help_box.visible
	if _help_box.visible:
		_fill_help()


func _fill_help() -> void:
	for child: Node in _help_box.get_children():
		_help_box.remove_child(child)
		child.queue_free()
	var lines: Array[PackedStringArray] = [
		PackedStringArray([Lang.t("Wheel"), Lang.t("zoom")]),
		PackedStringArray([Lang.t("WASD, arrows, middle drag"), Lang.t("look around")]),
		PackedStringArray([Lang.t("Right click"), Lang.t("stats of a unit")]),
		PackedStringArray([Lang.t("Tab"), Lang.t("hold: see the ground alone")])]
	if _muster and _looking:
		pass
	elif _muster:
		lines.append_array([
			PackedStringArray([Lang.t("Space"), Lang.t("Troop mode or Position mode")]),
			PackedStringArray([Lang.t("1 to 9"), Lang.t("that commander, again: the next of the group")]),
			PackedStringArray([Lang.t("Ctrl + 1 to 9"), Lang.t("give the gold commander this number")]),
			PackedStringArray([Lang.t("Shift + 1 to 9"), Lang.t("group the gold commander with this number")])] as Array[PackedStringArray])
	if _looking and _muster:
		pass
	elif _muster and _troops:
		lines.append_array([
			PackedStringArray([Lang.t("Click a commander's card or flag"), Lang.t("the army you change (gold)")]),
			PackedStringArray([Lang.t("Click a unit"), Lang.t("it joins the gold army, or leaves it")]),
			PackedStringArray([Lang.t("Double click"), Lang.t("all of its kind in that army")]),
			PackedStringArray([Lang.t("Click a commander"), Lang.t("joins with the whole army")]),
			PackedStringArray([Lang.t("Drag"), Lang.t("all in a box")])] as Array[PackedStringArray])
	elif _muster:
		lines.append_array([
			PackedStringArray([Lang.t("Click a unit"), Lang.t("choose it, again: let it go")]),
			PackedStringArray([Lang.t("Double click"), Lang.t("all of its kind; a commander: the whole army")]),
			PackedStringArray([Lang.t("Shift + click"), Lang.t("add to the choice")]),
			PackedStringArray([Lang.t("Drag"), Lang.t("choose all in a box")]),
			PackedStringArray([Lang.t("Click a square"), Lang.t("the chosen units stand there")]),
			PackedStringArray([Lang.t("Right click the ground"), Lang.t("choose nobody")])] as Array[PackedStringArray])
	else:
		lines.append(PackedStringArray([Lang.t("Click a commander"), Lang.t("light up the army")]))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	for line: PackedStringArray in lines:
		for index: int in 2:
			var cell: Label = _label(14, IconButton.GOLD if index == 0 else Color(0.92, 0.9, 0.84))
			cell.text = line[index]
			grid.add_child(cell)
	_help_box.add_child(grid)


func _toggle_preview() -> void:
	UserSettings.preview_attacks = not UserSettings.preview_attacks
	UserSettings.save_settings()
	_show_preview()


func _show_preview() -> void:
	preview.lit = UserSettings.preview_attacks
	preview.explain(Lang.t("Show before attacks"), Lang.t("On: this screen opens when you order an attack."))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_rect(Rect2(0, HEIGHT - 1.0, size.x, 1.0), RIM)
	if not _muster and _counts.x >= 0:
		_draw_strength()


## Where the bar of both sides' troops is: in the middle of the screen, clear of the buttons.
func strength_rect() -> Rect2:
	var beside: float = maxf(_left.position.x + _left.size.x, size.x - _right.position.x) + 16.0
	var wide: float = clampf(size.x - beside * 2.0, 120.0, 560.0)
	return Rect2((size.x - wide) * 0.5, 9.0, wide, HEIGHT - 19.0)


## Your troops against the enemy's: your share in your colour on the left, theirs on the right, each with its name and count.
func _draw_strength() -> void:
	var bar: Rect2 = strength_rect()
	var share: float = float(_counts.x) / float(_counts.x + _counts.y) if _counts.x + _counts.y > 0 else 0.5
	var split: float = bar.size.x * share
	draw_rect(bar.grow(2.0), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(bar.position, Vector2(split, bar.size.y)), _colors[0].darkened(0.15))
	draw_rect(Rect2(bar.position + Vector2(split, 0.0), Vector2(bar.size.x - split, bar.size.y)), _colors[1].darkened(0.15))
	draw_rect(Rect2(bar.position + Vector2(split - 1.0, 0.0), Vector2(2.0, bar.size.y)), Color(0, 0, 0, 0.8))
	var font: Font = ThemeDB.fallback_font
	var at: Vector2 = bar.position + Vector2(8.0, bar.size.y * 0.5 + 5.0)
	var half: float = bar.size.x * 0.5 - 14.0
	var texts: PackedStringArray = ["%s  %s" % [_names[0], BattleReplay.grouped(_counts.x)], "%s  %s" % [BattleReplay.grouped(_counts.y), _names[1]]]
	for index: int in 2:
		var from: Vector2 = at if index == 0 else Vector2(bar.end.x - 8.0 - half, at.y)
		var side: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT if index == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		draw_string_outline(font, from, texts[index], side, half, 14, 3, Color(0, 0, 0, 0.85))
		draw_string(font, from, texts[index], side, half, 14, Color.WHITE)

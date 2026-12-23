class_name RebellionBar
extends PanelContainer
## The rebellion the player fights ([Rebellions]), where [HudLayout] puts it: who rose up where, and a bar with how strong they are in
## percent of what they started with, marked at 100. A click goes to their camp; the button shows what they want
## ([RebellionWindow]). Hidden in calm times.

signal goto_requested(pos: WorldPos)
signal window_requested

## Its shapes: a wide bar with the button beside it, a smaller one, and one standing upright, with little text.
const WIDE: String = "wide"
const BADGE: String = "badge"
const UPRIGHT: String = "upright"

const TITLE: Color = Color(1.0, 0.86, 0.76)

var _shape: String = ""
var _title: Label
## The strength as a number, under the upright bar.
var _percent: Label
var _bar: Strength


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.06, 0.05, 0.86)
	style.border_color = Color(0.72, 0.3, 0.2)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", style)
	arrange(WIDE)
	gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			var at: WorldPos = heart_of(Rebellions.against(Game.core.state, Game.core.state.current().id))
			if at != null:
				goto_requested.emit(at)
			accept_event())


## Builds it anew in [param shape] ([constant WIDE], [constant BADGE], [constant UPRIGHT]), unless it has it already.
func arrange(shape: String) -> void:
	if shape == _shape:
		return
	_shape = shape
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	_title = Parchment.label("", TITLE, 14 if shape == WIDE else 12)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_percent = Parchment.label("", TITLE, 13)
	_percent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar = Strength.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.upright = shape == UPRIGHT
	var wants: Button = ModalPanel.button(Lang.t("Demands"), func() -> void: window_requested.emit())
	if shape != WIDE:
		wants.add_theme_font_size_override("font_size", 12)
	if shape == UPRIGHT:
		_title.queue_free()
		var column: VBoxContainer = VBoxContainer.new()
		column.add_theme_constant_override("separation", 3)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(column)
		column.add_child(TileBar.icon("rebellion", 24.0))
		_bar.custom_minimum_size = Vector2(20, 0)
		_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(_bar)
		_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(_percent)
		column.add_child(wants)
	else:
		_percent.queue_free()
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(line)
		line.add_child(TileBar.icon("rebellion", 26.0 if shape == WIDE else 20.0))
		var column: VBoxContainer = VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(column)
		column.add_child(_title)
		_bar.custom_minimum_size = Vector2(300, 16) if shape == WIDE else Vector2(150, 14)
		column.add_child(_bar)
		wants.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(wants)
	if visible:
		refresh()


func refresh() -> void:
	var state: GameState = Game.core.state
	var seat: PlayerState = Rebellions.against(state, state.current().id)
	visible = seat != null
	if seat == null:
		return
	var region: String = RegionInfo.name_of(seat.rebellion.place.x, seat.rebellion.place.y)
	_bar.strength = Rebellions.percent_of(Game.content, state, seat)
	_bar.most = Game.content.rebellions.most
	_bar.queue_redraw()
	var faction: String = state.players[seat.rebellion.against].faction_id
	tooltip_text = Lang.t("The %s of %s rebel against you. Click: go to their camp.") % [Game.content.classes.of(faction, seat.rebellion.class_id).name, region]
	if _shape == UPRIGHT:
		_percent.text = "%d%%" % _bar.strength
		return
	_title.text = title_of(seat) if _shape == WIDE else Lang.t("Rebellion in %s") % region


## "Rebellion in Swanbury: Commoners".
static func title_of(seat: PlayerState) -> String:
	var rebellion: RebellionState = seat.rebellion
	var faction: String = Game.core.state.players[rebellion.against].faction_id
	return Lang.t("Rebellion in %s: %s") % [RegionInfo.name_of(rebellion.place.x, rebellion.place.y), Game.content.classes.of(faction, rebellion.class_id).name]


## Where to look for the rebels of [param seat]: their camp, else a site or band of theirs, else null.
static func heart_of(seat: PlayerState) -> WorldPos:
	if seat == null:
		return null
	var state: GameState = Game.core.state
	var camp: SiteState = state.get_site(seat.rebellion.camp)
	if camp != null and camp.owner == seat.id:
		return camp.pos
	for site: SiteState in state.sites_of(seat.id):
		return site.pos
	for army: ArmyState in state.armies_of(seat.id, true):
		return army.pos
	return null


## The bar: from nothing to the most they can grow to, with a mark where they started. [member upright]: it fills from below
## and leaves its number to a label.
class Strength:
	extends Control
	var strength: int = 100
	var most: int = 300
	var upright: bool = false

	func _draw() -> void:
		var frame: Rect2 = Rect2(Vector2.ZERO, size)
		var part: float = clampf(strength / float(most), 0.0, 1.0)
		var filled: Rect2 = Rect2(0, size.y * (1.0 - part), size.x, size.y * part) if upright else Rect2(0, 0, size.x * part, size.y)
		draw_rect(frame, Color(0, 0, 0, 0.55))
		draw_rect(filled, Color(0.76, 0.24, 0.15))
		var began: float = roundf(size.y * (1.0 - 100.0 / most)) if upright else roundf(size.x * 100.0 / most)
		draw_line(Vector2(0, began) if upright else Vector2(began, 0), Vector2(size.x, began) if upright else Vector2(began, size.y), Color(1.0, 0.9, 0.7, 0.9), 2.0)
		draw_rect(frame, Color(0.85, 0.7, 0.55, 0.8), false, 1.0)
		if upright:
			return
		draw_string_outline(get_theme_default_font(), Vector2(0, size.y - 3), "%d%%" % strength, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, 4, Color.BLACK)
		draw_string(get_theme_default_font(), Vector2(0, size.y - 3), "%d%%" % strength, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color(1, 0.96, 0.88))

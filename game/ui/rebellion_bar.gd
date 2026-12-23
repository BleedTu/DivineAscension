class_name RebellionBar
extends PanelContainer
## The rebellion the player fights ([Rebellions]), under the worlds: who rose up where, and a bar with how strong they are in
## percent of what they started with, marked at 100. A click goes to their camp; the button shows what they want
## ([RebellionWindow]). Hidden in calm times.

signal goto_requested(pos: WorldPos)
signal window_requested

const WIDE: float = 300.0

## Pixels from the top of the screen.
var top: int = 122
var _title: Label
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
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	line.add_child(TileBar.icon("rebellion", 26.0))
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(column)
	_title = Parchment.label("", Color(1.0, 0.86, 0.76), 14)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_title)
	_bar = Strength.new()
	_bar.custom_minimum_size = Vector2(WIDE, 16)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_bar)
	var wants: Button = ModalPanel.button(Lang.t("Demands"), func() -> void: window_requested.emit())
	wants.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(wants)
	gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			var at: WorldPos = heart_of(Rebellions.against(Game.core.state, Game.core.state.current().id))
			if at != null:
				goto_requested.emit(at)
			accept_event())


func refresh() -> void:
	var state: GameState = Game.core.state
	var seat: PlayerState = Rebellions.against(state, state.current().id)
	visible = seat != null
	if seat == null:
		return
	_title.text = title_of(seat)
	_bar.strength = Rebellions.percent_of(Game.content, state, seat)
	_bar.most = Game.content.rebellions.most
	_bar.queue_redraw()
	tooltip_text = Lang.t("How strong the rebels are, in percent of what they started with. It grows while people join them; it falls when you beat their bands, destroy their camp and take back the land. At %d%% the rest give up.\nClick: go to their camp.") % Game.content.rebellions.give_up
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, top)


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


## The bar: from nothing to the most they can grow to, with a mark where they started.
class Strength:
	extends Control
	var strength: int = 100
	var most: int = 300

	func _draw() -> void:
		var frame: Rect2 = Rect2(Vector2.ZERO, size)
		draw_rect(frame, Color(0, 0, 0, 0.55))
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * clampf(strength / float(most), 0.0, 1.0), size.y)), Color(0.76, 0.24, 0.15))
		var began: float = roundf(size.x * 100.0 / most)
		draw_line(Vector2(began, 0), Vector2(began, size.y), Color(1.0, 0.9, 0.7, 0.9), 2.0)
		draw_rect(frame, Color(0.85, 0.7, 0.55, 0.8), false, 1.0)
		draw_string_outline(get_theme_default_font(), Vector2(0, size.y - 3), "%d%%" % strength, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, 4, Color.BLACK)
		draw_string(get_theme_default_font(), Vector2(0, size.y - 3), "%d%%" % strength, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color(1, 0.96, 0.88))

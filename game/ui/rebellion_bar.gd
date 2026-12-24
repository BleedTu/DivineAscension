class_name RebellionBar
extends PanelContainer
## One rebellion the player fights ([Rebellions]), among the others in [RebellionBars]: who rose up where, and a bar with how strong they are in
## percent of what they started with, marked at 100. A click goes to their camp; the button shows what they want
## ([RebellionWindow]). Hidden in calm times.

signal goto_requested(pos: WorldPos)
signal window_requested

const TITLE: Color = Color(1.0, 0.86, 0.76)

## The seat of its rebels; [constant OLDEST]: whoever has fought the player longest, [constant NONE]: nobody.
const OLDEST: int = -1
const NONE: int = -2

var seat: int = OLDEST

## The strength as a number, under the bar.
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
	_build()
	gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			var at: WorldPos = heart_of(rebels(seat))
			if at != null:
				goto_requested.emit(at)
			accept_event())


func _build() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	column.add_child(TileBar.icon("rebellion", 24.0))
	_bar = Strength.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.upright = true
	_bar.custom_minimum_size = Vector2(20, 0)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_bar)
	_percent = Parchment.label("", TITLE, 13)
	_percent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_percent)
	var wants: Button = ModalPanel.button(Lang.t("Demands"), func() -> void: window_requested.emit())
	wants.add_theme_font_size_override("font_size", 12)
	column.add_child(wants)


func refresh() -> void:
	var state: GameState = Game.core.state
	var shown: PlayerState = rebels(seat)
	visible = shown != null
	if shown == null:
		return
	var region: String = RegionInfo.name_of(shown.rebellion.place.x, shown.rebellion.place.y)
	_bar.strength = Rebellions.percent_of(Game.content, state, shown)
	_bar.most = Rebellions.most_of(Game.content, state, shown)
	_bar.queue_redraw()
	var faction: String = state.players[shown.rebellion.against].faction_id
	tooltip_text = (Lang.t("The %s of %s raid your sites. Click: go where they were seen last.") if EliteRaids.runs(shown) else Lang.t("The %s of %s rebel against you. Click: go to their camp.")) % [Game.content.classes.of(faction, shown.rebellion.class_id).name, region]
	_percent.text = "%d%%" % _bar.strength


## The rebels of seat [param id] when they fight the current player now ([constant OLDEST]: those who have longest), else null.
static func rebels(id: int) -> PlayerState:
	var state: GameState = Game.core.state
	if id == OLDEST:
		return Rebellions.against(state, state.current().id)
	for one: PlayerState in Rebellions.all_against(state, state.current().id):
		if one.id == id:
			return one
	return null


## "Rebellion in Swanbury: Commoners".
static func title_of(who: PlayerState) -> String:
	var rebellion: RebellionState = who.rebellion
	var faction: String = Game.core.state.players[rebellion.against].faction_id
	return Lang.t("Rebellion in %s: %s") % [RegionInfo.name_of(rebellion.place.x, rebellion.place.y), Game.content.classes.of(faction, rebellion.class_id).name]


## Where to look for the rebels of [param who]: their camp, else a site or band of theirs, else null. Of elites, who hide, a band the player
## sees, else where they were seen last.
static func heart_of(who: PlayerState) -> WorldPos:
	if who == null:
		return null
	var state: GameState = Game.core.state
	if EliteRaids.runs(who):
		for army: ArmyState in state.armies_of(who.id, true):
			if not Stealth.hidden_from(Game.content, state, state.current().id, army):
				return army.pos
		return who.rebellion.seen
	var camp: SiteState = state.get_site(who.rebellion.camp)
	if camp != null and camp.owner == who.id:
		return camp.pos
	for site: SiteState in state.sites_of(who.id):
		return site.pos
	for army: ArmyState in state.armies_of(who.id, true):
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

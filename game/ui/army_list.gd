class_name ArmyList
extends WheelScroll
## The commanders on the selected army's tile (troops without one show only on the map; armies waiting to attack count as on the tile they attack), top left: each with its portrait card, name, movement (one
## diamond per point, [ArmyStatus]) and crossed swords when it waits to attack; a builder has a crossed-out army instead of troops. Click one to select it, double click to look at its tile,
## right click to see its troops; the selected one shows what it wears, and a bag that opens its equipment; Shift+click to add it to (or take it out of) the armies that move together. The selected ones are lit.
## [constant SHOWN] of them are seen at once, the others by scrolling: the wheel on the list scrolls it and never zooms the map.

const ROW_SIZE: Vector2 = Vector2(230, 50)
const SHOWN: int = 8
## Side of the little pictures of what the selected commander wears.
const WORN: float = 24.0
const GAP: int = 3

## The bag on the selected commander's card was clicked.
signal equipment_requested(army_id: int)

var map_view: MapView
## The rows, one per commander.
var rows: VBoxContainer = VBoxContainer.new()
var _shown_army: int = -1


func _ready() -> void:
	setup(false, ROW_SIZE.y)
	rows.add_theme_constant_override("separation", GAP)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(rows)
	visible = false


func refresh() -> void:
	visible = false
	for child: Node in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	if Game.core == null or map_view == null:
		return
	var state: GameState = Game.core.state
	var lead: ArmyState = state.get_army(map_view.selected_army)
	if lead == null:
		return
	var chosen: Array[int] = map_view.selected_armies()
	var at: WorldPos = MapView.shown_pos(lead)
	var selected: Control = null
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		if army.owner == lead.owner and not army.leaderless() and MapView.shown_pos(army).equals(at):
			var row: PanelContainer = _row(army, chosen.has(army.id))
			rows.add_child(row)
			if army.id == lead.id:
				selected = row
	visible = rows.get_child_count() > 0
	_fit()
	# The one just selected on the map is in sight; otherwise the list stays where the player scrolled it.
	settle(-1, selected if lead.id != _shown_army else null)
	_shown_army = lead.id


## As high as its rows, at most [constant SHOWN] of them; one notch of the wheel is one row.
func _fit() -> void:
	var tall: float = 0.0
	var count: int = mini(rows.get_child_count(), SHOWN)
	for index: int in count:
		var row: Control = rows.get_child(index)
		var high: float = row.get_combined_minimum_size().y
		tall += high + (GAP if index > 0 else 0)
		# The selected one is higher than the others.
		step = minf(high + GAP, step if index > 0 else INF)
	custom_minimum_size.y = tall
	reset_size()


func _row(army: ArmyState, lit: bool) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = ROW_SIZE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.3, 0.29, 0.28, 0.95) if lit else Color(0.08, 0.075, 0.07, 0.88)
	style.border_color = MapView.BRACKET_COLOR if army.id == map_view.selected_army else Color(0, 0, 0, 0.6)
	style.set_border_width_all(2)
	style.set_content_margin_all(3)
	row.add_theme_stylebox_override("panel", style)
	row.tooltip_text = Lang.t("Click: select.  Double click: show it on the map.  Right click: its troops.  Shift+click: move together with the other lit armies.") \
		+ "\n\n" + movement_text(army)
	var line: HBoxContainer = HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 8)
	row.add_child(line)
	var portrait: ArmyCard = ArmyCard.new()
	portrait.army_id = army.id
	portrait.custom_minimum_size = Vector2(PlaceholderArt.PORTRAIT_CARD, PlaceholderArt.PORTRAIT_CARD)
	line.add_child(portrait)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	line.add_child(column)
	var label: Label = Label.new()
	var leader: UnitState = army.commander()
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	var named: String = (def.name if def != null else Lang.t("Army")).trim_suffix(" (placeholder)")
	label.text = named
	if Leadership.limited(army):
		# Troops (by the command points they take) of what the commanders can lead.
		label.text = "%s   %d / %d" % [named, Leadership.used(Game.content, army), Leadership.of(Game.content, army)]
	else:
		label.text = "%s   %d" % [named, army.units.size()]
	label.add_theme_color_override("font_color", Color.WHITE if lit else Color(0.75, 0.73, 0.7))
	if Builders.leads(Game.content, army):
		# The crossed-out army: this commander leads no troops.
		label.text = named
		var titled: HBoxContainer = HBoxContainer.new()
		titled.mouse_filter = Control.MOUSE_FILTER_IGNORE
		titled.add_theme_constant_override("separation", 8)
		titled.add_child(label)
		titled.add_child(TileBar.icon("no_army", 26.0))
		column.add_child(titled)
		row.tooltip_text = Lang.t("Cannot lead troops") + "\n\n" + row.tooltip_text
		if Orders.at_work(Game.content, Game.core.state, army):
			# At work: a hammer and the months left.
			var site: SiteState = Game.core.state.site_at(army.pos)
			var months: Label = Label.new()
			months.text = "%d" % Builders.months_left(Game.content, site)
			months.add_theme_color_override("font_color", label.get_theme_color("font_color"))
			titled.add_child(TileBar.icon("hammer", 20.0))
			titled.add_child(months)
			row.tooltip_text = "%s: %s\n" % [Game.content.get_site(site.def_id).name, RegionInfo.site_status(site)] + row.tooltip_text
	else:
		column.add_child(label)
	var status: ArmyStatus = ArmyStatus.new()
	status.army_id = army.id
	status.custom_minimum_size = Vector2(150, 16)
	column.add_child(status)
	if army.id == map_view.selected_army and leader != null:
		column.add_child(_worn_row(army, leader))
	var army_id: int = army.id
	row.gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			row.accept_event()
			if click.shift_pressed:
				map_view.toggle_in_group(army_id)
			elif click.double_click:
				map_view.go_to(MapView.shown_pos(Game.core.state.get_army(army_id)))
			else:
				map_view.select_army(army_id)
		elif click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			row.accept_event()
			if not map_view.selected_armies().has(army_id):
				map_view.select_army(army_id)
			map_view.troops_requested.emit(army_id))
	return row


## What [param leader] wears as little pictures, and the bag.
func _worn_row(army: ArmyState, leader: UnitState) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 2)
	var bag: Button = Button.new()
	bag.custom_minimum_size = Vector2(WORN + 6.0, WORN)
	bag.focus_mode = Control.FOCUS_NONE
	bag.icon = PlaceholderArt.smooth_texture("ui", "bag")
	bag.expand_icon = true
	bag.tooltip_text = Lang.t("Equipment (U): %d / %d in the baggage") % [Items.baggage(army).size(), Items.room_of(Game.content, army)]
	ModalPanel.solid(bag)
	for state: String in ["normal", "hover", "pressed"]:
		var plate: StyleBoxFlat = bag.get_theme_stylebox(state) as StyleBoxFlat
		plate.set_border_width_all(1)
		plate.set_content_margin_all(2)
	bag.pressed.connect(func() -> void: equipment_requested.emit(army.id))
	line.add_child(bag)
	var worn: Array[ItemState] = []
	for slot: String in ItemDef.SLOTS:
		worn.append_array(Items.worn(Game.content, army, leader.id, slot))
	for item: ItemState in worn:
		line.add_child(ItemCell.create(ItemCell.Where.SHOWN, WORN if worn.size() <= 8 else 200.0 / worn.size() - 2.0, item))
	return line


## What the diamonds of [param army] say, in words.
static func movement_text(army: ArmyState) -> String:
	var used: int = maxi(army.own_ap(Game.content) - army.points_left(), 0)
	var text: String = Lang.t("Movement: %d left, %d used.") % [army.ap, used]
	if army.restricted() > 0:
		text += "\n" + Lang.t("%d restricted: a slower unit, a wound or a trait holds the commander back. Good for rituals and building, not for moving.") % army.restricted()
	return text


## An army's card as on the map: its owner's colour with its commander's sprite.
class ArmyCard:
	extends Control

	## More movement points than this show as a number instead of diamonds.
	const MAX_DIAMONDS: int = 8

	var army_id: int = -1

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
		if army == null:
			return
		var card: Rect2 = Rect2(Vector2.ZERO, size)
		var color: Color = MapView.owner_color(army.owner)
		draw_rect(card, color.darkened(0.45))
		draw_rect(card, Color(color, 0.35))
		var leader: UnitState = army.commander()
		var art: CanvasTexture = PlaceholderArt.smooth_texture("units", leader.def_id) if leader != null else null
		if art != null:
			PlaceholderArt.draw_in_card(self, art, card)
		draw_rect(card, color.lightened(0.3), false, 1.5)


## The commander's movement as diamonds: white ones to walk with, then filled grey ones, restricted
## ([method ArmyState.restricted]: for rituals and building only), and hollow grey ones, spent, on the right. Crossed swords when the army waits to attack.
class ArmyStatus:
	extends Control

	## More movement points than this show as a number instead of diamonds.
	const MAX_DIAMONDS: int = 8
	const LEFT_COLOR: Color = Color(0.95, 0.95, 0.95)
	const USED_COLOR: Color = Color(0.62, 0.62, 0.62)
	const RESTRICTED_COLOR: Color = Color(1, 1, 1, 0.3)

	var army_id: int = -1

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
		if army == null:
			return
		var most: int = maxi(army.own_ap(Game.content), army.points_left())
		var x: float = 6.0
		if most > MAX_DIAMONDS:
			# Too many to draw (the Debug Hero): one diamond and the numbers.
			var mark: Vector2 = Vector2(x, size.y * 0.5)
			draw_colored_polygon(PackedVector2Array([mark + Vector2(0, -6), mark + Vector2(6, 0), mark + Vector2(0, 6), mark + Vector2(-6, 0)]),
				Color(0.95, 0.95, 0.95))
			draw_string(ThemeDB.fallback_font, Vector2(x + 12, size.y * 0.5 + 5), "%d / %d" % [army.ap, most],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.95, 0.95))
			x += 90.0
			most = 0
		for point: int in most:
			var at: Vector2 = Vector2(x, size.y * 0.5)
			var diamond: PackedVector2Array = PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 0), at + Vector2(0, 6), at + Vector2(-6, 0)])
			if point < army.ap:
				draw_colored_polygon(diamond, LEFT_COLOR)
			elif point < army.points_left():
				draw_colored_polygon(diamond, RESTRICTED_COLOR)
			else:
				diamond.append(diamond[0])
				draw_polyline(diamond, USED_COLOR, 1.5, true)
			x += 15.0
		var fed: int = Provision.fed_of(Game.content, army)
		if fed < 100:
			draw_texture_rect(PlaceholderArt.smooth_texture("ui", "hunger"), Rect2(Vector2(x, 0), Vector2(size.y, size.y)), false)
			draw_string(ThemeDB.fallback_font, Vector2(x + size.y + 3.0, size.y * 0.5 + 5), "%d%%" % fed, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.72, 0.42))
			x += 52.0
		if army.attack_target != null:
			MiniIcon.draw_icon(self, MiniIcon.Kind.SWORDS, Rect2(Vector2(x + 6, 0), Vector2(size.y, size.y)), Color(0.95, 0.95, 0.97))

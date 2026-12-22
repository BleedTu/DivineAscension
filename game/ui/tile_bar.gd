class_name TileBar
extends PanelContainer
## The status bar at the bottom of the map: what is on the tile under the mouse and, where the land is divided into
## regions ([RegionControl]), the region's name, a bar split between everyone who controls it (players and NPC
## factions, each part as wide as its share of all control there, like a pie chart laid flat; grey: nobody's), who
## they are, what is made there and what you get, the region's main tile, and who controls the tile under the mouse.
## In a map view it also says what your strength on the tile is made of.

## Leaves room for the item panel beside it in a 1280 pixel wide window; longer lines wrap.
const BAR_SIZE: Vector2 = Vector2(480, 20)
const NOBODY_COLOR: Color = Color(0.36, 0.36, 0.38)
const MINE_COLOR: Color = Color(1.0, 1.0, 1.0)
const SMALL: int = 12

## One part of the bar: whose, its colour and control.
class Slice:
	var called: String = ""
	var color: Color = NOBODY_COLOR
	var control: int = 0
	var mine: bool = false

var _tile: Label
var _region: VBoxContainer
var _title: Label
var _bar: Control
var _who: HFlowContainer
var _goods: Label
var _main_tile: Label
var _here: Label
var _why: Label
var _slices: Array[Slice] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.06, 0.72)
	style.set_corner_radius_all(4)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 5
	add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 3)
	add_child(column)
	_tile = _line(column, 14)
	_region = VBoxContainer.new()
	_region.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_region.add_theme_constant_override("separation", 3)
	column.add_child(_region)
	_title = _line(_region, 14)
	_title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.74))
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.custom_minimum_size = BAR_SIZE
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.draw.connect(_draw_bar)
	_region.add_child(_bar)
	_who = HFlowContainer.new()
	_who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_who.alignment = FlowContainer.ALIGNMENT_CENTER
	_who.add_theme_constant_override("h_separation", 14)
	_who.add_theme_constant_override("v_separation", 0)
	_region.add_child(_who)
	_goods = _line(_region, SMALL)
	_main_tile = _line(_region, SMALL)
	_here = _line(_region, 13)
	_here.add_theme_color_override("font_color", Color(1.0, 0.93, 0.74))
	_why = _line(_region, SMALL)
	_why.add_theme_color_override("font_color", Color(0.78, 0.78, 0.74))


func _line(into: Container, font_size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(BAR_SIZE.x, 0)
	into.add_child(label)
	return label


## Shows [param text] about the tile [param pos] and its region, [param why] the player is as strong as
## they are there; null: no region.
func show_tile(text: String, pos: WorldPos, why: bool) -> void:
	visible = not text.is_empty()
	_tile.text = text
	var map: RegionMap = RegionControl.on(Game.core.state, pos.world) if pos != null else null
	_region.visible = map != null
	if map != null:
		_show_region(pos.world, map.region_at(pos.cell))
		_fill(_goods, RegionInfo.goods(pos.world, map.region_at(pos.cell)))
		_fill(_here, RegionInfo.tile(pos.world, pos.cell))
		_fill(_why, RegionInfo.reasons(pos.world, pos.cell) if why else "")


## [param text] in [param label], which takes no room without.
func _fill(label: Label, text: String) -> void:
	label.visible = not text.is_empty()
	label.text = text


func _show_region(world: int, region: int) -> void:
	_title.text = RegionInfo.title(world, region)
	var land: bool = not Game.core.state.worlds[world].regions.list[region].ocean
	_bar.visible = land
	_who.visible = land
	_main_tile.visible = land
	_slices = slices_of(world, region)
	_bar.queue_redraw()
	for old: Node in _who.get_children():
		_who.remove_child(old)
		old.queue_free()
	for slice: Slice in _slices:
		var entry: HBoxContainer = HBoxContainer.new()
		entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.add_theme_constant_override("separation", 4)
		var spot: ColorRect = ColorRect.new()
		spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spot.color = slice.color
		spot.custom_minimum_size = Vector2(10, 10)
		spot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entry.add_child(spot)
		var label: Label = Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", SMALL)
		label.text = Lang.t("%s: %d") % [slice.called, slice.control] if slice.control >= 0 else slice.called
		if slice.mine:
			label.add_theme_color_override("font_color", Color(1.0, 0.93, 0.74))
		entry.add_child(label)
		_who.add_child(entry)
	_main_tile.text = RegionInfo.main_tile(world, region)


## Everyone who controls [param region], as far as the current player knows, the strongest first; then what nobody
## controls. Unknown: one part saying so (control -1).
static func slices_of(world: int, region: int) -> Array[Slice]:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var found: Array[Slice] = []
	if not RegionControl.known_to(Game.content, state, me, world, region):
		var unknown: Slice = Slice.new()
		unknown.called = Lang.t("You do not know who controls it")
		unknown.control = -1
		found.append(unknown)
		return found
	var sum: int = 0
	for player: int in RegionControl.strongest(Game.content, state, me, world, region):
		var slice: Slice = Slice.new()
		slice.called = Lang.t("You") if player == me else state.players[player].name
		slice.color = MapView.owner_color(player)
		slice.control = RegionControl.control_of(Game.content, state, player, world, region)
		slice.mine = player == me
		sum += slice.control
		found.append(slice)
	# Less than 2 is only what rounding leaves.
	if sum < 99:
		var rest: Slice = Slice.new()
		rest.called = Lang.t("Nobody")
		rest.control = 100 - sum
		found.append(rest)
	return found


func _draw_bar() -> void:
	var sum: int = 0
	for slice: Slice in _slices:
		sum += maxi(slice.control, 0)
	var font: Font = _bar.get_theme_default_font()
	var left: float = (_bar.size.x - BAR_SIZE.x) * 0.5
	var my_part: Rect2 = Rect2()
	for slice: Slice in _slices:
		var wide: float = BAR_SIZE.x * slice.control / sum if sum > 0 else BAR_SIZE.x
		var part: Rect2 = Rect2(left, 0.0, wide, BAR_SIZE.y)
		_bar.draw_rect(part, slice.color)
		if left > 0.5:
			_bar.draw_rect(Rect2(left - 0.5, 0.0, 1.0, BAR_SIZE.y), Color(0, 0, 0, 0.6))
		if slice.mine:
			my_part = part
		var number: String = "%d" % slice.control if slice.control >= 0 else "?"
		var space: float = font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x
		if space + 6.0 <= wide:
			var ink: Color = Color(0.08, 0.06, 0.04) if slice.color.get_luminance() > 0.45 else Color(1, 1, 1)
			_bar.draw_string(font, Vector2(left + (wide - space) * 0.5, BAR_SIZE.y - 5.5), number, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, ink)
		left += wide
	_bar.draw_rect(Rect2((_bar.size.x - BAR_SIZE.x) * 0.5, 0.0, BAR_SIZE.x, BAR_SIZE.y), Color(0, 0, 0, 0.8), false, 1.0)
	if my_part.has_area():
		_bar.draw_rect(my_part.grow(-1.0), MINE_COLOR, false, 2.0)

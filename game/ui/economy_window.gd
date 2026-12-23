class_name EconomyWindow
extends ModalPanel
## The economy (K, or the Economy button), in games whose regions have people ([Population]): every region where the
## player holds a site or the people obey them, each with its control, people and goods. A click on a heading sorts by it,
## one on a region opens its window ([RegionWindow]).

signal region_requested(world: int, region: int)

const NAME_WIDTH: float = 210.0
const COLUMN: float = 92.0
const ROW_HEIGHT: float = 32.0

## One region of the list.
class Line:
	var place: Vector2i = Vector2i.ZERO
	var named: String = ""
	## In the order of the headings after the name.
	var numbers: PackedInt32Array = PackedInt32Array()
	## The same as shown.
	var shown: PackedStringArray = PackedStringArray()
	var commander: int = GameState.NOBODY

## Which heading sorts the list (0: the name; -1: the order they came to you), and whether the largest come last.
var _sorted_by: int = -1
var _upward: bool = false


func open() -> void:
	refresh()
	visible = true
	move_to_front()


func refresh() -> void:
	clear_body()
	set_title(Lang.t("Economy"))
	var found: Array[Line] = lines()
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	list.add_child(_headings())
	for line: Line in found:
		list.add_child(_row(line))
	if found.is_empty():
		list.add_child(Parchment.label(Lang.t("No region is yours yet: hold a site in one, or control it until its people obey you.")))
	add_scrolled(Parchment.box(list), NAME_WIDTH + COLUMN * headings().size() + 16.0)
	var exit: Button = ModalPanel.button(Lang.t("Exit (Esc)"), close)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(exit)


## The headings after the name: a symbol ("resource:" and a resource's id, or one of the interface's) and what it means.
static func headings() -> Array[PackedStringArray]:
	return [PackedStringArray(["castle", Lang.t("Your control of the region, in percent")]),
		PackedStringArray(["people", Lang.t("Free people: they can work or become soldiers")]),
		PackedStringArray(["hammer", Lang.t("People at work")]),
		PackedStringArray(["growth", Lang.t("Growth each month")]),
		PackedStringArray(["resource:food", Lang.t("Food you get, of what is made")]),
		PackedStringArray(["resource:gold", Lang.t("Gold you get, of what is made")]),
		PackedStringArray(["flag", Lang.t("Sites you hold there")])]


## Your regions, sorted as chosen.
func lines() -> Array[Line]:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var found: Array[Line] = []
	for place: Vector2i in RegionInfo.own_regions():
		var line: Line = Line.new()
		line.place = place
		line.named = RegionInfo.name_of(place.x, place.y)
		var people: RegionInfo.People = RegionInfo.people(place.x, place.y)
		line.commander = people.commander
		var goods: RegionInfo.Goods = RegionInfo.goods(place.x, place.y)
		var held: int = 0
		for site: SiteState in RegionControl.sites_in(Game.content, state, place.x, place.y):
			held += 1 if site.owner == me else 0
		line.numbers = PackedInt32Array([RegionControl.control_of(Game.content, state, me, place.x, place.y), people.free, people.working,
			people.born, goods.got["food"] if goods.got.has("food") else 0, goods.got["gold"] if goods.got.has("gold") else 0, held])
		for index: int in line.numbers.size():
			line.shown.append("%d" % line.numbers[index])
		line.shown[3] = "%+d" % people.born
		line.shown[4] += "/%d" % (goods.made["food"] if goods.made.has("food") else 0)
		line.shown[5] += "/%d" % (goods.made["gold"] if goods.made.has("gold") else 0)
		found.append(line)
	if _sorted_by == 0:
		found.sort_custom(func(a: Line, b: Line) -> bool: return a.named.naturalnocasecmp_to(b.named) < 0 if _upward else a.named.naturalnocasecmp_to(b.named) > 0)
	elif _sorted_by > 0:
		var at: int = _sorted_by - 1
		found.sort_custom(func(a: Line, b: Line) -> bool:
			if a.numbers[at] == b.numbers[at]:
				return a.named.naturalnocasecmp_to(b.named) < 0
			return a.numbers[at] < b.numbers[at] if _upward else a.numbers[at] > b.numbers[at])
	return found


## Sorts by [param heading] (0: the name); again: the other way round.
func sort_by(heading: int) -> void:
	_upward = not _upward if heading == _sorted_by else heading == 0
	_sorted_by = heading
	refresh()


func _headings() -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	line.add_child(_heading(0, "", Lang.t("Region"), NAME_WIDTH))
	var signs: Array[PackedStringArray] = headings()
	for index: int in signs.size():
		line.add_child(_heading(index + 1, signs[index][0], signs[index][1], COLUMN))
	return line


func _heading(index: int, symbol: String, text: String, wide: float) -> Button:
	var pick: Button = Button.new()
	pick.flat = true
	pick.focus_mode = Control.FOCUS_NONE
	pick.custom_minimum_size = Vector2(wide, 30)
	pick.tooltip_text = (text + "\n" if not symbol.is_empty() else "") + Lang.t("Click: sort by this")
	pick.pressed.connect(sort_by.bind(index))
	var inside: HBoxContainer = HBoxContainer.new()
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.alignment = BoxContainer.ALIGNMENT_BEGIN if symbol.is_empty() else BoxContainer.ALIGNMENT_END
	if symbol.is_empty():
		inside.add_child(Parchment.label(text, Parchment.FADED_INK, 14))
	elif symbol.begins_with("resource:"):
		var good: ResourceIcon = ResourceIcon.make(symbol.trim_prefix("resource:"), 20.0)
		good.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inside.add_child(good)
	else:
		inside.add_child(TileBar.icon(symbol, 20.0))
	if index == _sorted_by:
		inside.add_child(TileBar.icon("up" if _upward else "down", 12.0))
	LandWindow.ignore_mouse(inside)
	pick.add_child(inside)
	return pick


func _row(line: Line) -> Button:
	var row: Button = Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.tooltip_text = RegionInfo.obeyed(line.commander)
	row.pressed.connect(func() -> void: region_requested.emit(line.place.x, line.place.y))
	var cells: HBoxContainer = HBoxContainer.new()
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cells.add_theme_constant_override("separation", 0)
	var title: HBoxContainer = HBoxContainer.new()
	title.custom_minimum_size = Vector2(NAME_WIDTH, 0)
	title.add_child(TileBar.icon("crown", 18.0, MapView.owner_color(line.commander) if line.commander >= 0 else TileBar.DIM))
	title.add_child(Parchment.label(line.named))
	cells.add_child(title)
	for text: String in line.shown:
		var number: Label = Parchment.label(text)
		number.custom_minimum_size = Vector2(COLUMN, 0)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cells.add_child(number)
	LandWindow.ignore_mouse(cells)
	row.add_child(cells)
	return row

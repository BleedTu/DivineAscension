class_name EconomyWindow
extends ModalPanel
## The economy (K, or the Economy button), in games whose regions have people ([Population]), on four pages:
##
## - food and upkeep: what the stores give each month ([Provision]), with a slider and a rank for all armies, all regions
##   and all buildings, and for each of them apart ([SetShareCommand]);
## - population: the classes of the people, their taxes and how they feel ([PopulationPage]);
## - regions: every region where the player holds a site or the people obey them, each with its control, people and goods.
##   A click on a heading sorts by it, one on a region opens its window ([RegionWindow]).

signal region_requested(world: int, region: int)
## The player wants to decide about the leaders who are their prisoners ([ThroneWindow]).
signal judge_requested

const NAME_WIDTH: float = 210.0
const COLUMN: float = 92.0
const ROW_HEIGHT: float = 32.0
const FOOD: String = "food"
const UPKEEP: String = "upkeep"
const REGIONS: String = "regions"
const PEOPLE: String = "people"
const PAGES: PackedStringArray = [PEOPLE, FOOD, UPKEEP, REGIONS]
## The columns of the food and upkeep pages: who, what they need, the slider, its percent, the rank and what comes of it.
const WIDTHS: PackedFloat32Array = [240.0, 125.0, 200.0, 56.0, 100.0, 130.0, 34.0]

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
var page: String = PEOPLE
## The class and region the population page shows ("" and all at first).
var _class: String = ""
var _place: Vector2i = Classes.ALL


func open(at: String = "") -> void:
	if PAGES.has(at):
		page = at
	refresh()
	visible = true
	move_to_front()


func refresh() -> void:
	clear_body()
	set_title(Lang.t("Economy"))
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 10)
	var names: PackedStringArray = [Lang.t("Population"), Lang.t("Food"), Lang.t("Upkeep"), Lang.t("Regions")]
	for index: int in PAGES.size():
		var tab: Button = ModalPanel.button(names[index], func() -> void:
			page = PAGES[index]
			_seen = 0
			refresh())
		tab.toggle_mode = true
		tab.button_pressed = page == PAGES[index]
		tab.custom_minimum_size = Vector2(120, 0)
		tabs.add_child(tab)
	body.add_child(tabs)
	if page == REGIONS:
		_show_regions()
	elif page == PEOPLE:
		_show_people()
	else:
		_show_shares()
	var exit: Button = ModalPanel.button(Lang.t("Exit (Esc)"), close)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(exit)


## How far down the page was scrolled before it was built anew.
var _seen: int = 0


## Adds [param inside], scrolled to where it was.
func _add_page(inside: Control, wide: float) -> void:
	var scroll: ScrollContainer = add_scrolled(inside, wide)
	scroll.get_v_scroll_bar().value_changed.connect(func(value: float) -> void: _seen = roundi(value))
	var seen: int = _seen
	(func() -> void:
		if is_instance_valid(scroll):
			scroll.scroll_vertical = seen).call_deferred()


## The food or upkeep page: the stores, then all of them, then each apart.
func _show_shares() -> void:
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	var plan: Provision.Plan = Provision.forecast(Game.content, state, player)
	var claims: Array[Provision.Claim] = plan.food if page == FOOD else plan.upkeep
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	var income: Dictionary[String, int] = Economy.income_of(Game.content, state, player.id)
	var goods: PackedStringArray = PackedStringArray([FOOD]) if page == FOOD else PackedStringArray()
	for claim: Provision.Claim in claims:
		if not goods.has(claim.good):
			goods.append(claim.good)
	for good: String in goods:
		list.add_child(_store(good, player.resources[good] if player.resources.has(good) else 0, income[good] if income.has(good) else 0,
			plan.asked()[good] if plan.asked().has(good) else 0, plan.taken[good] if plan.taken.has(good) else 0))
	list.add_child(_captions())
	if page == UPKEEP:
		_add_group(list, Provision.UPKEEP, Lang.t("All buildings"), "upkeep", claims)
		if claims.is_empty():
			list.add_child(Parchment.label(Lang.t("None of your buildings needs upkeep now."), Parchment.FADED_INK))
	else:
		_add_group(list, Provision.ARMIES, Lang.t("All armies"), "soldier", claims.filter(func(claim: Provision.Claim) -> bool: return claim.army != null))
		list.add_child(HSeparator.new())
		_add_group(list, Provision.REGIONS, Lang.t("All regions"), "people", claims.filter(func(claim: Provision.Claim) -> bool: return claim.region != null))
	var hint: Label = Parchment.label(Lang.t("The land feeds the people a region started with; the others eat from your store, and so do soldiers. Changes count from next month on, and people and soldiers take up to three months to starve or recover.")
		if page == FOOD else Lang.t("A building that does not get its upkeep makes less from next month on, down to half."), Parchment.FADED_INK, 13)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(hint)
	var wide: float = 16.0
	for width: float in WIDTHS:
		wide += width
	_add_page(Parchment.box(list), wide + 8.0 * (WIDTHS.size() - 1))


## One good: what is in store, comes in and goes out; in red when it does not reach.
static func _store(good: String, stock: int, made: int, asked: int, taken: int) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.add_child(ResourceIcon.make(good, 22.0))
	line.add_child(Parchment.label(Lang.t("%d in store, %+d made, %d needed each month") % [stock, made, asked]))
	if taken < asked:
		line.add_child(Parchment.label(Lang.t("Too little: only %d can be given") % taken, SHORT))
	elif made < asked:
		line.add_child(Parchment.label(Lang.n("It lasts %d more month", "It lasts %d more months", floori(stock / float(asked - made))) % floori(stock / float(asked - made)), SHORT))
	return line


const SHORT: Color = Color(0.66, 0.14, 0.08)


func _captions() -> HBoxContainer:
	var line: HBoxContainer = _columns()
	var words: PackedStringArray = [Lang.t("Who"), Lang.t("needs"), Lang.t("gets"), "", Lang.t("when short"),
		Lang.t("well fed") if page == FOOD else Lang.t("makes"), ""]
	for index: int in words.size():
		_put(line, Parchment.label(words[index], Parchment.FADED_INK, 13), index)
	return line


static func _columns() -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.custom_minimum_size = Vector2(0, 28)
	return line


static func _put(line: HBoxContainer, cell: Control, column: int) -> void:
	cell.custom_minimum_size.x = WIDTHS[column]
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(cell)


## The row for all of [param claims] under [param key], then one for each.
func _add_group(list: VBoxContainer, key: String, named: String, symbol: String, claims: Array[Provision.Claim]) -> void:
	var need: Dictionary[String, int] = {}
	for claim: Provision.Claim in claims:
		need[claim.good] = (need[claim.good] if need.has(claim.good) else 0) + claim.need
	list.add_child(_share_row(key, named, TileBar.icon(symbol, 20.0), need, Control.new()))
	for claim: Provision.Claim in claims:
		list.add_child(_share_row(claim.key, _named(claim), _sign_of(claim), {claim.good: claim.need} as Dictionary[String, int], _outcome(claim)))


static func _named(claim: Provision.Claim) -> String:
	if claim.army != null:
		var leader: UnitDef = Game.content.get_unit(claim.army.commander().def_id) if not claim.army.leaderless() else null
		return "%s (%d)" % [leader.name.trim_suffix(" (placeholder)") if leader != null else Lang.t("Guard"), claim.army.units.size()]
	if claim.region != null:
		return RegionInfo.name_of(claim.place.x, claim.place.y)
	return "%s (%d)" % [Game.content.get_site(claim.sites[0].def_id).name, claim.sites.size()]


static func _sign_of(claim: Provision.Claim) -> Control:
	if not claim.sites.is_empty():
		return LandWindow.face(claim.sites[0].def_id, 24.0, true)
	return TileBar.icon("soldier" if claim.army != null else "people", 16.0, MapView.owner_color(Game.core.state.current().id))


## How well fed they are, or how much the building makes: now, and next month when that changes.
static func _outcome(claim: Provision.Claim) -> Label:
	var now: int = 0
	var then: int = 0
	if claim.sites.is_empty():
		now = Provision.fed_of(Game.content, claim.army) if claim.army != null else claim.region.fed
		then = Provision.toward(now, claim.got(), Game.content.regions.food_change)
	else:
		now = 50 + floori(claim.sites[0].kept / 2.0)
		then = 50 + floori(claim.got() / 2.0)
	var told: Label = Parchment.label("%d%%" % now if now == then else "%d%% → %d%%" % [now, then], SHORT if then < 100 else Parchment.INK)
	told.mouse_filter = Control.MOUSE_FILTER_PASS
	if claim.sites.is_empty():
		told.tooltip_text = (RegionInfo.fed_army_text(then) if claim.army != null else RegionInfo.fed_text(then)) + ("\n" + Lang.t("from next month on") if then != now else "")
	return told


## One row: [param key]'s slider, rank and what comes of it ([param outcome]). One with no setting of its own shows
## that for all of them, faded.
func _share_row(key: String, named: String, symbol: Control, need: Dictionary[String, int], outcome: Control) -> HBoxContainer:
	var player: PlayerState = Game.core.state.current()
	var for_all: bool = Provision.all_of(key) == key
	var set_to: Vector2i = Provision.setting(player, key)
	var own: Vector2i = set_to
	if not for_all:
		own = player.shares[key] if player.shares.has(key) else Vector2i(Provision.AS_ALL, Provision.AS_ALL)
	var line: HBoxContainer = _columns()
	var title: HBoxContainer = HBoxContainer.new()
	title.add_theme_constant_override("separation", 6)
	if not for_all:
		var indent: Control = Control.new()
		indent.custom_minimum_size = Vector2(16, 0)
		title.add_child(indent)
	title.add_child(symbol)
	var called: Label = Parchment.label(named)
	called.clip_text = true
	called.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	called.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(called)
	_put(line, title, 0)
	var needs: HBoxContainer = HBoxContainer.new()
	for good: String in need:
		needs.add_child(Parchment.label(String.num(need[good] / 100.0, 1)))
		if page == UPKEEP:
			needs.add_child(ResourceIcon.make(good, 18.0))
	_put(line, needs, 1)
	var percent: Label = Parchment.label("%d%%" % set_to.x, Parchment.INK if own.x != Provision.AS_ALL else Parchment.FADED_INK)
	var slider: HSlider = HSlider.new()
	slider.max_value = Provision.most_of(Game.content, key)
	slider.step = 5.0
	slider.value = set_to.x
	slider.scrollable = false
	slider.focus_mode = Control.FOCUS_NONE
	slider.modulate.a = 1.0 if own.x != Provision.AS_ALL else 0.6
	slider.value_changed.connect(func(value: float) -> void: percent.text = "%d%%" % roundi(value))
	slider.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			_submit(key, roundi(slider.value), own.y))
	_put(line, slider, 2)
	_put(line, percent, 3)
	var ranks: PackedStringArray = [Lang.t("First"), Lang.t("Equal"), Lang.t("Last")]
	var rank: Button = ModalPanel.button(ranks[set_to.y], func() -> void: _submit(key, own.x, _next_rank(own.y, for_all)))
	rank.tooltip_text = Lang.t("Who gets theirs first when the store does not reach. Click to change.")
	rank.modulate.a = 1.0 if own.y != Provision.AS_ALL else 0.6
	_put(line, rank, 4)
	_put(line, outcome, 5)
	var back: Button = ModalPanel.button("×", func() -> void: _submit(key, Provision.AS_ALL, Provision.AS_ALL))
	back.tooltip_text = Lang.t("Back to what is set for all")
	back.visible = not for_all and own != Vector2i(Provision.AS_ALL, Provision.AS_ALL)
	_put(line, back, 6)
	return line


## The rank after [param rank]; those apart go round over "as set for all".
static func _next_rank(rank: int, for_all: bool) -> int:
	if rank == Provision.LAST:
		return Provision.FIRST if for_all else Provision.AS_ALL
	return rank + 1


static func _submit(key: String, percent: int, rank: int) -> void:
	Game.submit(SetShareCommand.create(Game.core.state.current().id, key, percent, rank))


func _show_people() -> void:
	var people: PopulationPage = PopulationPage.make(_class, _place)
	people.judge_requested.connect(func() -> void: judge_requested.emit())
	people.chosen.connect(func(class_id: String, place: Vector2i) -> void:
		_class = class_id
		_place = place
		refresh())
	_add_page(Parchment.box(people), PopulationPage.width())


func _show_regions() -> void:
	var found: Array[Line] = lines()
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	list.add_child(_headings())
	for line: Line in found:
		list.add_child(_row(line))
	if found.is_empty():
		list.add_child(Parchment.label(Lang.t("No region is yours yet: hold a site in one, or control it until its people obey you.")))
	_add_page(Parchment.box(list), NAME_WIDTH + COLUMN * headings().size() + 16.0)


## The headings after the name: a symbol ("resource:" and a resource's id, or one of the interface's) and what it means.
static func headings() -> Array[PackedStringArray]:
	return [PackedStringArray(["castle", Lang.t("Your control of the region, in percent")]),
		PackedStringArray(["people", Lang.t("Free people: they can work or become soldiers")]),
		PackedStringArray(["hammer", Lang.t("People at work")]),
		PackedStringArray(["growth", Lang.t("Growth each month")]),
		PackedStringArray(["ration", Lang.t("How well fed its people are")]),
		PackedStringArray(["house", Lang.t("How full it is: places to live that are taken, in percent")]),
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
			people.born, people.fed, ceili(people.taken * 100.0 / maxi(people.places, 1)), goods.got["food"] if goods.got.has("food") else 0, goods.got["gold"] if goods.got.has("gold") else 0, held])
		for index: int in line.numbers.size():
			line.shown.append("%d" % line.numbers[index])
		line.shown[3] = "%+d" % people.born
		line.shown[4] += "%"
		line.shown[5] += "%"
		line.shown[6] += "/%d" % (goods.made["food"] if goods.made.has("food") else 0)
		line.shown[7] += "/%d" % (goods.made["gold"] if goods.made.has("gold") else 0)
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

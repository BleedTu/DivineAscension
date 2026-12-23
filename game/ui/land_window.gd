class_name LandWindow
extends ModalPanel
## The land and its people, in a window of its own (V, or the Build button), in games with regions ([Population]):
## the regions the player has something in (click one to look at it); how many people live there, free and at work, how
## many are born each month and whom they obey; what the commander standing there can build ([BuildCommand]), each with
## its price, ground and what it makes, greyed out with the reason below it; and the player's sites that need workers,
## to close or open ([WorkCommand]).

const WIDTH: float = 600.0
## Of the columns of what a building makes and costs.
const GOODS_WIDTH: float = 118.0

## The army whose commander builds; -1: none.
var army_id: int = -1
var _world: int = 0
var _region: int = -1


## Opens at the region of [param army], else of site [param site], else at the player's home.
func open(army: int, site: int = -1) -> void:
	army_id = army
	_region = -1
	var state: GameState = Game.core.state
	var places: Array[WorldPos] = []
	var chosen: ArmyState = state.get_army(army)
	if chosen != null:
		places.append(chosen.pos)
	for id: int in [site, state.current().home_site]:
		if state.get_site(id) != null:
			places.append(state.get_site(id).pos)
	for pos: WorldPos in places:
		if _region < 0 and Population.region_at(state, pos) != null:
			_world = pos.world
			_region = state.worlds[pos.world].regions.region_at(pos.cell)
	refresh()
	visible = true


## Whether this game has a world whose people work and build.
static func has_people() -> bool:
	if Game.core == null:
		return false
	for world: int in Game.core.state.worlds.size():
		if Population.on(Game.core.state, world) != null:
			return true
	return false


## The regions (world, region) where the current player holds a site or the people obey them, their home's first.
static func own_regions() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var state: GameState = Game.core.state
	var me: PlayerState = state.current()
	var home: SiteState = state.get_site(me.home_site)
	var sites: Array[SiteState] = state.sites_of(me.id)
	if home != null and home.owner == me.id:
		sites.push_front(home)
	for site: SiteState in sites:
		if Population.region_at(state, site.pos) == null:
			continue
		var place: Vector2i = Vector2i(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell))
		if not found.has(place):
			found.append(place)
	return found


func refresh() -> void:
	clear_body()
	set_title(Lang.t("Land and people"))
	var state: GameState = Game.core.state if Game.core != null else null
	if state == null or _region < 0 or Population.on(state, _world) == null:
		body.add_child(Parchment.label(Lang.t("Nobody lives here who could work for you."), Color(0.9, 0.85, 0.7)))
		_add_exit()
		return
	var inside: VBoxContainer = VBoxContainer.new()
	inside.add_theme_constant_override("separation", 8)
	inside.custom_minimum_size = Vector2(WIDTH, 0)
	inside.add_child(Parchment.box(_region_box()))
	inside.add_child(ModalPanel.header(Lang.t("Build here")))
	inside.add_child(Parchment.box(_buildings(state)))
	inside.add_child(ModalPanel.header(Lang.t("Your sites that need workers")))
	inside.add_child(Parchment.box(_sites(state)))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(inside)
	body.add_child(scroll)
	_add_exit()
	_fit_scroll(scroll, inside)
	# Texts of several lines know their height only once laid out.
	inside.minimum_size_changed.connect(_fit_scroll.bind(scroll, inside))


## The window scrolls when it would not fit the screen (its title and button take about 140 px).
func _fit_scroll(scroll: ScrollContainer, inside: Control) -> void:
	var room: float = maxf(get_viewport_rect().size.y - 140.0, 200.0)
	scroll.custom_minimum_size = Vector2(WIDTH + 14.0, minf(inside.get_combined_minimum_size().y + 4.0, room))


func _add_exit() -> void:
	var exit: Button = ModalPanel.button(Lang.t("Exit (Esc)"), close)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(exit)


## The regions to pick from, and the people of the one chosen.
func _region_box() -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	var places: Array[Vector2i] = own_regions()
	var here: Vector2i = Vector2i(_world, _region)
	if not places.has(here):
		places.append(here)
	if places.size() > 1:
		var names: HFlowContainer = HFlowContainer.new()
		for place: Vector2i in places:
			var pick: Button = ModalPanel.button(RegionInfo.name_of(place.x, place.y), func() -> void:
				_world = place.x
				_region = place.y
				refresh())
			pick.toggle_mode = true
			pick.button_pressed = place == here
			pick.add_theme_font_size_override("font_size", 13)
			names.add_child(pick)
		column.add_child(names)
	column.add_child(Parchment.label(RegionInfo.name_of(_world, _region), Parchment.INK, 18))
	var people: RegionInfo.People = RegionInfo.people(_world, _region)
	var told: Label = Parchment.label(Lang.t("People: %d (%d free, %d working), %+d a month. The region holds %d at most.") % [
		people.free + people.working, people.free, people.working, people.born, people.most])
	told.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(told)
	var obeyed: Label = Parchment.label(_obeyed(people), Parchment.FADED_INK, 14)
	obeyed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(obeyed)
	return column


## Whom the people obey, and what that means.
static func _obeyed(people: RegionInfo.People) -> String:
	var state: GameState = Game.core.state
	if people.commander == state.current().id:
		return Lang.t("They obey you: you can build, open sites and recruit here.")
	if people.commander == GameState.NOBODY:
		return Lang.t("They obey nobody: you need the most control of the region, at least %d. Until then you can build where you control the tile that much.") % Game.content.regions.people_obey
	return Lang.t("They obey %s, who controls the region most.") % state.players[people.commander].name


## Everything that can be built, for the commander standing in the region.
func _buildings(state: GameState) -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.leaderless() or army.owner != state.current().id or army.pos.world != _world \
			or state.worlds[_world].regions.region_at(army.pos.cell) != _region:
		var hint: Label = Parchment.label(Lang.t("Move a commander onto a free tile with the right ground and select them. The map view \"Building ground\" (C) shows where."))
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(WIDTH - 20.0, 0)
		list.add_child(hint)
		return list
	var captions: HBoxContainer = HBoxContainer.new()
	captions.add_theme_constant_override("separation", 10)
	for caption: String in ["", Lang.t("makes a month"), Lang.t("price")]:
		var told: Label = Parchment.label(caption, Parchment.FADED_INK, 13)
		told.custom_minimum_size = Vector2(GOODS_WIDTH, 0)
		if caption.is_empty():
			told.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		captions.add_child(told)
	list.add_child(captions)
	for building: SiteDef in Game.content.sites.values():
		if building.build != null:
			list.add_child(_building_row(state, army, building))
	return list


func _building_row(state: GameState, army: ArmyState, building: SiteDef) -> Button:
	var command: BuildCommand = BuildCommand.create(army.owner, army.id, building.id)
	var check: CommandResult = command.validate(Game.content, state)
	var row: Button = Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.disabled = not check.ok
	row.custom_minimum_size = Vector2(0, 50)
	row.tooltip_text = Lang.t("Stands on: %s. The army spends its whole month here; then the commander can leave.") % ", ".join(BuildCommand.ground_names(Game.content, building))
	var ink: Color = Parchment.INK if check.ok else Parchment.FADED_INK
	var columns: HBoxContainer = HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	columns.add_theme_constant_override("separation", 10)
	columns.add_child(_face(building.id, 40.0, check.ok))
	var words: VBoxContainer = VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(Parchment.label(building.name, ink))
	var line: Label = Parchment.label(Lang.t("%d workers, ready in %d months") % [building.workers, building.build.months] if check.ok else check.reason, Parchment.FADED_INK, 12)
	line.clip_text = true
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(line)
	columns.add_child(words)
	for amounts: Dictionary[String, int] in [building.income, building.build.cost]:
		var goods: HBoxContainer = ResourceIcon.amounts(amounts, ink, 15, 18.0)
		goods.custom_minimum_size = Vector2(GOODS_WIDTH, 0)
		goods.modulate.a = 1.0 if check.ok else 0.55
		goods.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		columns.add_child(goods)
	_ignore_mouse(columns)
	row.add_child(columns)
	row.pressed.connect(func() -> void: Game.submit(command))
	return row


## The player's sites in the region that need workers, each with a button to close or open it.
func _sites(state: GameState) -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	for site: SiteState in RegionControl.sites_in(Game.content, state, _world, _region):
		var def: SiteDef = Game.content.get_site(site.def_id)
		if site.owner != state.current().id or def == null or def.workers <= 0:
			continue
		var closed: bool = Population.is_closed(Game.content, state, site)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(_face(site.def_id, 32.0, not closed))
		var named: Label = Parchment.label("%s (%d, %d)" % [def.name, site.pos.cell.x, site.pos.cell.y])
		named.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(named)
		var status: String = RegionInfo.site_status(site)
		row.add_child(Parchment.label(status if not status.is_empty() else Lang.t("%d working") % site.worker_count(), Parchment.FADED_INK, 14))
		var command: WorkCommand = WorkCommand.create(site.owner, site.id, closed)
		var check: CommandResult = command.validate(Game.content, state)
		var change: Button = ModalPanel.button(Lang.t("Open") if closed else Lang.t("Close"), func() -> void: Game.submit(command))
		change.custom_minimum_size = Vector2(80, 0)
		change.disabled = not check.ok
		change.tooltip_text = check.reason if not check.ok else (Lang.t("Takes %d free people to work here.") % def.workers if closed
			else Lang.t("Its workers are free at once, and it makes nothing."))
		row.add_child(change)
		list.add_child(row)
	if list.get_child_count() == 0:
		list.add_child(Parchment.label(Lang.t("None in this region.")))
	return list


static func _face(def_id: String, side: float, strong: bool) -> RecruitWindow.SiteFace:
	var face: RecruitWindow.SiteFace = RecruitWindow.SiteFace.new()
	face.def_id = def_id
	face.custom_minimum_size = Vector2(side, side)
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	face.modulate.a = 1.0 if strong else 0.55
	return face


static func _ignore_mouse(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in control.get_children():
		if child is Control:
			_ignore_mouse(child as Control)

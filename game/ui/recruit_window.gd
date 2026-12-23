class_name RecruitWindow
extends ModalPanel
## Recruiting, in a window of its own (B, or the Recruit button in the top bar). Recruit Location: an icon for each
## of the player's sites that recruit (click one to recruit there), which one is chosen, and who is there to take
## the recruits (without a commander they stand guard). Treasury: what the player has and gains each month, by resource ([ResourceIcon]). Recruits: each
## unit the faction can recruit there with its picture, how many come, its name and its cost; then this month's
## mercenaries. A row that cannot be bought now is greyed out, the reason in its tooltip; clicking one recruits.

## Width of the window's sections.
const WIDTH: float = 560.0

var site_id: int = -1
## The commander's army selected on the map: it takes the recruits in when it stands at the site ([method Leadership.takes]).
var army_id: int = -1


## Opens at [param site] when it is one of the player's recruiting sites, else at their first one.
func open(site: int, army: int = -1) -> void:
	site_id = site
	army_id = army
	refresh()
	visible = true


## The player's sites that recruit, in id order: their home and, where regions have people, towns.
static func recruit_sites() -> Array[SiteState]:
	var found: Array[SiteState] = []
	if Game.core == null:
		return found
	var state: GameState = Game.core.state
	for id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[id]
		var def: SiteDef = Game.content.get_site(site.def_id)
		if site.owner == state.current().id and def != null and RecruitCommand.slots_at(Game.content, state, site) > 0:
			found.append(site)
	return found


func refresh() -> void:
	clear_body()
	set_title(Lang.t("Recruit"))
	var state: GameState = Game.core.state if Game.core != null else null
	var sites: Array[SiteState] = recruit_sites()
	if state == null or sites.is_empty():
		body.add_child(Parchment.label(Lang.t("You hold no site that recruits."), Color(0.9, 0.85, 0.7)))
		_add_exit()
		return
	var site: SiteState = state.get_site(site_id)
	if not sites.has(site):
		site = sites[0]
		site_id = site.id
	var player: PlayerState = state.current()
	body.add_child(ModalPanel.header(Lang.t("Recruit Location")))
	body.add_child(Parchment.box(_location(state, site, sites)))
	body.add_child(ModalPanel.header(Lang.t("Treasury")))
	body.add_child(Parchment.box(_treasury(state, player)))
	body.add_child(ModalPanel.header(Lang.t("Recruits")))
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	list.custom_minimum_size = Vector2(WIDTH, 0)
	_list_recruits(list, state, player, site)
	if Game.content.get_site(site.def_id).recruit:
		_list_mercenaries(list, state, player, site)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The list scrolls when it would not fit the window (everything else takes about 552 px).
	var room: float = maxf(get_viewport_rect().size.y - 552.0, 140.0)
	scroll.custom_minimum_size = Vector2(WIDTH + 20.0, minf(list.get_combined_minimum_size().y + 6.0, room))
	scroll.add_child(list)
	body.add_child(Parchment.box(scroll))
	_add_exit()


func _add_exit() -> void:
	var exit: Button = ModalPanel.button(Lang.t("Exit (Esc)"), close)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(exit)


## The sites to pick from, the one chosen, its slots this month and the commanders there.
func _location(state: GameState, site: SiteState, sites: Array[SiteState]) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(WIDTH, 0)
	var icons: HFlowContainer = HFlowContainer.new()
	icons.add_theme_constant_override("h_separation", 4)
	for each: SiteState in sites:
		icons.add_child(_site_icon(each, each.id == site.id))
	column.add_child(icons)
	var def: SiteDef = Game.content.get_site(site.def_id)
	var all: int = RecruitCommand.slots_at(Game.content, state, site)
	var slots: int = site.slots_left(all, state.turn)
	var named: String = def.name
	if state.worlds.size() > 1:
		named = Lang.t("%s (%s)") % [def.name, MapView.world_name(site.pos.world)]
	column.add_child(Parchment.label(Lang.t("Recruiting in %s") % named, Parchment.INK, 18))
	column.add_child(Parchment.label(Lang.n("%d recruitment left this month, of %d.", "%d recruitments left this month, of %d.", slots) % [slots, all]))
	var region: RegionMap.Region = Population.region_at(state, site.pos)
	if region != null:
		column.add_child(Parchment.label(Lang.t("Free people here: %d. Soldiers you recruit are taken from them, mercenaries are not.") % region.free_people()))
	var here: PackedStringArray = PackedStringArray()
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner != state.current().id or army.leaderless() or Builders.leads(Game.content, army):
			continue
		var leader: UnitDef = Game.content.get_unit(army.commander().def_id)
		here.append(Lang.t("%s (%d / %d)") % [leader.name if leader != null else "?", Leadership.used(Game.content, army), Leadership.of(Game.content, army)])
	var who: Label = Parchment.label(Lang.t("Here: %s.") % ", ".join(here) if not here.is_empty() \
		else Lang.t("No commander here: troops stand guard until one takes them in."), Parchment.FADED_INK, 14)
	who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(who)
	var chosen: ArmyState = state.get_army(army_id)
	if chosen != null and not chosen.leaderless() and not Builders.leads(Game.content, chosen) and chosen.pos.equals(site.pos) and chosen.owner == state.current().id:
		var leader: UnitDef = Game.content.get_unit(chosen.commander().def_id)
		var free: int = Leadership.room(Game.content, chosen)
		var said: String = Lang.t("Recruits join %s, who has room for %d more.") if free > 0 else Lang.t("%s, whom you selected, has no room left (%d): recruits join another commander here or stand guard.")
		column.add_child(Parchment.label(said % [leader.name if leader != null else "?", free], Parchment.INK, 14))
	return column


## A site's picture, ringed when chosen; clicking it recruits there.
func _site_icon(site: SiteState, chosen: bool) -> Button:
	var def: SiteDef = Game.content.get_site(site.def_id)
	var icon: Button = Button.new()
	icon.focus_mode = Control.FOCUS_NONE
	icon.toggle_mode = true
	icon.button_pressed = chosen
	icon.custom_minimum_size = Vector2(44, 44)
	icon.tooltip_text = "%s, %s (%d, %d)" % [def.name, MapView.world_name(site.pos.world), site.pos.cell.x, site.pos.cell.y]
	var face: SiteFace = SiteFace.new()
	face.def_id = site.def_id
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_left = 4
	face.offset_top = 4
	face.offset_right = -4
	face.offset_bottom = -4
	icon.add_child(face)
	var id: int = site.id
	icon.pressed.connect(func() -> void:
		site_id = id
		refresh())
	return icon


## Each resource: its icon, what the player has and what they gain each month.
func _treasury(state: GameState, player: PlayerState) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 24)
	var income: Dictionary[String, int] = Economy.income_of(Game.content, state, player.id)
	for resource_id: String in Economy.shown_to(Game.content, player):
		var gained: int = income[resource_id] if income.has(resource_id) else 0
		var cell: HBoxContainer = HBoxContainer.new()
		cell.add_child(ResourceIcon.make(resource_id, 24.0))
		cell.add_child(Parchment.label("%d (%+d)" % [player.resources[resource_id] if player.resources.has(resource_id) else 0, gained]))
		grid.add_child(cell)
	return grid


## Whether nobody lives around [param site] who could build.
static func region_less(state: GameState, site: SiteState) -> bool:
	return Population.on(state, site.pos.world) == null


func _list_recruits(list: VBoxContainer, state: GameState, player: PlayerState, site: SiteState) -> void:
	var faction: FactionDef = Game.content.get_faction(player.faction_id)
	var offered: PackedStringArray = faction.recruits.duplicate() if faction != null else PackedStringArray()
	for candidate: UnitDef in Game.content.units.values():
		if RecruitCommand.debug_recruit(Game.content, state, player.id, candidate):
			offered.append(candidate.id)
	for unit_id: String in offered:
		var unit: UnitDef = Game.content.get_unit(unit_id)
		if unit == null or (unit.commander and not Game.content.get_site(site.def_id).recruit) or (unit.builder and region_less(state, site)):
			continue
		var command: RecruitCommand = RecruitCommand.create(player.id, site.id, unit_id, army_id)
		# The command's own check: slots and money.
		var check: CommandResult = command.validate(Game.content, state)
		var count: String = "#%d" % unit.recruit_count if not unit.commander else Lang.t("new army")
		if unit.builder:
			count = Lang.t("%d people") % unit.people
		list.add_child(_row(unit_id, count, unit.name, unit.cost, check, func() -> void: Game.submit(command)))


## This month's mercenary offers: hired at this site, into the army here.
func _list_mercenaries(list: VBoxContainer, state: GameState, player: PlayerState, site: SiteState) -> void:
	list.add_child(Parchment.band(Lang.t("Mercenaries this month") if not player.offers.is_empty() else Lang.t("No mercenaries this month")))
	for offer_id: String in player.offers:
		var offer: MercenaryDef = Game.content.get_mercenary(offer_id)
		if offer == null:
			continue
		var command: HireMercenaryCommand = HireMercenaryCommand.create(player.id, offer_id, site.id, army_id)
		var check: CommandResult = command.validate(Game.content, state)
		var hired: UnitDef = Game.content.get_unit(offer.unit)
		var row: Button = _row(offer.unit, Lang.t("hire"), Mercenaries.describe(Game.content, offer), {}, check,
			func() -> void: Game.submit(command))
		var joins: String = Lang.t("Leads a new army on this site.") if hired != null and hired.commander else Lang.t("Joins a commander here who can lead them, or stands guard.")
		row.tooltip_text = joins + Lang.t(" Gone once hired, or when the month ends.") if check.ok else check.reason
		list.add_child(row)


## One row: the unit's picture, how many come, its name and its cost; greyed out with the reason when
## [param check] fails.
func _row(unit_id: String, count: String, named: String, cost: Dictionary[String, int], check: CommandResult, action: Callable) -> Button:
	var row: Button = Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, 44)
	row.disabled = not check.ok
	row.tooltip_text = "" if check.ok else check.reason
	var ink: Color = Parchment.INK if check.ok else Parchment.FADED_INK
	var columns: HBoxContainer = HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("separation", 10)
	var picture: TextureRect = Parchment.portrait(unit_id, 40.0)
	picture.modulate = Color.WHITE if check.ok else Color(1, 1, 1, 0.5)
	columns.add_child(picture)
	var number: Label = Parchment.label(count, ink)
	number.custom_minimum_size = Vector2(76, 0)
	columns.add_child(number)
	var title: Label = Parchment.label(named, ink)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	columns.add_child(title)
	var price: HBoxContainer = ResourceIcon.amounts(cost, ink)
	price.custom_minimum_size = Vector2(170, 0)
	price.modulate = Color.WHITE if check.ok else Color(1, 1, 1, 0.55)
	columns.add_child(price)
	for child: Node in columns.get_children():
		(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(child as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(columns)
	row.pressed.connect(action)
	return row


## A site's picture: its art, else its coloured plaque with its symbol, as on the map.
class SiteFace:
	extends Control

	var def_id: String = ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		var art: Texture2D = PlaceholderArt.picture("sites", def_id)
		var def: SiteDef = Game.content.get_site(def_id)
		if art == null or PlaceholderArt.is_placeholder("sites", def_id):
			draw_rect(rect, MapView.site_ground(def))
		if art != null:
			draw_texture_rect(art, rect, false)
			return
		draw_string(ThemeDB.fallback_font, Vector2(0, rect.size.y * 0.68), def.symbol if def != null else "?",
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, int(rect.size.y * 0.5), Color(0, 0, 0, 0.55))

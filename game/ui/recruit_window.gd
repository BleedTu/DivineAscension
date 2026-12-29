class_name RecruitWindow
extends ModalPanel
## Recruiting, in a window of its own (B, or the Recruit button in the top bar), in two columns. On the left Recruit Location: an
## icon for each of the player's sites that recruit (click one to recruit there), which one is chosen, how many recruitments are left
## there this month, the free people around it and who is there to take the recruits (without a commander they stand guard);
## Treasury: what the player has and gains each month, by resource ([ResourceIcon]); and below a map of the land discovered, which goes
## to the chosen place ([PlacesMap]). On the right, as high as the screen allows (at
## least ten units), Recruits: each unit the faction can recruit there with its picture, how many come, its name and what it costs,
## people too, under a header naming the columns; then this month's mercenaries. What an icon stands for is in its tooltip. A row that cannot be bought now is greyed
## out, the reason in its tooltip; clicking one recruits.

## Width of the list of recruits, and of the column beside it.
const WIDTH: float = 690.0
const SIDE_WIDTH: float = 340.0
const ROW_HEIGHT: float = 42.0
## Room for the costs on the right of a row.
const COST_WIDTH: float = 240.0
## What the window takes above and below the list.
const AROUND_LIST: float = 230.0
## The list is as high as the screen allows, at most this much.
const LIST_HEIGHT: float = 560.0
## The columns of the list, the same in its header and in every row.
const PICTURE_WIDTH: float = 38.0
const NUMBER_WIDTH: float = 68.0
const COLUMN_GAP: int = 10
## The least the map is high, and the most the sites to pick from are before they scroll.
const HEADER_INK: Color = Color(0.42, 0.27, 0.12)
const MAP_HEIGHT: float = 110.0
const ICONS_HEIGHT: float = 96.0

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
	for site: SiteState in state.sites_of(state.current().id):
		if Game.content.get_site(site.def_id) != null and (RecruitCommand.slots_at(Game.content, state, site) > 0 or BuildShipCommand.builds_at(Game.content, site) \
				or RaiseCaravanCommand.raises_at(Game.content, site)):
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
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	body.add_child(columns)
	var side: VBoxContainer = VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	columns.add_child(side)
	side.add_child(ModalPanel.header(Lang.t("Recruit Location")))
	side.add_child(Parchment.box(_location(state, site, sites)))
	side.add_child(ModalPanel.header(Lang.t("Treasury")))
	side.add_child(Parchment.box(_treasury(state, player)))
	var map: PlacesMap = PlacesMap.new()
	map.custom_minimum_size = Vector2(SIDE_WIDTH, MAP_HEIGHT)
	map.show_places(sites, site)
	map.place_chosen.connect(func(id: int) -> void:
		site_id = id
		refresh())
	var framed: PanelContainer = Parchment.box(map)
	framed.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(framed)
	var main: VBoxContainer = VBoxContainer.new()
	main.add_theme_constant_override("separation", 8)
	columns.add_child(main)
	main.add_child(ModalPanel.header(Lang.t("Recruits")))
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	list.custom_minimum_size = Vector2(WIDTH, 0)
	if RecruitCommand.slots_at(Game.content, state, site) > 0:
		_list_recruits(list, state, player, site)
	if BuildShipCommand.builds_at(Game.content, site):
		_list_ships(list, state, player, site)
	if RaiseCaravanCommand.raises_at(Game.content, site):
		_list_caravans(list, state, player, site)
	if Game.content.get_site(site.def_id).recruit or Array(player.offers).any(func(id: String) -> bool:
			var known: MercenaryDef = Game.content.get_mercenary(id)
			return known != null and Mercenaries.come_to(Game.content, state, known, site)):
		_list_mercenaries(list, state, player, site)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Always as high, however long the list is, so the window keeps its size from place to place; a longer list scrolls.
	scroll.custom_minimum_size = Vector2(WIDTH + 14.0, clampf(get_viewport_rect().size.y - AROUND_LIST, 140.0, LIST_HEIGHT))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var table: VBoxContainer = VBoxContainer.new()
	table.add_theme_constant_override("separation", 3)
	table.add_child(_table_header())
	table.add_child(scroll)
	# Ends level with the map beside it.
	var sheet: PanelContainer = Parchment.box(table)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(sheet)
	_add_exit()


func _add_exit() -> void:
	var exit: Button = ModalPanel.exit_button(close)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(exit)


## The sites to pick from, the one chosen, its slots this month and the commanders there.
func _location(state: GameState, site: SiteState, sites: Array[SiteState]) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(SIDE_WIDTH, 0)
	var icons: HFlowContainer = HFlowContainer.new()
	icons.add_theme_constant_override("h_separation", 4)
	for each: SiteState in sites:
		icons.add_child(_site_icon(each, each.id == site.id))
	if sites.size() > 14:
		var many: ScrollContainer = ScrollContainer.new()
		many.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		many.custom_minimum_size = Vector2(SIDE_WIDTH, ICONS_HEIGHT)
		icons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		many.add_child(icons)
		column.add_child(many)
	else:
		column.add_child(icons)
	var all: int = RecruitCommand.slots_at(Game.content, state, site)
	var slots: int = site.slots_left(all, state.turn)
	column.add_child(Parchment.label(TownNames.with_kind(Game.content, site), Parchment.INK, 18))
	column.add_child(Parchment.label(_whereabouts(state, site), Parchment.FADED_INK, 14))
	var facts: HBoxContainer = HBoxContainer.new()
	facts.add_theme_constant_override("separation", 22)
	column.add_child(facts)
	if all > 0:
		facts.add_child(_fact("recruits", "%d / %d" % [slots, all],
			Lang.n("%d recruitment left this month, of %d.", "%d recruitments left this month, of %d.", slots) % [slots, all]))
	var region: RegionMap.Region = Population.region_at(state, site.pos)
	if region != null:
		facts.add_child(_fact("people", "%d" % region.free_people(),
			Lang.t("Free people here: %d. Soldiers you recruit are taken from them, mercenaries are not.") % region.free_people()))
	var chosen: ArmyState = state.get_army(army_id)
	var anyone: bool = false
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner != state.current().id or army.leaderless() or Builders.leads(Game.content, army):
			continue
		anyone = true
		var leader: UnitDef = Game.content.get_unit(army.commander().def_id)
		var named_leader: String = leader.name if leader != null else "?"
		var free: int = Leadership.room(Game.content, army)
		var tip: String = Lang.t("A commander here: leads %d of %d.") % [Leadership.used(Game.content, army), Leadership.of(Game.content, army)]
		if army == chosen:
			tip = (Lang.t("Recruits join %s, who has room for %d more.") if free > 0
				else Lang.t("%s, whom you selected, has no room left (%d): recruits join another commander here or stand guard.")) % [named_leader, free]
		# The one you selected, who takes the recruits in first, has an arrow before them.
		column.add_child(_fact("order_advance" if army == chosen and free > 0 else "leader", "%s   %d / %d" % [named_leader,
			Leadership.used(Game.content, army), Leadership.of(Game.content, army)], tip))
	if not anyone:
		column.add_child(_fact("strength", Lang.t("They stand guard"), Lang.t("No commander here: troops stand guard until one takes them in.")))
	return column


## The region and world [param site] is in: "Wychford, Mortal Realm".
static func _whereabouts(state: GameState, site: SiteState) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if Population.region_at(state, site.pos) != null:
		parts.append(RegionInfo.name_of(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell)))
	parts.append(MapView.world_name(site.pos.world))
	return ", ".join(parts)


## An icon and a few words or a number, explained when the mouse rests on them.
static func _fact(icon: String, text: String, tip: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.tooltip_text = tip
	var picture: TextureRect = TileBar.icon(icon, 22.0)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picture)
	var said: Label = Parchment.label(text)
	said.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(said)
	return row


## A site's picture, ringed when chosen; clicking it recruits there.
func _site_icon(site: SiteState, chosen: bool) -> Button:
	var icon: Button = Button.new()
	icon.focus_mode = Control.FOCUS_NONE
	icon.toggle_mode = true
	icon.button_pressed = chosen
	icon.custom_minimum_size = Vector2(44, 44)
	if chosen:
		# The same gold frame as on the map.
		var ring: StyleBoxFlat = StyleBoxFlat.new()
		ring.bg_color = Color(0.35, 0.3, 0.2)
		ring.border_color = PlacesMap.GOLD
		ring.set_border_width_all(3)
		ring.set_corner_radius_all(3)
		for look: String in ["pressed", "hover_pressed", "normal", "hover"]:
			icon.add_theme_stylebox_override(look, ring)
	icon.tooltip_text = "%s, %s" % [TownNames.with_kind(Game.content, site), _whereabouts(Game.core.state, site)]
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
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.custom_minimum_size = Vector2(SIDE_WIDTH, 0)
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
	var offered: PackedStringArray = Governance.recruits_at(Game.content, state, player, site)
	if offered.is_empty():
		list.add_child(Parchment.label(Lang.t("As they live now, none of the people here may serve you."), Parchment.FADED_INK, 14))
	for unit_id: String in offered:
		var unit: UnitDef = Game.content.get_unit(unit_id)
		if unit == null or (unit.commander and faction.recruits.has(unit_id) and not Game.content.get_site(site.def_id).recruit) or (unit.builder and region_less(state, site)):
			continue
		var command: RecruitCommand = RecruitCommand.create(player.id, site.id, unit_id, army_id)
		# The command's own check: slots and money.
		var check: CommandResult = command.validate(Game.content, state)
		var people: int = 0
		if Population.region_at(state, site.pos) != null and not Population.race_of(Game.content, unit).is_empty():
			people = unit.recruit_count * unit.people
		var row: Button = _row(unit, unit.recruit_count, unit.name, unit.cost, people, check, func() -> void: Game.submit(command))
		if check.ok and unit.commander:
			row.tooltip_text = Lang.t("Builds, and leads no troops.") if unit.builder else Lang.t("Leads a new army on this site.")
		list.add_child(row)


## The ships built at this dock.
func _list_ships(list: VBoxContainer, state: GameState, player: PlayerState, site: SiteState) -> void:
	var yard: SiteDef.Yard = Game.content.get_site(site.def_id).ships
	var band: PanelContainer = Parchment.band(Lang.t("Ships"))
	band.tooltip_text = Lang.t("One a month. It takes a builder on the spot, for the rest of their month.") if yard.builder else Lang.t("One a month.")
	list.add_child(band)
	for unit_id: String in yard.kinds:
		var ship: UnitDef = Game.content.get_unit(unit_id)
		if not BuildShipCommand.known_to(Game.content, state, player.id, ship):
			continue
		var command: BuildShipCommand = BuildShipCommand.create(player.id, site.id, unit_id)
		var check: CommandResult = command.validate(Game.content, state)
		var row: Button = _row(ship, 1, ship.name, ship.cost, 0, check, func() -> void: Game.submit(command))
		if check.ok:
			row.tooltip_text = Lang.t("Room for %d. It waits on the water beside the dock; go aboard from the coast.") % ship.carries
			if ship.holds > 0:
				row.tooltip_text += "\n" + Lang.t("It holds %d captives besides those the soldiers drag along.") % ship.holds
		list.add_child(row)


## The caravan of this market, and how many it has.
func _list_caravans(list: VBoxContainer, state: GameState, player: PlayerState, site: SiteState) -> void:
	var rules: TradeDef = Game.content.guild.trade
	var band: PanelContainer = Parchment.band(Lang.t("Caravans (%d of %d)") % [Merchants.caravans_of(Game.content, state, site), rules.own.most])
	band.tooltip_text = Lang.t("A caravan travels on its own to towns, villages and other places of trade, sells there and brings the gold home: the farther, the more. Robbers go for it.")
	list.add_child(band)
	var command: RaiseCaravanCommand = RaiseCaravanCommand.create(player.id, site.id)
	var check: CommandResult = command.validate(Game.content, state)
	var many: int = 0
	var face: UnitDef = null
	for unit_id: String in rules.own.units:
		face = Game.content.get_unit(unit_id) if face == null else face
		many += rules.own.units[unit_id]
	var row: Button = _row(face, many, Game.content.bands[rules.own.band].name, rules.cost, 0, check, func() -> void: Game.submit(command))
	if check.ok:
		row.tooltip_text = Lang.t("It sets out next month. You cannot give it orders.")
	list.add_child(row)


## This month's mercenary offers: hired at this site, into the army here.
func _list_mercenaries(list: VBoxContainer, state: GameState, player: PlayerState, site: SiteState) -> void:
	var band: PanelContainer = Parchment.band(Lang.t("Mercenaries this month") if not player.offers.is_empty() else Lang.t("No mercenaries this month"))
	band.tooltip_text = Lang.t("They come for gold, mages for gems too, and are no people of yours. Other bands, sizes and prices each month; veterans cost more.")
	list.add_child(band)
	for offer_id: String in player.offers:
		var offer: MercenaryDef = Game.content.get_mercenary(offer_id)
		if offer == null or not Mercenaries.come_to(Game.content, state, offer, site):
			continue
		var command: HireMercenaryCommand = HireMercenaryCommand.create(player.id, offer_id, site.id, army_id)
		var check: CommandResult = command.validate(Game.content, state)
		var hired: UnitDef = Game.content.get_unit(offer.unit)
		if hired == null:
			continue
		var now: Mercenaries.Terms = Mercenaries.terms(Game.content, state, player.id, offer)
		var row: Button = _row(hired, now.count, Mercenaries.name_of(Game.content, hired, now.level), now.cost(), 0, check,
			func() -> void: Game.submit(command))
		var joins: String = Lang.t("Leads a new army on this site.") if hired.commander else Lang.t("Joins a commander here who can lead them, or stands guard.")
		row.tooltip_text = joins + Lang.t(" Gone once hired, or when the month ends.") if check.ok else check.reason
		list.add_child(row)


## The names of the columns above the list, over a line; they stay when the list scrolls.
static func _table_header() -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.custom_minimum_size = Vector2(WIDTH, 0)
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var names: HBoxContainer = HBoxContainer.new()
	names.add_theme_constant_override("separation", COLUMN_GAP)
	column.add_child(names)
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(PICTURE_WIDTH, 0)
	names.add_child(gap)
	var titles: PackedStringArray = [Lang.t("Quantity"), Lang.t("Name"), Lang.t("Cost")]
	var widths: PackedFloat32Array = [NUMBER_WIDTH, 0.0, COST_WIDTH]
	for index: int in 3:
		var said: Label = Parchment.label(titles[index], HEADER_INK, 15)
		said.custom_minimum_size = Vector2(widths[index], 0)
		if index == 0:
			said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif index == 1:
			said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.add_child(said)
	var line: ColorRect = ColorRect.new()
	line.color = Color(HEADER_INK, 0.55)
	line.custom_minimum_size = Vector2(0, 1.5)
	column.add_child(line)
	return column


## One amount of a price: its icon and the number, and in words what it is and how much of it there is to spend.
static func _cost_cell(icon: Control, amount: int, tip: String, ink: Color) -> HBoxContainer:
	var cell: HBoxContainer = HBoxContainer.new()
	cell.add_theme_constant_override("separation", 4)
	cell.tooltip_text = tip
	# Shows its tooltip, and lets a click through to the row.
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(icon)
	var number: Label = Parchment.label("%d" % amount, ink)
	number.custom_minimum_size = Vector2(30, 0)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(number)
	return cell


## What a row costs: people first, then goods, each with its tooltip; "free" for nothing.
func _price(cost: Dictionary[String, int], people: int, ink: Color) -> HBoxContainer:
	var price: HBoxContainer = HBoxContainer.new()
	price.add_theme_constant_override("separation", 4)
	price.custom_minimum_size = Vector2(COST_WIDTH, 0)
	var state: GameState = Game.core.state
	if people > 0:
		var region: RegionMap.Region = Population.region_at(state, state.get_site(site_id).pos)
		price.add_child(_cost_cell(TileBar.icon("people", 20.0), people, Lang.t("Population: %d") % people + "\n"
			+ Lang.t("They leave the free people of this region: %d now.") % (region.free_people() if region != null else 0), ink))
	for resource_id: String in cost:
		if cost[resource_id] <= 0:
			continue
		var held: int = state.current().resources[resource_id] if state.current().resources.has(resource_id) else 0
		price.add_child(_cost_cell(ResourceIcon.make(resource_id, 20.0), cost[resource_id], "%s: %d" % [Economy.resource_name(resource_id).capitalize(), cost[resource_id]]
			+ "\n" + (Lang.t("You have %d.") % held if held >= cost[resource_id] else Lang.t("You have %d: %d are missing.") % [held, cost[resource_id] - held]), ink))
	if price.get_child_count() == 0:
		price.add_child(Parchment.label(Lang.t("free"), ink))
	return price


## One row: the unit's picture, how many come (a commander's or builder's icon for those who come alone), its name and what it
## costs, with [param people] of the region; greyed out with the reason when [param check] fails.
func _row(unit: UnitDef, count: int, named: String, cost: Dictionary[String, int], people: int, check: CommandResult, action: Callable) -> Button:
	var row: Button = Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.disabled = not check.ok
	row.tooltip_text = "" if check.ok else check.reason
	var ink: Color = Parchment.INK if check.ok else Parchment.FADED_INK
	var columns: HBoxContainer = HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("separation", COLUMN_GAP)
	var picture: TextureRect = Parchment.portrait(unit.id, PICTURE_WIDTH)
	picture.modulate = Color.WHITE if check.ok else Color(1, 1, 1, 0.5)
	columns.add_child(picture)
	var number: HBoxContainer = HBoxContainer.new()
	number.custom_minimum_size = Vector2(NUMBER_WIDTH, 0)
	number.alignment = BoxContainer.ALIGNMENT_CENTER
	if unit.commander and count == 1:
		number.add_child(TileBar.icon("hammer" if unit.builder else "leader", 20.0))
	else:
		number.add_child(Parchment.label("%d ×" % count, ink))
	number.modulate = Color.WHITE if check.ok else Color(1, 1, 1, 0.55)
	columns.add_child(number)
	var title: Label = Parchment.label(named, ink)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	columns.add_child(title)
	var price: HBoxContainer = _price(cost, people, ink)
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

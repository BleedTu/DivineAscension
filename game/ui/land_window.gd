class_name LandWindow
extends ModalPanel
## The land and its people, in a window of its own (V, or Build in the commander's panel), in games with regions ([Population]):
## the regions the player has something in (click one to look at it); how many people live there, free and at work, how
## many are born each month and whom they obey; what the selected builder can put up, each with
## its price, ground and what it makes, greyed out with the reason below it: a click goes to the map to choose the tile
## ([method MapView.start_placing]); the settlements that can grow ([GrowCommand]); and the player's sites that need workers,
## to close or open ([WorkCommand]) or enlarge.

## The builder (army id) is to put up this building (site id): choose where.
signal place_requested(army: int, building: String)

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


func refresh() -> void:
	clear_body()
	set_title(Lang.t("Land and people"))
	var state: GameState = Game.core.state if Game.core != null else null
	if state == null or _region < 0 or Population.on(state, _world) == null:
		body.add_child(Parchment.label(Lang.t("Nobody lives here who could work for you."), Color(0.9, 0.85, 0.7)))
		if state != null and (Cult.of(Game.content, state.current()) != null or _in_leviathan(state)):
			# Their captives do, and in the Leviathan nobody is needed.
			var alone: VBoxContainer = VBoxContainer.new()
			alone.add_child(Parchment.box(_buildings(state)))
			add_scrolled(alone, WIDTH)
		_add_exit()
		return
	var inside: VBoxContainer = VBoxContainer.new()
	inside.add_theme_constant_override("separation", 8)
	inside.add_child(Parchment.box(_region_box()))
	inside.add_child(ModalPanel.header(Lang.t("Build here")))
	inside.add_child(Parchment.box(_buildings(state)))
	inside.add_child(ModalPanel.header(Lang.t("Your settlements")))
	inside.add_child(Parchment.box(_settlements(state)))
	inside.add_child(ModalPanel.header(Lang.t("Your sites that need workers")))
	inside.add_child(Parchment.box(_sites(state)))
	add_scrolled(inside, WIDTH)
	_add_exit()


func _add_exit() -> void:
	var exit: Button = ModalPanel.exit_button(close)
	exit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(exit)


## The regions to pick from, and the people of the one chosen.
func _region_box() -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	var places: Array[Vector2i] = RegionInfo.own_regions()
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
	var told: Label = Parchment.label(Lang.t("People: %d (%d free, %d working, %d Elites), %+d a month.") % [
		people.free + people.working + people.elites, people.free, people.working, people.elites, people.born] + "\n" + RegionInfo.room_text(people.places, people.taken))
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


## Everything that can be built, for the builder standing in the region.
func _buildings(state: GameState) -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	var army: ArmyState = state.get_army(army_id)
	if army == null or not Builders.leads(Game.content, army) or army.owner != state.current().id:
		var hint: Label = Parchment.label(Lang.t("Select a builder on the map first. Then choose a building here and a tile on the map: the builder goes there and builds it."))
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
		if BuildCommand.known_to(Game.content, state, army.owner, building) and stands_on(building, state.worlds[army.pos.world]):
			list.add_child(_building_row(state, army, building))
	return list


func _building_row(state: GameState, army: ArmyState, building: SiteDef) -> Button:
	var why: String = _why_not(state, army, building)
	var check: CommandResult = CommandResult.accepted() if why.is_empty() else CommandResult.refused(why)
	var row: Button = Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.disabled = not check.ok
	row.custom_minimum_size = Vector2(0, 50)
	row.tooltip_text = Lang.t("Stands on: %s. Choose the tile on the map; hold Shift there to plan several. It is paid for when the work begins, and the builder stays until it is finished.") % ", ".join(BuildCommand.ground_names(Game.content, building))
	if building.thralls != null:
		row.tooltip_text = thrall_text(building.thralls) + "\n" + (Lang.t("It stands in regions of others too.") if building.secret else Lang.t("On land the people there must obey you. Beneath the sea it stands anywhere.")) + "\n" + row.tooltip_text
	var ink: Color = Parchment.INK if check.ok else Parchment.FADED_INK
	var columns: HBoxContainer = HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	columns.add_theme_constant_override("separation", 10)
	columns.add_child(face(building.id, 40.0, check.ok))
	var words: VBoxContainer = VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(Parchment.label(building.name, ink))
	var line: Label = Parchment.label(_told_of(building) if check.ok else check.reason, Parchment.FADED_INK, 12)
	line.clip_text = true
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(line)
	columns.add_child(words)
	var makes: Dictionary[String, int] = building.thralls.gain if building.thralls != null and building.thralls.offers > 0 else building.income
	for amounts: Dictionary[String, int] in [makes, building.build.cost]:
		var goods: HBoxContainer = ResourceIcon.amounts(amounts, ink, 15, 18.0)
		if amounts.is_empty() and building.thralls != null:
			goods.free()
			goods = HBoxContainer.new()
			goods.add_child(Parchment.label(makes_text(building.thralls) if building.ships == null else Lang.t("ships"), ink, 14))
		elif amounts == building.build.cost and building.thralls != null:
			goods.add_child(TileBar.icon("slave", 18.0))
			goods.add_child(Parchment.label("%d" % building.thralls.build, ink, 15))
		if building.thralls == null and amounts.is_empty() and (building.crew > 0 or building.ships != null):
			# A tower makes no goods, but control; a dock ships.
			goods.free()
			goods = HBoxContainer.new()
			goods.add_child(Parchment.label(Lang.t("control, sight") if building.ships == null else Lang.t("ships, fish"), ink, 14))
		goods.custom_minimum_size = Vector2(GOODS_WIDTH, 0)
		goods.modulate.a = 1.0 if check.ok else 0.55
		goods.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		columns.add_child(goods)
	ignore_mouse(columns)
	row.add_child(columns)
	row.pressed.connect(func() -> void: place_requested.emit(army.id, building.id))
	return row


## Why the player cannot plan [param building] now; "" when they can.
static func _why_not(state: GameState, army: ArmyState, building: SiteDef) -> String:
	if not Economy.can_afford(state.players[army.owner], building.build.cost):
		return Lang.t("Not enough resources (%s).") % Economy.describe(building.build.cost)
	var world: int = army.pos.world
	if not BuildCommand.places(Game.content, state, army.owner, world, building).is_empty():
		return ""
	# The reason at home says most: too few people, or too much room.
	var home: SiteState = state.get_site(state.players[army.owner].home_site)
	var map: RegionMap = Population.on(state, world)
	if home != null and map != null and home.pos.world == world:
		for tile: int in map.tiles_of(map.region_at(home.pos.cell)):
			var pos: WorldPos = WorldPos.at(world, Vector2i(tile % map.width, floori(float(tile) / map.width)))
			if state.site_at(pos) == null and building.build.terrain.has(state.worlds[world].terrain_at(pos.cell)):
				return BuildCommand.refusal_at(Game.content, state, army.owner, pos, building)
	return Lang.t("No free ground for it in your regions: %s.") % ", ".join(BuildCommand.ground_names(Game.content, building))


## Whether there is any ground for [param building] on world [param map].
static func stands_on(building: SiteDef, map: WorldMap) -> bool:
	return Array(building.build.terrain).any(func(terrain_id: String) -> bool: return map.palette.has(terrain_id))


## Whether the builder is in the Leviathan.
func _in_leviathan(state: GameState) -> bool:
	var army: ArmyState = state.get_army(army_id)
	return army != null and state.leviathan != null and army.pos.world == state.leviathan.world


static func _told_of(building: SiteDef) -> String:
	if building.thralls != null and building.income.is_empty() and building.thralls.offers == 0 and not building.thralls.is_pool():
		return Lang.t("ready in %d months") % building.build.months
	if building.thralls != null:
		if building.thralls.each > 0:
			return Lang.t("per %d captives, %d months") % [building.thralls.each, building.build.months]
		return (Lang.t("offers captives, %d months") if building.thralls.offers > 0 else Lang.t("turns captives, %d months")) % building.build.months
	if building.housing > 0:
		return Lang.t("houses %d people, ready in %d months") % [building.housing, building.build.months]
	if building.crew > 0:
		return Lang.t("%d soldiers must stay there, ready in %d months") % [building.crew, building.build.months]
	return Lang.t("%d workers, ready in %d months") % [building.workers, building.build.months]


## What it makes, in a word or two, where that is no goods.
static func makes_text(thralls: SiteDef.Thralls) -> String:
	if not thralls.weaves.is_empty():
		return Lang.t("large Deep Ones")
	if not thralls.layout.is_empty():
		return Lang.t("defence")
	if thralls.corrupts > 0:
		return Lang.t("corruption")
	if thralls.gate:
		return Lang.t("no pressure")
	if thralls.lures > 0:
		return Lang.t("wrecks ships")
	return Lang.t("far sight") if thralls.dreams else Lang.t("random units")


## What a building of a cult does with its captives.
static func thrall_text(thralls: SiteDef.Thralls) -> String:
	var reach: int = Cult.of(Game.content, Game.core.state.current()).reach
	if not thralls.weaves.is_empty():
		var parts: PackedStringArray = PackedStringArray()
		for weave: SiteDef.Weave in thralls.weaves:
			parts.append(Lang.t("%s: %d and %s") % [Game.content.get_unit(weave.unit).name, weave.takes, Economy.describe(weave.cost)])
		return Lang.t("Once a month small Deep Ones who stand here become a large one, the weakest go first. %s.") % "; ".join(parts)
	if not thralls.layout.is_empty():
		return Lang.t("Whoever attacks your armies or sites up to %d tiles away beneath the sea has to come through stinging bones. Deep Ones and cultists do not mind them. The captives become the reef.") % thralls.guards
	if thralls.corrupts > 0:
		return Lang.t("Hidden: nobody but you sees it, until it is discovered. Every month it wins %d%% of its region for the cult, in secret.") % floori(thralls.corrupts / 10.0)
	if thralls.each == 0 and thralls.offers == 0 and not thralls.is_pool() and not thralls.gate and not thralls.dreams and thralls.lures == 0:
		return Lang.t("A dock nobody but you sees, until it is discovered. Ships are built here, and captives held.")
	if thralls.gate:
		return Lang.t("The weight of the deep sea does not harm your armies up to %d tiles away. The captives become the gate.") % thralls.guards
	if thralls.lures > 0:
		return Lang.t("Enemy ships up to %d tiles away follow this light and cannot sail on. Each month they wake with %d%%. After %d months they are wrecked, and their crews are your captives.") % [thralls.lures, thralls.wakes, thralls.months]
	if thralls.dreams:
		return Lang.t("Captives sleep here, at most %d. Every %d of them dream of a far place each month and show it to you. You also know what the stars will ask for next month.") % [thralls.most, thralls.each]
	if thralls.each > 0:
		return Lang.t("Every %d captives make its goods once a month, at most %d find work. All of it is yours.") % [thralls.each, thralls.most]
	if thralls.offers > 0:
		return Lang.t("Each month up to %d captives die here for the Cube, wherever it is. They come from here and from docks and pens within %d tiles.") % [thralls.offers, reach]
	return Lang.t("Once a month you can offer it captives, as many as the stars ask for (%d to %d), and %s. Nobody knows what comes out: great Deep Ones, many small ones, or hardly anything. The captives come from here and from docks and pens within %d tiles.") % [
		thralls.asks.x, thralls.asks.y, Economy.describe(thralls.fee), reach]


## The player's settlements in the region that can grow.
func _settlements(state: GameState) -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	for site: SiteState in RegionControl.sites_in(Game.content, state, _world, _region):
		var def: SiteDef = Game.content.get_site(site.def_id)
		if site.owner != state.current().id or def == null or def.grows == null or def.housing <= 0:
			continue
		list.add_child(Parchment.label("%s (%d, %d)" % [def.name, site.pos.cell.x, site.pos.cell.y], Parchment.FADED_INK, 14))
		list.add_child(TileWindow.grow_row(site, def))
	if list.get_child_count() == 0:
		list.add_child(Parchment.label(Lang.t("None here that can grow.")))
	return list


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
		row.add_child(face(site.def_id, 32.0, not closed))
		var named: Label = Parchment.label("%s (%d, %d)" % [def.name, site.pos.cell.x, site.pos.cell.y])
		named.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(named)
		var status: String = RegionInfo.site_status(site)
		row.add_child(Parchment.label(status if not status.is_empty() else Lang.t("%d working") % site.worker_count(), Parchment.FADED_INK, 14))
		row.add_child(TileWindow.work_button(site, def))
		list.add_child(row)
		if Population.works(Game.content, state, site):
			list.add_child(TileWindow.told("elite", RegionInfo.supervised_text(site)))
		if def.grows != null:
			list.add_child(TileWindow.grow_row(site, def))
		list.add_child(HSeparator.new())
	if list.get_child_count() == 0:
		list.add_child(Parchment.label(Lang.t("None in this region.")))
	return list


## The picture of site [param def_id], faint unless [param strong].
static func face(def_id: String, side: float, strong: bool) -> RecruitWindow.SiteFace:
	var picture: RecruitWindow.SiteFace = RecruitWindow.SiteFace.new()
	picture.def_id = def_id
	picture.custom_minimum_size = Vector2(side, side)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.modulate.a = 1.0 if strong else 0.55
	return picture


## The mouse passes through [param control] and all in it.
static func ignore_mouse(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in control.get_children():
		if child is Control:
			ignore_mouse(child as Control)

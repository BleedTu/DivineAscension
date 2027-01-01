class_name TileWindow
extends ModalPanel
## Everything about one tile and the site on it, as far as the current player knows: a click on the location in the
## status bar ([TileBar]), a right click on a site, or I on the focused tile. What to look out for; the goods made there
## and who gets them; the workers, to send home or call back ([WorkCommand]); who controls the tile and what your
## strength is made of; the troops; the recruits left; and what can be built on free ground.

## The player asked for the region's window ([RegionWindow]).
signal region_requested(world: int, region: int)
## The player wants to recruit at a site.
signal recruit_requested(site_id: int)
## The player wants to see the tile on the map.
signal goto_requested(pos: WorldPos)
## The player wants to look at the troops there that are not theirs ([Onlook]).
signal onlook_requested(pos: WorldPos)
## The player wants to choose on the map where the Leviathan swims ([Leviathan]).
signal swim_requested

const WIDTH: float = 560.0
const COLUMN: float = 90.0

var pos: WorldPos


func open(at: WorldPos) -> void:
	if Game.core == null or at == null or not Game.core.state.worlds[at.world].in_bounds(at.cell):
		return
	pos = at.duplicate_pos()
	refresh()
	visible = true
	move_to_front()


func refresh() -> void:
	clear_body()
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var explored: bool = Sight.explored(state, me, pos)
	var site: SiteState = state.site_at(pos) if explored else null
	if site != null and Sight.known_owner(Game.content, state, me, site) == Sight.UNKNOWN:
		site = null
	var terrain: TerrainDef = Game.content.get_terrain(state.worlds[pos.world].terrain_at(pos.cell)) if explored else null
	var def: SiteDef = Game.content.get_site(site.def_id) if site != null else null
	var veiled: bool = Leviathan.veiled(state, me, site)
	set_title((TownNames.with_kind(Game.content, site) if not veiled else Game.content.get_site(Leviathan.seen_as(Game.content, state, me, site)).name) if site != null else (terrain.name if terrain != null else Lang.t("Unexplored")))
	var inside: VBoxContainer = VBoxContainer.new()
	inside.add_theme_constant_override("separation", 8)
	inside.add_child(Parchment.box(_place(terrain, site)))
	if def != null:
		if state.leviathan != null and [state.leviathan.site, state.leviathan.throat].has(site.id) and not veiled:
			_add(inside, Lang.t("The Leviathan"), _leviathan(state, me))
		elif def.thralls == null or not def.income.is_empty():
			_add(inside, Lang.t("Goods each month"), _goods(site, def))
		if def.housing > 0 and Population.region_at(state, pos) != null:
			_add(inside, Lang.t("Housing"), _housing(site, def))
		if def.workers > 0 and Population.region_at(state, pos) != null:
			_add(inside, Lang.t("Workers and upkeep"), _workers(site, def))
		if def.thralls != null and site.owner == me and site.building == 0 and Cult.of(Game.content, state.current()) != null:
			_add(inside, Lang.t("What it does") if def.thralls.spent or def.thralls.lures > 0 or not def.thralls.weaves.is_empty() else Lang.t("Captives"), _thralls(site, def.thralls))
	if site != null and Infiltration.agent_in(site, me) != null:
		_add(inside, Lang.t("Your cultist in there"), _agent(state, site, Infiltration.agent_in(site, me)))
	var map: RegionMap = RegionControl.on(state, pos.world) if explored else null
	if map != null and (map.region_at(pos.cell) != map.rock and not map.is_open_ocean(map.region_at(pos.cell))):
		_add(inside, Lang.t("Control of this tile"), _control())
	if explored:
		_add(inside, Lang.t("Troops"), _troops(state, me))
		var ground: Array[SiteDef] = RegionInfo.building_ground(pos.world, pos.cell)
		if not ground.is_empty():
			_add(inside, Lang.t("Can be built here"), _ground(ground))
	add_scrolled(inside, WIDTH)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	if site != null and RegionInfo.recruits_left(site).y > 0:
		buttons.add_child(ModalPanel.button(Lang.t("Recruit"), func() -> void: recruit_requested.emit(site.id)))
	if map != null:
		buttons.add_child(ModalPanel.button(Lang.t("Region"), func() -> void: region_requested.emit(pos.world, map.region_at(pos.cell))))
	if explored and not Onlook.at(Game.content, state, me, pos).is_empty():
		buttons.add_child(ModalPanel.button(Lang.t("Look at the troops"), func() -> void: onlook_requested.emit(pos)))
	buttons.add_child(ModalPanel.button(Lang.t("Show on the map"), func() -> void: goto_requested.emit(pos)))
	buttons.add_child(ModalPanel.exit_button(close))
	body.add_child(buttons)


static func _add(into: VBoxContainer, heading: String, content: Control) -> void:
	into.add_child(ModalPanel.header(heading))
	into.add_child(Parchment.box(content))


## The picture of the tile, where it is and what to look out for.
func _place(terrain: TerrainDef, site: SiteState) -> HBoxContainer:
	var state: GameState = Game.core.state
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	var face: TileBar.Face = TileBar.Face.new()
	face.site_id = Leviathan.seen_as(Game.content, state, state.current().id, site) if site != null else ""
	face.terrain_id = terrain.id if terrain != null else ""
	face.cell = pos.cell
	var holder: int = Sight.known_owner(Game.content, state, state.current().id, site) if site != null else -1
	face.frame = MapView.owner_color(holder) if holder >= 0 else Color(0.42, 0.4, 0.36)
	face.custom_minimum_size = Vector2(72, 72)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(face)
	var words: VBoxContainer = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	words.add_child(Parchment.label("%s (%d, %d)" % [MapView.world_name(pos.world), pos.cell.x, pos.cell.y], Parchment.FADED_INK, 14))
	if terrain == null:
		return line
	if site != null:
		words.add_child(Parchment.label(Lang.t("Held by you") if holder == state.current().id else (Lang.t("Held by %s") % RegionInfo.owner_name(holder)
			if holder >= 0 else Lang.t("Nobody holds it"))))
	words.add_child(told("boot", Lang.t("%s, %d movement to enter") % [terrain.name, terrain.move_cost] if terrain.passable
		else Lang.t("%s, nobody can enter") % terrain.name))
	for note: RegionInfo.Note in RegionInfo.notes(pos, terrain, site):
		words.add_child(told(note.symbol, note.text))
	var level: CultDef.Level = Cult.sought(Game.content, state, state.current()) if site != null else null
	if level != null and level.seek.has(Leviathan.seen_as(Game.content, state, state.current().id, site)):
		var hunt: HBoxContainer = told("chest", Lang.t("The Herald can search inside: %d%% a month") % level.chance)
		hunt.tooltip_text = search_text(level)
		hunt.mouse_filter = Control.MOUSE_FILTER_STOP
		words.add_child(hunt)
	var recruits: Vector2i = RegionInfo.recruits_left(site) if site != null else Vector2i.ZERO
	if recruits.y > 0:
		words.add_child(told("recruits", Lang.t("%d of %d recruitments left this month") % [recruits.x, recruits.y]))
	return line


## What the Herald looks for to reach [param level], and how he finds it.
static func search_text(level: CultDef.Level) -> String:
	return Lang.t("The Cube lacks something. The Herald may find it in the ruins of a %s: each whole month he spends inside, with %d%%.") % [
		Game.content.get_site(level.seek[0]).name, level.chance]


## A symbol and what it means, in ink.
static func told(symbol: String, text: String) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	line.add_child(TileBar.icon(symbol, 18.0))
	var said: Label = Parchment.label(text, Parchment.INK, 15)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(said)
	return line


## What the site makes, what of it reaches you and what others get.
func _goods(site: SiteState, def: SiteDef) -> Control:
	var state: GameState = Game.core.state
	var goods: RegionInfo.Goods = RegionInfo.tile_goods(pos.world, pos.cell)
	if goods.made.is_empty():
		var column: VBoxContainer = VBoxContainer.new()
		var idle: bool = not def.income.is_empty() or (def.fishing > 0 and not WorldRules.full_income(Game.content, state, site).is_empty())
		column.add_child(Parchment.label(Lang.t("Nothing now. With its workers and finished it makes:") if idle else Lang.t("It makes nothing.")))
		if idle:
			column.add_child(ResourceIcon.amounts(WorldRules.full_income(Game.content, state, site), Parchment.INK))
		return column
	var map: RegionMap = RegionControl.on(state, pos.world)
	var known: bool = map != null and RegionControl.known_to(Game.content, state, state.current().id, pos.world, map.region_at(pos.cell))
	var others: int = 0
	for player: PlayerState in state.players if known else []:
		if player.id != state.current().id:
			others += map.share_at(player.id, map.tile_of(pos.cell)) if def.thralls == null else 0
	var captions: PackedStringArray = PackedStringArray([Lang.t("made"), Lang.t("you get")])
	if known:
		captions.append(Lang.t("others get"))
	var table: GridContainer = _table(captions)
	for resource_id: String in goods.made:
		var made: int = goods.made[resource_id]
		var got: int = goods.got[resource_id] if goods.got.has(resource_id) else 0
		var numbers: PackedStringArray = PackedStringArray(["%d" % made, "%d" % got])
		if known:
			numbers.append("%d" % (floori(made * others / 100.0) if site.owner >= 0 else 0))
		_line(table, ResourceIcon.make(resource_id, 20.0), Economy.resource_name(resource_id).capitalize(), numbers)
	return table


## A table of a name and [param captions], one column each.
static func _table(captions: PackedStringArray) -> GridContainer:
	var table: GridContainer = GridContainer.new()
	table.columns = captions.size() + 1
	table.add_theme_constant_override("v_separation", 3)
	var corner: Control = Control.new()
	corner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_child(corner)
	for caption: String in captions:
		table.add_child(_number(caption, Parchment.FADED_INK, 13))
	return table


static func _line(table: GridContainer, symbol: Control, named: String, numbers: PackedStringArray) -> void:
	var title: HBoxContainer = HBoxContainer.new()
	title.add_theme_constant_override("separation", 6)
	title.add_child(symbol)
	title.add_child(Parchment.label(named))
	table.add_child(title)
	for number: String in numbers:
		table.add_child(_number(number, Parchment.INK, 16))


static func _number(text: String, ink: Color, font_size: int) -> Label:
	var label: Label = Parchment.label(text, ink, font_size)
	label.custom_minimum_size = Vector2(COLUMN, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return label


func _workers(site: SiteState, def: SiteDef) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	var line: HBoxContainer = told("hammer", Lang.t("%d of %d work here") % [site.worker_count(), def.workers])
	if site.owner == Game.core.state.current().id:
		line.add_child(work_button(site, def))
	column.add_child(line)
	if Yields.matters(def):
		column.add_child(told("ground", RegionInfo.ground_text(def, pos) + " (%s)" % RegionInfo.ground_names(def)))
	if def.supervisors > 0:
		column.add_child(told("elite", RegionInfo.supervised_text(site)))
	if not def.upkeep.is_empty():
		column.add_child(told("upkeep", Lang.t("Upkeep each month: %s") % Economy.describe(def.upkeep)))
	if def.grows != null and site.owner == Game.core.state.current().id:
		column.add_child(HSeparator.new())
		column.add_child(grow_row(site, def))
	return column


## The cultist who hides in this town, how much of it is his, the risk, and what he can do ([Infiltration]).
func _agent(state: GameState, site: SiteState, agent: AgentState) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.add_child(told("unseen", Lang.t("%d%% of the town is his. From %d%% on it can be called to arms.") % [
		floori(agent.hold / 10.0), Infiltration.rules_of(Game.content, state, agent.player).rises_from]))
	column.add_child(told("hidden", Lang.t("Each month he is discovered with %d%%, more with more soldiers here. Then he flees with %d%%, and is hunted, or he dies.") % [
		Infiltration.agent_risk(Game.content, state, site, agent.player), floori(agent.hold / 10.0)]))
	if agent.rises:
		column.add_child(told("swords", Lang.t("When this month ends, the town rises.")))
		return column
	column.add_child(told("people", Lang.t("%d people would take up arms now") % Infiltration.fighters(Game.content, state, site, agent)))
	var orders: HBoxContainer = HBoxContainer.new()
	orders.add_theme_constant_override("separation", 8)
	for order: Array in [[InfiltrateCommand.CALL, Lang.t("Call the town to arms"), Lang.t("They attack from within when the month ends. Until then nobody notices.")],
			[InfiltrateCommand.LEAVE, Lang.t("Leave the town"), Lang.t("He comes out beside it. What he has won there is lost.")]]:
		var what: String = order[0]
		var named: String = order[1]
		var hint: String = order[2]
		var command: InfiltrateCommand = InfiltrateCommand.create(agent.player, what, site.id)
		var check: CommandResult = command.validate(Game.content, state)
		var choice: Button = ModalPanel.button(named, func() -> void: Game.submit(command))
		choice.disabled = not check.ok
		choice.tooltip_text = hint if check.ok else check.reason
		orders.add_child(choice)
	column.add_child(orders)
	return column


## What one knows of the Leviathan, and what its owner can let it do.
func _leviathan(state: GameState, me: int) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	var beast: LeviathanState = state.leviathan
	var rules: LeviathanDef = Game.content.abyss.leviathan
	if beast.owner != me:
		var given: int = beast.given[me] if beast.given.has(me) else 0
		if beast.owner >= 0:
			column.add_child(told("angler_light", Lang.t("It obeys %s. Whoever is alone inside with an army when a month ends, has it.") % state.players[beast.owner].name))
			return column
		column.add_child(told("angler_light", Lang.t("It sleeps, and obeys nobody. Whoever is here without captives may be eaten.")))
		column.add_child(told("slave", Lang.t("You gave it %d captives. From %d on it may be tamed, with %d it is certain.") % [given, rules.steps[0].x, rules.steps[-1].x]
			+ (" " + Lang.t("Now each month with %d%%.") % rules.chance(given) if rules.chance(given) > 0 else "")))
		return column
	column.add_child(told("food" if beast.hunger == 0 else "hunger", Lang.t("In its belly: %d captives. Each month it eats %d of them, or %d food from your stock.") % [beast.belly, rules.eats_captives, rules.eats_food]
		+ (" " + Lang.t("It starves, and breaks free in %d months!") % (rules.patience - beast.hunger) if beast.hunger > 0 else "")))
	column.add_child(told("boot", Lang.t("It can swim %d more tiles this month") % Leviathan.steps_left(Game.content, state)))
	var orders: HFlowContainer = HFlowContainer.new()
	orders.add_theme_constant_override("h_separation", 8)
	var swim: Button = ModalPanel.button(Lang.t("Swim..."), func() -> void:
		close()
		swim_requested.emit())
	swim.disabled = Leviathan.steps_left(Game.content, state) <= 0
	swim.tooltip_text = Lang.t("Choose a lit tile on the map. On the surface it swallows one enemy fleet beside it a month.")
	orders.add_child(swim)
	var turn: LeviathanCommand = LeviathanCommand.create(me, LeviathanCommand.TURN)
	var check: CommandResult = turn.validate(Game.content, state)
	var flip: Button = ModalPanel.button(Lang.t("Dive") if Leviathan.is_up(state) else Lang.t("Come up"), func() -> void:
		if Game.submit(turn):
			var outer: WorldPos = Leviathan.place(Game.core.state)
			goto_requested.emit(outer)
			open(outer))
	flip.disabled = not check.ok
	flip.tooltip_text = check.reason
	orders.add_child(flip)
	var other: WorldPos = Leviathan.place(state) if pos.world == beast.world else state.get_site(beast.throat).pos
	orders.add_child(ModalPanel.button(Lang.t("Look outside") if pos.world == beast.world else Lang.t("Look inside"), func() -> void:
		goto_requested.emit(other)))
	column.add_child(orders)
	return column


## The captives of a cult's building, and what it is told to do with them ([CultOrderCommand]).
func _thralls(site: SiteState, thralls: SiteDef.Thralls) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	if thralls.lures > 0:
		column.add_child(told("lantern", LandWindow.thrall_text(thralls)))
		for fleet: int in site.lured:
			var army: ArmyState = Game.core.state.get_army(fleet)
			if army != null and site.lured[fleet] > 0:
				column.add_child(told("ocean", Lang.n("A fleet of %s follows it, for %d month now", "A fleet of %s follows it, for %d months now", site.lured[fleet]) % [
					RegionInfo.owner_name(army.owner), site.lured[fleet]]))
		return column
	if thralls.spent or not thralls.weaves.is_empty() or thralls.dreams:
		column.add_child(told("stars" if thralls.dreams else ("unseen" if site.hidden else ("swords" if thralls.gate == false else "pressure")), LandWindow.thrall_text(thralls)))
	if thralls.dreams and Cult.reads_stars(Game.content, Game.core.state, site.owner):
		column.add_child(told("stars", RitualMenu.stars_text(Game.core.state, site.owner)))
	if thralls.spent:
		return column
	if not thralls.weaves.is_empty():
		column.add_child(told("soldier", Lang.t("%d small Deep Ones stand here") % Cult.strands(Game.content, Game.core.state, site).size()))
		for weave: SiteDef.Weave in thralls.weaves:
			var made: HBoxContainer = HBoxContainer.new()
			made.add_theme_constant_override("separation", 10)
			made.add_child(Parchment.portrait(weave.unit, 40.0))
			made.add_child(_order(site, CultOrderCommand.WEAVE + weave.unit, Lang.t("%s, of %d") % [Game.content.get_unit(weave.unit).name, weave.takes], false))
			made.add_child(ResourceIcon.amounts(weave.cost, Parchment.INK))
			column.add_child(made)
		return column
	var here: int = Horde.count(site.captives)
	var near: int = Cult.held_near(Game.content, Game.core.state, site)
	var line: HBoxContainer = told("slave", Lang.t("%d of %d work here, %d more are held near") % [mini(here, thralls.most), thralls.most, near] if thralls.each > 0
		else Lang.t("%d here, %d more are held near") % [here, near])
	line.tooltip_text = LandWindow.thrall_text(thralls)
	line.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(line)
	var orders: HFlowContainer = HFlowContainer.new()
	orders.add_theme_constant_override("h_separation", 8)
	orders.add_theme_constant_override("v_separation", 6)
	if thralls.each > 0:
		orders.add_child(_order(site, CultOrderCommand.BRING, Lang.t("Bring %d") % thralls.each, false))
	if thralls.offers > 0:
		orders.add_child(_order(site, CultOrderCommand.WORK, Lang.t("Offer %d a month") % thralls.offers, site.order != CultOrderCommand.REST))
	if thralls.is_pool() and Cult.reads_stars(Game.content, Game.core.state, site.owner):
		column.add_child(told("stars", Lang.t("Next month they will ask for %d") % Cult.asked(Game.core.state, thralls, 1)))
	if thralls.is_pool():
		column.add_child(told("stars", Lang.t("The stars ask for %d captives this month") % Cult.asked(Game.core.state, thralls)))
		orders.add_child(_order(site, CultOrderCommand.OFFER, Lang.t("Offer %d captives") % Cult.asked(Game.core.state, thralls), false, LandWindow.thrall_text(thralls)))
		orders.add_child(ResourceIcon.amounts(thralls.fee, Parchment.INK))
	if thralls.offers > 0:
		orders.add_child(_order(site, CultOrderCommand.REST, Lang.t("Rest"), site.order == CultOrderCommand.REST))
	column.add_child(orders)
	return column


static func _order(site: SiteState, what: String, text: String, chosen: bool, hint: String = "") -> Button:
	var command: CultOrderCommand = CultOrderCommand.create(site.owner, site.id, what)
	var check: CommandResult = command.validate(Game.content, Game.core.state)
	var choice: Button = ModalPanel.button(text, func() -> void: Game.submit(command))
	choice.toggle_mode = [CultOrderCommand.WORK, CultOrderCommand.REST].has(what)
	choice.set_pressed_no_signal(chosen)
	choice.disabled = not check.ok
	choice.tooltip_text = check.reason if not check.ok else hint
	return choice


## How many it houses, how full the region is, and what it can grow into.
func _housing(site: SiteState, def: SiteDef) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	var state: GameState = Game.core.state
	column.add_child(told("house", Lang.t("%d people can live here") % def.housing))
	var region: int = state.worlds[pos.world].regions.region_at(pos.cell)
	if RegionInfo.knows_people(pos.world, region):
		var people: RegionInfo.People = RegionInfo.people(pos.world, region)
		column.add_child(told("people", Lang.t("In the whole region: %s") % RegionInfo.room_text(people.places, people.taken).replace("\n", ". ")))
	if def.grows != null and site.owner == state.current().id:
		column.add_child(HSeparator.new())
		column.add_child(grow_row(site, def))
	return column


## What settlement or building [param site] can grow into: its picture, what changes, the price, and the button ([GrowCommand]).
static func grow_row(site: SiteState, def: SiteDef) -> HBoxContainer:
	var larger: SiteDef = Game.content.get_site(def.grows.into)
	var command: GrowCommand = GrowCommand.create(site.owner, site.id)
	var check: CommandResult = command.validate(Game.content, Game.core.state)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.add_child(LandWindow.face(larger.id, 40.0, check.ok))
	var words: VBoxContainer = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", -2)
	var at_work: bool = larger.workers > 0
	words.add_child(Parchment.label(larger.name if at_work else Lang.t("%s: houses %d") % [larger.name, larger.housing]))
	if at_work:
		words.add_child(ResourceIcon.amounts(WorldRules.income_on(Game.content, Game.core.state, larger, site.pos), Parchment.INK if check.ok else Parchment.FADED_INK, 14, 16.0))
	var says: String = check.reason
	if check.ok and at_work:
		says = Lang.t("%d workers and %d supervisors, ready in %d months") % [larger.workers, larger.supervisors, def.grows.months] if larger.supervisors != 1 \
			else Lang.t("%d workers and a supervisor, ready in %d months") % [larger.workers, def.grows.months]
	elif check.ok:
		says = Lang.t("ready in %d months, needs %d people in the region") % [def.grows.months, def.grows.people]
	elif site.growing > 0:
		says = RegionInfo.site_status(site)
	var small: Label = Parchment.label(says, Parchment.FADED_INK, 12)
	small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(small)
	line.add_child(words)
	line.add_child(ResourceIcon.amounts(def.grows.cost, Parchment.INK if check.ok else Parchment.FADED_INK, 15, 18.0))
	var grow: Button = ModalPanel.button(Lang.t("Enlarge") if at_work else Lang.t("Grow"), func() -> void: Game.submit(command))
	grow.disabled = not check.ok
	grow.custom_minimum_size = Vector2(80, 0)
	grow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grow.tooltip_text = check.reason
	line.add_child(grow)
	return line


## Closes [param site], or opens it when it is closed.
static func work_button(site: SiteState, def: SiteDef) -> Button:
	var closed: bool = Population.is_closed(Game.content, Game.core.state, site)
	var command: WorkCommand = WorkCommand.create(site.owner, site.id, closed)
	var check: CommandResult = command.validate(Game.content, Game.core.state)
	var change: Button = ModalPanel.button(Lang.t("Open") if closed else Lang.t("Close"), func() -> void: Game.submit(command))
	change.custom_minimum_size = Vector2(80, 0)
	change.disabled = not check.ok
	change.tooltip_text = check.reason if not check.ok else (Lang.t("Takes %d free people to work here.") % def.workers if closed
		else Lang.t("Its workers are free at once, and it makes nothing."))
	return change


## Who controls the tile, and what your strength on it is made of.
func _control() -> VBoxContainer:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.add_child(owners(TileBar.tile_slices(pos.world, pos.cell)))
	var map: RegionMap = RegionControl.on(state, pos.world)
	var parts: RegionControl.Parts = RegionControl.parts_at(Game.content, state, me, pos.world, pos.cell)
	var now: int = map.strength_at(me, map.tile_of(pos.cell))
	if now == 0 and parts.total() == 0:
		return column
	column.add_child(HSeparator.new())
	column.add_child(Parchment.label(Lang.t("Your strength: %d") % now if now == parts.total() else Lang.t("Your strength: %d, moving toward %d") % [now, parts.total()]))
	for part: Array in RegionInfo.reasons(parts):
		var amount: int = part[1]
		if amount > 0:
			var symbol: String = part[0]
			var reason: String = part[2]
			column.add_child(told(symbol, "%+d  %s" % [amount, reason]))
	return column


## Everyone in [param slices], each a square of their colour, their name and control.
static func owners(slices: Array[TileBar.Slice]) -> HFlowContainer:
	var line: HFlowContainer = HFlowContainer.new()
	line.add_theme_constant_override("h_separation", 18)
	for slice: TileBar.Slice in slices:
		var entry: HBoxContainer = HBoxContainer.new()
		var square: ColorRect = ColorRect.new()
		square.color = slice.color
		square.custom_minimum_size = Vector2(14, 14)
		square.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entry.add_child(square)
		entry.add_child(Parchment.label(Lang.t("Unknown: out of your sight") if slice.control < 0
			else "%s %d%%" % [slice.named if not slice.named.is_empty() else Lang.t("Nobody"), slice.control]))
		line.add_child(entry)
	return line


func _troops(state: GameState, me: int) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	for army: ArmyState in state.armies_at(pos):
		if Stealth.hidden_from(Game.content, state, me, army):
			continue
		var line: HBoxContainer = told("soldier", Lang.t("%s: %s, strength %d") % [
			RegionInfo.army_name(army),
			Lang.n("%d soldier", "%d soldiers", army.size()) % army.size(), roundi(ConquestBot.army_power(Game.content, army))])
		(line.get_child(0) as CanvasItem).modulate = MapView.owner_color(army.owner)
		column.add_child(line)
		var fed: int = Provision.fed_of(Game.content, army)
		if army.owner == me and fed != 100:
			column.add_child(told("ration" if fed > 100 else "hunger", RegionInfo.fed_army_text(fed).replace("\n", ". ")))
	if column.get_child_count() == 0:
		column.add_child(Parchment.label(Lang.t("None in sight."), Parchment.FADED_INK))
	return column


func _ground(buildings: Array[SiteDef]) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	for building: SiteDef in buildings:
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		line.add_child(LandWindow.face(building.id, 32.0, true))
		var named: Label = Parchment.label(building.name)
		named.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(named)
		if Yields.matters(building):
			line.add_child(Parchment.label("%d%%" % Yields.percent(Game.content, Game.core.state, pos, building, Game.core.state.current().id), Parchment.FADED_INK, 14))
		line.add_child(ResourceIcon.amounts(WorldRules.income_on(Game.content, Game.core.state, building, pos, 0, null, Game.core.state.current().id), Parchment.INK))
		column.add_child(line)
	return column

class_name RegionWindow
extends ModalPanel
## Everything about one region ([RegionMap.Region]), as far as the current player knows: a click on the region in the
## status bar ([TileBar]) or in the economy window ([EconomyWindow]). A small map of it ([RegionPicture], a click on a
## tile opens its [TileWindow]), its people over the last months ([PopulationGraph]) and by race, its goods, who controls
## it, and its sites.

## The player asked for the window of a tile ([TileWindow]).
signal tile_requested(pos: WorldPos)
signal goto_requested(pos: WorldPos)
## The player wants to set how much its people eat ([EconomyWindow]).
signal food_requested

const LEFT: float = 420.0
const RIGHT: float = 440.0

var world: int = 0
var region: int = -1


func open(of_world: int, of_region: int) -> void:
	if Game.core == null or RegionControl.on(Game.core.state, of_world) == null:
		return
	world = of_world
	region = of_region
	refresh()
	visible = true
	move_to_front()


func refresh() -> void:
	clear_body()
	var state: GameState = Game.core.state
	var lives: RegionMap.Region = state.worlds[world].regions.list[region]
	set_title(RegionInfo.name_of(world, region))
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	var left: VBoxContainer = _column(columns, LEFT)
	var picture: RegionPicture = RegionPicture.new()
	picture.custom_minimum_size = Vector2(LEFT, 330)
	picture.show_region(world, region)
	picture.tile_pressed.connect(func(cell: Vector2i) -> void: tile_requested.emit(WorldPos.at(world, cell)))
	left.add_child(picture)
	var right: VBoxContainer = _column(columns, RIGHT)
	var me: int = state.current().id
	if Infiltration.rules_of(Game.content, state, me) != null and lives.corruption.has(me):
		_add(right, Lang.t("Those who are changing"), _changing(state, me))
	if Population.commander_of(Game.content, state, world, region) == me:
		for cult: int in lives.known:
			if Changing.known_count(state, cult, Vector2i(world, region)) > 0:
				_add(right, Lang.t("Discovered"), _discovered(state, me, cult))
	var peopled: bool = RegionInfo.knows_people(world, region)
	if peopled:
		var graph: PopulationGraph = PopulationGraph.new()
		graph.custom_minimum_size = Vector2(0, 150)
		graph.numbers = lives.history
		_add(left, Lang.t("People over the last months"), graph)
		_add(right, Lang.t("People"), _people())
	elif not lives.ocean:
		right.add_child(Parchment.box(Parchment.label(Lang.t("Out of your sight: you do not know how its people live."), Parchment.FADED_INK)))
	if not state.worlds[world].regions.is_open_ocean(region):
		_add(right, Lang.t("Control of the region"), _control())
	var goods: RegionInfo.Goods = RegionInfo.goods(world, region)
	if not goods.made.is_empty():
		_add(right, Lang.t("Goods each month"), _goods(goods))
	_add(right, Lang.t("Sites"), _sites(state))
	add_scrolled(columns, LEFT + RIGHT + 12.0)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	if peopled and RegionInfo.people(world, region).commander == state.current().id:
		buttons.add_child(ModalPanel.button(Lang.t("Set their food"), func() -> void: food_requested.emit()))
	buttons.add_child(ModalPanel.button(Lang.t("Show on the map"), func() -> void: goto_requested.emit(WorldPos.at(world, lives.centre))))
	buttons.add_child(ModalPanel.exit_button(close))
	body.add_child(buttons)


static func _column(into: HBoxContainer, wide: float) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(wide, 0)
	into.add_child(column)
	return column


static func _add(into: VBoxContainer, heading: String, content: Control) -> void:
	into.add_child(ModalPanel.header(heading))
	into.add_child(Parchment.box(content))


## The people by race, free and at work; then how many there are, how they grow and whom they obey.
func _people() -> VBoxContainer:
	var state: GameState = Game.core.state
	var lives: RegionMap.Region = state.worlds[world].regions.list[region]
	var people: RegionInfo.People = RegionInfo.people(world, region)
	var working: Dictionary[String, int] = {}
	for site: SiteState in RegionControl.sites_in(Game.content, state, world, region):
		for race: String in site.workers:
			working[race] = (working[race] if working.has(race) else 0) + site.workers[race]
	var born: Dictionary[String, int] = Population.births(Game.content, lives, Housing.births_percent(Game.content, Housing.of(Game.content, state, Vector2i(world, region))))
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	var table: GridContainer = TileWindow._table(PackedStringArray([Lang.t("free"), Lang.t("at work"), Lang.t("born a month")]))
	var races: PackedStringArray = PackedStringArray(lives.free.keys())
	for race: String in working:
		if not races.has(race):
			races.append(race)
	for race: String in races:
		var called: String = RegionInfo.class_name_of(race, ClassesDef.COMMONERS)
		TileWindow._line(table, TileBar.icon("people", 18.0), RegionInfo.race_name(race) if called.is_empty() else "%s: %s" % [RegionInfo.race_name(race), called], PackedStringArray(["%d" % (lives.free[race] if lives.free.has(race) else 0),
			"%d" % (working[race] if working.has(race) else 0), "%+d" % (born[race] if born.has(race) else 0)]))
	column.add_child(table)
	column.add_child(TileWindow.told("ration", Lang.t("%d people live here, the land feeds %d of them") % [people.free + people.working + people.elites, mini(floori(Provision.from_land(Game.content, state, lives) * 100.0 / Provision.appetite(Game.content, state, lives)), people.free + people.working + people.elites)]))
	column.add_child(TileWindow.told("ration" if people.fed >= 100 else "hunger", RegionInfo.fed_text(people.fed).replace("\n", ". ")))
	if people.commander == state.current().id:
		var need: int = Provision.governed_need(Game.content, state, Vector2i(world, region), people.free + people.working + people.elites)
		column.add_child(TileWindow.told("growth", Lang.t("The others need %s food a month from your store") % String.num(need / 100.0, 1)))
	column.add_child(TileWindow.told("house", RegionInfo.room_text(people.places, people.taken).replace("\n", ". ")))
	column.add_child(TileWindow.told("happy" if people.happiness >= Game.content.classes.calm else "unhappy", RegionInfo.happy_text(people.happiness).replace("\n", ". ")))
	if people.commander >= 0:
		column.add_child(TileWindow.told("loyal", Lang.t("Loyalty of the commoners: %d%%") % people.loyalty))
	var mood: ClassMood = lives.moods[ClassesDef.COMMONERS] if lives.moods.has(ClassesDef.COMMONERS) and people.commander == state.current().id else null
	if mood != null and mood.promised > 0:
		column.add_child(TileWindow.told("hammer", PopulationPage.promise_text(mood)))
	if people.moved != 0:
		column.add_child(TileWindow.told("moving", RegionInfo.moved_text(people.moved)))
	if people.elites > 0:
		var own_name: String = RegionInfo.class_name_of(Population.main_race(lives), ClassesDef.ELITES)
		column.add_child(TileWindow.told("elite", Lang.n("%d of them is an Elite", "%d of them are Elites", people.elites) % people.elites if own_name.is_empty()
			else "%s: %d" % [own_name, people.elites]))
	if Supervisors.wanted(Game.content, state, Vector2i(world, region)) > 0 or people.elites > 0 and not state.worlds[world].regions.seabed:
		column.add_child(TileWindow.told("elite", Lang.t("Supervisors at work: %d of the %d its buildings need") % [people.elites - Supervisors.idle(Game.content, state, Vector2i(world, region)),
			Supervisors.wanted(Game.content, state, Vector2i(world, region))]))
	column.add_child(TileWindow.told("flag", RegionInfo.obeyed(people.commander)))
	return column


## The people whom the player's cult changes here in secret, and what they can be told ([Changing]).
func _changing(state: GameState, me: int) -> VBoxContainer:
	var place: Vector2i = Vector2i(world, region)
	var lives: RegionMap.Region = state.worlds[world].regions.list[region]
	var rules: CultDef.Secrets = Infiltration.rules_of(Game.content, state, me)
	var some: int = Changing.count(lives, me)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.add_child(TileWindow.told("people", Lang.t("%d%% corrupted: %d people are changing") % [floori(lives.corruption[me] / 10.0), some]))
	var risk: int = Changing.risk(Game.content, state, me, place)
	column.add_child(TileWindow.told("lantern", Lang.t("Its ruler discovers them with %d%% this month") % risk if Changing.lord_of(Game.content, state, me, place) >= 0 else Lang.t("Nobody rules here who could discover them")))
	if lives.known.has(me):
		column.add_child(TileWindow.told("unknown", Lang.t("%d of them are known to its ruler") % Changing.known_count(state, me, place)))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var coming: bool = lives.comes.has(me)
	_order(row, "unseen", ChangingCommand.create(me, ChangingCommand.HIDE, place), Lang.t("Hide"), Lang.t("They live as before, and nobody notices.")).lit = not coming
	_order(row, "boot", ChangingCommand.create(me, ChangingCommand.COME, place), Lang.t("Come"),
		Lang.t("Each month %d%% of them slip away to your nearest dock or pens, and are Deep Ones when they arrive. Their ruler notices sooner.") % rules.comes).lit = coming
	_order(row, "swords", ChangingCommand.create(me, ChangingCommand.RISE, place), Lang.t("Rise"),
		Lang.t("%d of them become Deep Ones at once and stand beside your commander in this region. The others go back to their lives, and all corruption here is gone.") % Changing.risers(Game.content, state, me, place))
	for site: SiteState in Changing.targets(Game.content, state, me, place):
		_order(row, "torch", ChangingCommand.create(me, ChangingCommand.SABOTAGE, place, site.id), Lang.t("Wreck: %s") % TownNames.with_kind(Game.content, site),
			Lang.t("In the night %d of them die for it, and it cannot be used until a builder has repaired it for %d months. Their ruler will look for them.") % [rules.wreck_costs, rules.wreck_months])
	return column


## A button for [param command], which says why when it is not possible.
static func _order(row: HBoxContainer, symbol: String, command: ChangingCommand, named: String, about: String) -> IconButton:
	var check: CommandResult = command.validate(Game.content, Game.core.state)
	var made: IconButton = IconButton.make(symbol, 44.0, func() -> void: Game.submit(command))
	made.disabled = not check.ok
	row.add_child(made.explain(named, about if check.ok else about + "\n" + check.reason))
	return made


## Those whom the player discovered among their own people, and what can be done with them.
func _discovered(state: GameState, me: int, cult: int) -> VBoxContainer:
	var place: Vector2i = Vector2i(world, region)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.add_child(TileWindow.told("lantern", Lang.t("%d people here are turning into something else, for %s") % [Changing.known_count(state, cult, place), state.players[cult].name]))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_order(row, "boot", ChangingCommand.create(me, ChangingCommand.DRIVE_OUT, place, -1, cult), Lang.t("Drive them out"), Lang.t("They leave your land, and go to their cult."))
	_order(row, "swords", ChangingCommand.create(me, ChangingCommand.KILL, place, -1, cult), Lang.t("Kill them"), Lang.t("They die. The others will not forgive you soon."))
	column.add_child(row)
	return column


func _control() -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_child(TileWindow.owners(TileBar.slices_of(world, region)))
	column.add_child(TileWindow.told("crown", RegionInfo.crown_text(RegionInfo.main_holder(world, region))))
	return column


static func _goods(goods: RegionInfo.Goods) -> GridContainer:
	var table: GridContainer = TileWindow._table(PackedStringArray([Lang.t("made"), Lang.t("you get")]))
	for resource_id: String in goods.made:
		TileWindow._line(table, ResourceIcon.make(resource_id, 20.0), Economy.resource_name(resource_id).capitalize(),
			PackedStringArray(["%d" % goods.made[resource_id], "%d" % (goods.got[resource_id] if goods.got.has(resource_id) else 0)]))
	return table


## The sites the player knows of in the region; a click opens the window about one.
func _sites(state: GameState) -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	for site: SiteState in RegionControl.sites_in(Game.content, state, world, region):
		var holder: int = Sight.known_owner(Game.content, state, state.current().id, site)
		if holder == Sight.UNKNOWN:
			continue
		var row: Button = Button.new()
		row.flat = true
		row.focus_mode = Control.FOCUS_NONE
		row.custom_minimum_size = Vector2(0, 34)
		row.pressed.connect(func() -> void: tile_requested.emit(site.pos))
		var line: HBoxContainer = HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.add_theme_constant_override("separation", 10)
		line.add_child(LandWindow.face(site.def_id, 30.0, true))
		var named: Label = Parchment.label(TownNames.with_kind(Game.content, site))
		named.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(named)
		var status: String = RegionInfo.site_status(site)
		line.add_child(Parchment.label(status if not status.is_empty() else (RegionInfo.owner_name(holder) if holder >= 0 else Lang.t("nobody's")),
			Parchment.FADED_INK, 14))
		LandWindow.ignore_mouse(line)
		row.add_child(line)
		list.add_child(row)
	if list.get_child_count() == 0:
		list.add_child(Parchment.label(Lang.t("None that you know of."), Parchment.FADED_INK))
	return list

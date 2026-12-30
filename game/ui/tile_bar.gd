class_name TileBar
extends PanelContainer
## The status bar at the bottom of the map, about the focused tile ([member MapView.focused]) or else the one under the
## mouse, in symbols rather than sentences; each says what it means when the mouse rests on it. Two halves in the same
## columns, so everything stands in line:
##
## - the location: a picture of its site (or land) framed in its holder's colour, its name, the way cost and what to look
##   out for ([method RegionInfo.notes]); the armies on it, the recruits left, the workers, the people it brought; the
##   goods made there as "you get/made"; what can be built there; and a ring split between everyone who controls it with
##   your part as number. A click opens the [TileWindow];
## - its region ([RegionControl]), where the land is divided: a crown in the colour of whoever holds the main tile, the
##   name, a bar split between everyone who controls it with their faction's symbol, its people ([Population]) and its
##   goods. A click opens the [RegionWindow];
## - in a map view: what your strength on the tile is made of (main tile, home or fort, troops, your site) and where
##   it is going.

## The location half was clicked.
signal tile_pressed(pos: WorldPos)
## The region half was clicked.
signal region_pressed(world: int, region: int)
## A symbol of food or upkeep was clicked: the page of the [EconomyWindow] about it.
signal economy_pressed(page: String)

const WIDTH: float = 520.0
const FACE: Vector2 = Vector2(46, 46)
const RING: Vector2 = Vector2(50, 50)
## Between the picture, the columns and the ring.
const GAP: int = 10
const COLUMNS: int = 5
const BAR_HEIGHT: float = 22.0
const SYMBOL: float = 15.0
const CELL_ICON: float = 17.0
const NOBODY_COLOR: Color = Color(0.29, 0.29, 0.32)
const INK: Color = Color(0.95, 0.92, 0.85)
const DIM: Color = Color(0.66, 0.63, 0.56)
const WARNING: Color = Color(0.95, 0.72, 0.42)

## The colour of somebody nobody knows.
const STRANGER_COLOR: Color = Color(0.45, 0.32, 0.52)

## One part of the bar or ring: whose, its colour and control.
class Slice:
	## The faction whose symbol it shows; "" for nobody.
	var faction: String = ""
	var named: String = ""
	var color: Color = NOBODY_COLOR
	## -1: unknown.
	var control: int = 0
	var mine: bool = false

## The tile it tells about.
var _pos: WorldPos
var _face: Face
var _name: Label
var _land: Label
## What the ground gives a building placed there, or how far it reaches; only while one is chosen.
var _planned: Label
var _move: HBoxContainer
var _notes: HBoxContainer
## The armies, recruits, workers and people of the tile.
var _facts: GridContainer
var _goods: GridContainer
## What could be built on a free tile.
var _ground: GridContainer
var _ring: Control
var _region: PanelContainer
var _crown: TextureRect
var _region_name: Label
var _bar: Control
var _people: GridContainer
var _region_goods: GridContainer
var _why: VBoxContainer
var _reasons: GridContainer
var _ring_slices: Array[Slice] = []
var _bar_slices: Array[Slice] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.085, 0.88)
	style.border_color = Color(0.42, 0.35, 0.22)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(3)
	add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = _column(self, 2)
	column.custom_minimum_size = Vector2(WIDTH, 0)
	_build_tile(_half(column, func() -> void: tile_pressed.emit(_pos)))
	_region = _half(column, func() -> void:
		region_pressed.emit(_pos.world, Game.core.state.worlds[_pos.world].regions.region_at(_pos.cell)))
	_build_region(_region)
	_why = _column(column, 5)
	_why.add_child(_rule())
	_reasons = _grid(_beside(_why))


## One half of the bar, lighter under the mouse; [param action] when clicked.
static func _half(into: Container, action: Callable) -> PanelContainer:
	var half: PanelContainer = PanelContainer.new()
	var calm: StyleBoxFlat = StyleBoxFlat.new()
	calm.bg_color = Color(1, 1, 1, 0.0)
	calm.set_corner_radius_all(4)
	calm.content_margin_left = 8
	calm.content_margin_right = 8
	calm.content_margin_top = 5
	calm.content_margin_bottom = 5
	var lit: StyleBoxFlat = calm.duplicate()
	lit.bg_color = Color(1, 1, 1, 0.06)
	half.add_theme_stylebox_override("panel", calm)
	half.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	half.mouse_entered.connect(func() -> void: half.add_theme_stylebox_override("panel", lit))
	half.mouse_exited.connect(func() -> void: half.add_theme_stylebox_override("panel", calm))
	half.gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			half.accept_event()
			action.call())
	into.add_child(half)
	return half


func _build_tile(half: PanelContainer) -> void:
	var tile: HBoxContainer = _row(half, GAP)
	_face = Face.new()
	_face.custom_minimum_size = FACE
	_face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(_face)
	var middle: VBoxContainer = _column(tile, 2)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	var title: HBoxContainer = _row(middle, 8)
	_name = _label(title, 16, INK)
	_land = _label(title, 13, DIM)
	_move = _row(title, 2)
	_notes = _row(title, 8)
	_planned = _label(middle, 14, INK)
	_planned.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts = _grid(middle)
	_goods = _grid(middle)
	_ground = _grid(middle)
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_PASS
	_ring.custom_minimum_size = RING
	_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ring.draw.connect(_draw_ring)
	tile.add_child(_ring)


func _build_region(half: PanelContainer) -> void:
	var line: HBoxContainer = _row(half, GAP)
	_crown = icon("crown", 30.0)
	_crown.custom_minimum_size.x = FACE.x
	_crown.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_child(_crown)
	var middle: VBoxContainer = _column(line, 4)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head: HBoxContainer = _row(middle, 8)
	_region_name = _label(head, 16, INK)
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_bar.custom_minimum_size = Vector2(160, BAR_HEIGHT)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.draw.connect(_draw_bar)
	head.add_child(_bar)
	# As wide as the columns of the location, which has its ring beside them.
	var columns: MarginContainer = MarginContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("margin_right", int(RING.x) + GAP)
	middle.add_child(columns)
	var rows: VBoxContainer = _column(columns, 2)
	_people = _grid(rows)
	_region_goods = _grid(rows)


## A place in [param into] as wide as the columns of the halves.
static func _beside(into: Container) -> MarginContainer:
	var room: MarginContainer = MarginContainer.new()
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.add_theme_constant_override("margin_left", 8 + int(FACE.x) + GAP)
	room.add_theme_constant_override("margin_right", 8 + int(RING.x) + GAP)
	room.add_theme_constant_override("margin_bottom", 4)
	into.add_child(room)
	return room


## One of the interface's symbols (assets/ui/<name>.png, or its placeholder), [param side] pixels wide.
static func icon(symbol: String, side: float, tint: Color = Color.WHITE) -> TextureRect:
	var made: TextureRect = TextureRect.new()
	made.texture = PlaceholderArt.smooth_texture("ui", symbol)
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	made.custom_minimum_size = Vector2(side, side)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.modulate = tint
	return made


## Shows the tile [param pos], as far as the current player knows it; [param why]: also what their strength there is
## made of. [param planned]: a building they may put there: what it would bring.
func show_tile(pos: WorldPos, why: bool, planned: SiteDef = null) -> void:
	visible = true
	_pos = pos.duplicate_pos()
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var explored: bool = Sight.explored(state, me, pos)
	var map: RegionMap = RegionControl.on(state, pos.world) if explored else null
	var region: int = map.region_at(pos.cell) if map != null else -1
	if map != null and region == map.rock:
		# Solid rock: nobody has anything there.
		map = null
	var ocean: bool = map != null and map.is_open_ocean(region)
	var site: SiteState = state.site_at(pos) if explored else null
	var known: int = Sight.known_owner(Game.content, state, me, site) if site != null else Sight.UNKNOWN
	if known == Sight.UNKNOWN:
		site = null
	_show_place(pos, site, known, explored, RegionInfo.name_of(pos.world, region) if ocean else "")
	var goods: RegionInfo.Goods = RegionInfo.tile_goods(pos.world, pos.cell) if site != null else RegionInfo.Goods.new()
	_fill_goods(_goods, RegionInfo.planned_goods(pos, planned) if planned != null else goods, map != null)
	_show_planned(pos, planned)
	_show_facts(pos, explored, site)
	_show_ground(pos, explored and planned == null)
	_ring.visible = map != null and not ocean
	_region.visible = map != null and (not ocean or site != null)
	_why.visible = false
	if map == null:
		return
	_ring_slices = tile_slices(pos.world, pos.cell)
	_ring.tooltip_text = told(Lang.t("Control of this tile"), _ring_slices)
	_ring.queue_redraw()
	var holder: int = RegionInfo.main_holder(pos.world, region)
	_crown.visible = not ocean
	_crown.modulate = MapView.owner_color(holder) if holder >= 0 else DIM
	_crown.tooltip_text = RegionInfo.crown_text(holder)
	_region_name.text = RegionInfo.name_of(pos.world, region)
	_bar.visible = not ocean
	_bar_slices = slices_of(pos.world, region)
	_bar.tooltip_text = told(Lang.t("Control of the region"), _bar_slices)
	_bar.queue_redraw()
	_fill_goods(_region_goods, RegionInfo.goods(pos.world, region), true)
	_show_people(pos.world, region)
	if why and not ocean:
		_show_reasons(pos)


## The picture, name, way cost and warnings of a tile. [param ocean]: the name of the open ocean it lies in.
func _show_place(pos: WorldPos, site: SiteState, known: int, explored: bool, ocean: String) -> void:
	var terrain: TerrainDef = Game.content.get_terrain(Game.core.state.worlds[pos.world].terrain_at(pos.cell)) if explored else null
	_face.site_id = Leviathan.seen_as(Game.content, Game.core.state, Game.core.state.current().id, site) if site != null else ""
	_face.terrain_id = terrain.id if terrain != null else ""
	_face.cell = pos.cell
	_face.ocean = not ocean.is_empty()
	_face.frame = MapView.owner_color(known) if known >= 0 else Color(0.42, 0.4, 0.36)
	_face.queue_redraw()
	_land.visible = terrain != null and (site != null or not ocean.is_empty())
	_move.visible = terrain != null
	_notes.visible = false
	if terrain == null:
		_name.text = Lang.t("Unexplored")
		return
	_name.text = terrain.name
	_land.text = terrain.name
	if site != null:
		_name.text = TownNames.of(Game.content, site) if not Leviathan.veiled(Game.core.state, Game.core.state.current().id, site) \
			else Game.content.get_site(_face.site_id).name
		if not site.name.is_empty():
			_land.text = "%s, %s" % [Game.content.get_site(site.def_id).name, terrain.name]
	elif not ocean.is_empty():
		_name.text = ocean
		_land.text = Lang.t("Open ocean")
	_clear(_move)
	_cell(_move, icon("boot", 15.0, DIM), "%d" % terrain.move_cost if terrain.passable else "-",
		Lang.t("Movement it takes to enter") if terrain.passable else Lang.t("Nobody can enter"), DIM)
	_clear(_notes)
	for note: RegionInfo.Note in RegionInfo.notes(pos, terrain, site):
		_cell(_notes, icon(note.symbol, CELL_ICON), "%d" % note.number if note.number > 0 else "", note.text, WARNING)
	_notes.visible = _notes.get_child_count() > 0


## The armies in sight, a soldier in their owner's colour with the number of units and crossed swords with their
## strength; then of [param site] the recruits left, the workers and the people it brought.
func _show_facts(pos: WorldPos, explored: bool, site: SiteState) -> void:
	_clear(_facts)
	var state: GameState = Game.core.state
	var units: Dictionary[int, int] = {}
	var power: Dictionary[int, float] = {}
	# The hungriest army of the current player.
	var hunger: int = 100
	if explored:
		for army: ArmyState in state.armies_at(pos):
			if Stealth.hidden_from(Game.content, state, state.current().id, army):
				continue
			if army.owner == state.current().id:
				hunger = mini(hunger, Provision.fed_of(Game.content, army))
			units[army.owner] = (units[army.owner] if units.has(army.owner) else 0) + army.size()
			power[army.owner] = (power[army.owner] if power.has(army.owner) else 0.0) + ConquestBot.army_power(Game.content, army)
	for owner_id: int in units:
		_cell(_facts, icon("soldier", CELL_ICON, MapView.owner_color(owner_id)), "%d" % units[owner_id],
			Lang.t("Soldiers here: %s") % RegionInfo.owner_name(owner_id))
		_cell(_facts, icon("swords", CELL_ICON), "%d" % roundi(power[owner_id]), Lang.t("Their fighting strength"))
		if owner_id == state.current().id and hunger < 100:
			_opens(_cell(_facts, icon("hunger", CELL_ICON), "%d%%" % hunger, RegionInfo.fed_army_text(hunger), WARNING), EconomyWindow.FOOD)
	if site != null:
		var def: SiteDef = Game.content.get_site(site.def_id)
		var recruits: Vector2i = RegionInfo.recruits_left(site)
		if recruits.y > 0:
			_cell(_facts, icon("recruits", CELL_ICON), "%d/%d" % [recruits.x, recruits.y], Lang.t("Recruitments left here this month"))
		if def.crew > 0 and site.building == 0 and site.owner == state.current().id:
			var stand: int = Garrisons.at(Game.content, state, site)
			_cell(_facts, icon("castle", CELL_ICON), "%d/%d" % [mini(stand, def.crew), def.crew], RegionInfo.crew_text(site), INK if stand >= def.crew else WARNING)
		if def.workers > 0 and Population.region_at(state, pos) != null:
			_cell(_facts, icon("hammer", CELL_ICON), "%d/%d" % [site.worker_count(), def.workers], Lang.t("Workers: it makes nothing without them"))
			if Yields.matters(def):
				_cell(_facts, icon("ground", CELL_ICON), "%d%%" % Yields.percent(Game.content, state, pos, def),
					RegionInfo.ground_text(def, pos) + "\n" + Lang.t("Good ground: %s, with nothing built on it") % RegionInfo.ground_names(def))
			if def.supervisors > 0:
				var there: int = Supervisors.at(Game.content, state, site)
				_cell(_facts, icon("elite", CELL_ICON), "%d/%d" % [there, def.supervisors], RegionInfo.supervised_text(site), INK if there >= def.supervisors else WARNING)
			for good: String in def.upkeep:
				var paid: bool = site.kept >= 100
				var cell: HBoxContainer = _cell(_facts, icon("upkeep", CELL_ICON), "%d" % def.upkeep[good],
					Lang.t("Upkeep each month: %s") % Economy.describe(def.upkeep) + ("" if paid else "\n" + RegionInfo.unpaid_text(site)), INK if paid else WARNING)
				var sign_of: ResourceIcon = ResourceIcon.make(good, 14.0)
				sign_of.mouse_filter = Control.MOUSE_FILTER_IGNORE
				sign_of.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cell.add_child(sign_of)
				_opens(cell, EconomyWindow.UPKEEP)
		if def.housing > 0 and Population.region_at(state, pos) != null:
			_cell(_facts, icon("house", CELL_ICON), "%d" % def.housing, Lang.t("%d people can live here") % def.housing)
	_pad(_facts)


## The people of the region, where the current player knows who controls it.
func _show_people(world: int, region: int) -> void:
	_clear(_people)
	if RegionInfo.knows_people(world, region):
		var people: RegionInfo.People = RegionInfo.people(world, region)
		_cell(_people, icon("people", CELL_ICON, MapView.owner_color(people.commander) if people.commander >= 0 else DIM), "%d" % people.free,
			Lang.t("Free people: they can work or become soldiers") + "\n" + RegionInfo.obeyed(people.commander))
		_cell(_people, icon("hammer", CELL_ICON), "%d" % people.working, Lang.t("People at work"))
		_cell(_people, icon("growth", CELL_ICON), "%+d" % people.born, Lang.t("Growth each month"))
		_opens(_cell(_people, icon("ration" if people.fed >= 100 else "hunger", CELL_ICON), "%d%%" % people.fed, RegionInfo.fed_text(people.fed),
			INK if people.fed >= 100 else WARNING), EconomyWindow.FOOD)
		var calm: bool = people.happiness >= Game.content.classes.calm
		_opens(_cell(_people, icon("happy" if calm else "unhappy", CELL_ICON), "%d" % people.happiness, RegionInfo.happy_text(people.happiness), INK if calm else WARNING), EconomyWindow.PEOPLE)
	_pad(_people)


## The building [param planned] in place of the empty tile: its name, picture and what the ground there gives it.
func _show_planned(pos: WorldPos, planned: SiteDef) -> void:
	_planned.visible = planned != null
	if planned == null:
		return
	_face.site_id = planned.id
	_face.queue_redraw()
	_name.text = planned.name
	_land.visible = true
	var me: int = Game.core.state.current().id
	if not Yields.matters(planned):
		_planned.text = RegionInfo.reach_text(planned.id, Game.content.regions.force_of(planned.id))
		_planned.add_theme_color_override("font_color", INK)
		_planned.visible = not _planned.text.is_empty()
		return
	_planned.text = RegionInfo.ground_text(planned, pos, me) + " (%s)" % RegionInfo.ground_names(planned)
	var fewer: int = 0
	for site: SiteState in Yields.losers(Game.content, Game.core.state, pos):
		fewer += 1 if site.owner == me else 0
	if fewer > 0:
		_planned.text += "\n" + Lang.n("%d building of yours beside it would make %d%% less", "%d buildings of yours beside it would make %d%% less", fewer) % [fewer, Game.content.ground_each]
	_planned.add_theme_color_override("font_color", MapView.ground_color(Yields.percent(Game.content, Game.core.state, pos, planned, me)).lerp(INK, 0.4))


## What could be built on the tile.
func _show_ground(pos: WorldPos, explored: bool) -> void:
	_clear(_ground)
	if explored:
		for building: SiteDef in RegionInfo.building_ground(pos.world, pos.cell):
			var face: RecruitWindow.SiteFace = RecruitWindow.SiteFace.new()
			face.def_id = building.id
			face.custom_minimum_size = Vector2(20, 20)
			_cell(_ground, face, "", Lang.t("Can be built here: %s") % building.name)
	_pad(_ground)


## Fills [param into] with each resource's icon and "you get/made"; only what is made when [param shared] is off (a
## world without regions, where the holder gets everything).
static func _fill_goods(into: GridContainer, goods: RegionInfo.Goods, shared: bool) -> void:
	_clear(into)
	for resource_id: String in goods.made:
		if goods.made[resource_id] == 0:
			continue
		var made: int = goods.made[resource_id]
		var got: int = goods.got[resource_id] if goods.got.has(resource_id) else 0
		var named: String = Economy.resource_name(resource_id).capitalize()
		var sign_of: ResourceIcon = ResourceIcon.make(resource_id, CELL_ICON)
		if not shared:
			_cell(into, sign_of, "%d" % made, Lang.t("%s made each month: %d") % [named, made])
			continue
		var cell: HBoxContainer = _cell(into, sign_of, "%d" % got, Lang.t("%s: you get %d of the %d made each month") % [named, got, made], INK if got > 0 else DIM)
		cell.add_theme_constant_override("separation", 2)
		_label(cell, 13, DIM).text = "/%d" % made
	_pad(into)


## What the current player's strength on the tile is made of, and where it is going ("50 -> 69").
func _show_reasons(pos: WorldPos) -> void:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var map: RegionMap = RegionControl.on(state, pos.world)
	var now: int = map.strength_at(me, map.tile_of(pos.cell))
	var parts: RegionControl.Parts = RegionControl.parts_at(Game.content, state, me, pos.world, pos.cell)
	var goal: int = parts.total()
	_why.visible = now > 0 or goal > 0
	_clear(_reasons)
	for part: Array in RegionInfo.reasons(parts):
		var symbol: String = part[0]
		var amount: int = part[1]
		var tip: String = part[2]
		if symbol == "ocean" and amount == 0:
			# Only by the sea.
			continue
		_cell(_reasons, icon(symbol, CELL_ICON), "%+d" % amount if amount > 0 else "0", tip).modulate.a = 1.0 if amount > 0 else 0.4
	_cell(_reasons, icon("strength" if goal == now else ("up" if goal > now else "down"), CELL_ICON), "%d" % now if goal == now else "%d → %d" % [now, goal],
		Lang.t("Your strength here now, and what it moves toward") if goal != now else Lang.t("Your strength here"))
	_pad(_reasons)


## Everyone who controls [param region], as far as the current player knows, the strongest first; then what nobody
## controls. Unknown: one part saying so (control -1).
static func slices_of(world: int, region: int) -> Array[Slice]:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	if not RegionControl.known_to(Game.content, state, me, world, region):
		return _with_rest([], false)
	var found: Array[Slice] = []
	for player: int in RegionControl.strongest(Game.content, state, me, world, region):
		found.append(_slice(player, RegionControl.control_of(Game.content, state, player, world, region), Veil.masked(state, me, world, region, player)))
	return _with_rest(found, true)


## The same for tile [param cell]: everyone's share of the goods made there.
static func tile_slices(world: int, cell: Vector2i) -> Array[Slice]:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var map: RegionMap = RegionControl.on(state, world)
	var known: bool = RegionControl.known_to(Game.content, state, me, world, map.region_at(cell)) \
		or Sight.sees(Game.content, state, me, WorldPos.at(world, cell))
	var found: Array[Slice] = []
	for player: int in RegionControl.strongest_at(Game.content, state, me, world, cell):
		found.append(_slice(player, map.share_at(player, map.tile_of(cell)), Veil.masked(state, me, world, map.region_at(cell), player)))
	return _with_rest(found, known)


## [param masked]: whose it is nobody knows ([Veil]).
static func _slice(player: int, control: int, masked: bool = false) -> Slice:
	var made: Slice = Slice.new()
	if masked:
		made.named = Lang.t("Somebody unknown")
		made.color = STRANGER_COLOR
		made.control = control
		return made
	made.faction = Game.core.state.players[player].faction_id
	made.named = RegionInfo.owner_name(player)
	made.color = MapView.owner_color(player)
	made.control = control
	made.mine = player == Game.core.state.current().id
	return made


static func _with_rest(found: Array[Slice], known: bool) -> Array[Slice]:
	var sum: int = 0
	for slice: Slice in found:
		sum += slice.control
	# Less than 2 is only what rounding leaves.
	if sum < 99:
		var rest: Slice = Slice.new()
		rest.control = 100 - sum if known else -1
		found.append(rest)
	return found


## [param heading] and who has how much of it, for a tooltip.
static func told(heading: String, slices: Array[Slice]) -> String:
	var lines: PackedStringArray = PackedStringArray([heading])
	for slice: Slice in slices:
		if slice.control < 0:
			lines.append(Lang.t("Unknown: out of your sight"))
		else:
			lines.append("%s: %d%%" % [slice.named if not slice.named.is_empty() else Lang.t("Nobody"), slice.control])
	return "\n".join(lines)


## The bar: each part as wide as its control, with the faction's symbol and its number where they fit; a light frame
## around the current player's part.
func _draw_bar() -> void:
	var sum: int = 0
	for slice: Slice in _bar_slices:
		sum += maxi(slice.control, 0)
	var left: float = 0.0
	var my_part: Rect2 = Rect2()
	for slice: Slice in _bar_slices:
		var part: Rect2 = Rect2(left, 0.0, _bar.size.x * slice.control / sum if sum > 0 else _bar.size.x, _bar.size.y)
		_bar.draw_rect(part, slice.color)
		if left > 0.5:
			_bar.draw_line(part.position, Vector2(left, part.end.y), Color(0, 0, 0, 0.7), 1.5)
		if slice.mine:
			my_part = part
		_draw_owner(slice, part)
		left = part.end.x
	_bar.draw_rect(Rect2(Vector2.ZERO, _bar.size), Color(0, 0, 0, 0.8), false, 1.0)
	if my_part.has_area():
		_bar.draw_rect(my_part.grow(-1.0), INK, false, 1.5)


## Draws the symbol and number of [param slice] in the middle of [param part] of the bar, or what of them fits.
func _draw_owner(slice: Slice, part: Rect2) -> void:
	var symbol: Texture2D = PlaceholderArt.smooth_texture("factions", slice.faction) if not slice.faction.is_empty() else null
	var number: String = "%d" % slice.control if not slice.named.is_empty() else ""
	if slice.control < 0:
		number = "?"
	var font: Font = _bar.get_theme_default_font()
	var wide: float = font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x if not number.is_empty() else 0.0
	if symbol != null and SYMBOL + 3.0 + wide + 8.0 > part.size.x:
		wide = 0.0
		number = ""
	if symbol != null and SYMBOL + 4.0 > part.size.x:
		symbol = null
	var both: float = wide + (SYMBOL if symbol != null else 0.0) + (3.0 if symbol != null and wide > 0.0 else 0.0)
	var at: float = part.get_center().x - both * 0.5
	if symbol != null:
		_bar.draw_texture_rect(symbol, Rect2(at, (part.size.y - SYMBOL) * 0.5, SYMBOL, SYMBOL), false)
		at += SYMBOL + 3.0
	if wide > 0.0:
		var ink: Color = Color(0.08, 0.06, 0.04) if slice.color.get_luminance() > 0.45 else Color(1, 1, 1)
		_bar.draw_string(font, Vector2(at, part.size.y * 0.5 + 4.5), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)


## The ring: each part as long as its control, clockwise from the top; the current player's control in the middle.
func _draw_ring() -> void:
	var middle: Vector2 = _ring.size * 0.5
	var radius: float = RING.x * 0.5 - 5.0
	_ring.draw_arc(middle, radius, 0.0, TAU, 48, Color(0, 0, 0, 0.8), 9.0, true)
	_ring.draw_arc(middle, radius, 0.0, TAU, 48, NOBODY_COLOR, 7.0, true)
	var from: float = -PI * 0.5
	var mine: int = 0
	var unknown: bool = false
	for slice: Slice in _ring_slices:
		if slice.mine:
			mine = slice.control
		unknown = unknown or slice.control < 0
		if slice.named.is_empty() or slice.control <= 0:
			continue
		var to: float = from + TAU * slice.control / 100.0
		_ring.draw_arc(middle, radius, from, to, maxi(3, ceili(slice.control * 0.5)), slice.color, 7.0, true)
		from = to
	var font: Font = _ring.get_theme_default_font()
	_ring.draw_string(font, Vector2(0.0, middle.y + 5.5), "?" if unknown and mine == 0 else "%d" % mine, HORIZONTAL_ALIGNMENT_CENTER,
		_ring.size.x, 15, INK if mine > 0 else DIM)


## Empties [param box] at once, so its new size is right this frame.
static func _clear(box: Container) -> void:
	for old: Node in box.get_children():
		box.remove_child(old)
		old.queue_free()


static func _label(into: Container, font_size: int, ink: Color) -> Label:
	var label: Label = Parchment.label("", ink, font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(label)
	return label


static func _row(into: Container, gap: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", gap)
	into.add_child(row)
	return row


static func _column(into: Container, gap: int) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", gap)
	into.add_child(column)
	return column


## A grid of [constant COLUMNS] columns of the same width.
static func _grid(into: Container) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 2)
	into.add_child(grid)
	return grid


## A symbol and its number; [param tip] says what it means when the mouse rests on it.
static func _cell(into: Container, symbol: Control, number: String, tip: String, ink: Color = INK) -> HBoxContainer:
	var cell: HBoxContainer = _row(into, 4)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.tooltip_text = tip
	if into is GridContainer:
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	symbol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(symbol)
	if not number.is_empty():
		_label(cell, 14, ink).text = number
	return cell


## A click on [param cell] asks for [param page] of the [EconomyWindow].
func _opens(cell: HBoxContainer, page: String) -> void:
	cell.gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			cell.accept_event()
			economy_pressed.emit(page))


## Fills the last row of [param grid], so its columns keep their width; hides it when it is empty.
static func _pad(grid: GridContainer) -> void:
	grid.visible = grid.get_child_count() > 0
	while grid.visible and grid.get_child_count() % COLUMNS != 0:
		var gap: Control = Control.new()
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(gap)


## A thin line between two parts of the bar.
static func _rule() -> ColorRect:
	var rule: ColorRect = ColorRect.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = Color(1, 1, 1, 0.13)
	rule.custom_minimum_size = Vector2(0, 1)
	return rule


## The picture of a tile: its site, or its land, in a frame of its holder's colour.
class Face:
	extends Control

	var site_id: String = ""
	var terrain_id: String = ""
	var cell: Vector2i = Vector2i.ZERO
	var frame: Color = Color.GRAY
	var ocean: bool = false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if not site_id.is_empty():
			_draw_site(rect)
		elif not terrain_id.is_empty():
			_draw_land(rect)
		else:
			draw_rect(rect, Color(0.12, 0.12, 0.14))
			draw_texture_rect(PlaceholderArt.smooth_texture("ui", "unknown"), rect.grow(-10.0), false, DIM)
		draw_rect(rect.grow(-1.5), frame, false, 3.0)

	func _draw_site(rect: Rect2) -> void:
		var art: Texture2D = PlaceholderArt.picture("sites", site_id)
		if art == null or PlaceholderArt.is_placeholder("sites", site_id):
			draw_rect(rect, MapView.site_ground(Game.content.get_site(site_id)))
		if art != null:
			draw_texture_rect(art, rect.grow(-3.0), false)

	func _draw_land(rect: Rect2) -> void:
		var variants: Array[CanvasTexture] = PlaceholderArt.terrain_variants(terrain_id)
		var ground: Texture2D = PlaceholderArt.ground_art(Game.content, terrain_id)
		if not variants.is_empty():
			draw_texture_rect(variants[0], rect, false)
		elif ground != null:
			draw_texture_rect_region(ground, rect, PlaceholderArt.terrain_region(ground, cell))
		else:
			draw_rect(rect, Game.content.get_terrain(terrain_id).color)
		var decor: Array[Texture2D] = PlaceholderArt.decor(terrain_id)
		if not decor.is_empty():
			draw_texture_rect(decor[0], rect.grow(-3.0), false)
		if ocean:
			draw_texture_rect(PlaceholderArt.smooth_texture("ui", "ocean"), rect.grow(-7.0), false)

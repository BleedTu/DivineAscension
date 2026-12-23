class_name TileBar
extends PanelContainer
## The status bar at the bottom of the map, about the tile under the mouse, in symbols rather than sentences:
##
## - the tile: a picture of its site (or land) framed in its holder's colour, its name, the goods made there as
##   "you get / made", the armies on it, and a ring split between everyone who controls it with your part as number;
## - its region ([RegionControl]), where the land is divided: a crown in the colour of whoever holds the main tile, the
##   name, a bar split between everyone who controls it with their faction's symbol, the region's goods, and its people
##   ([Population]): the free ones, in the colour of whom they obey, those at work, and how many are born each month;
## - in a map view: what your strength on the tile is made of (main tile, home or fort, troops, your site) and where
##   it is going;
## - with the key help (F1): what the symbols mean ([member explained]).

## Leaves room for the item panel beside it in a 1280 pixel wide window.
const WIDTH: float = 460.0
const FACE: Vector2 = Vector2(46, 46)
const RING: Vector2 = Vector2(50, 50)
const BAR_HEIGHT: float = 22.0
const SYMBOL: float = 15.0
const NOBODY_COLOR: Color = Color(0.29, 0.29, 0.32)
const INK: Color = Color(0.95, 0.92, 0.85)
const DIM: Color = Color(0.66, 0.63, 0.56)
const WARNING: Color = Color(0.95, 0.72, 0.42)

## One part of the bar or ring: whose, its colour and control.
class Slice:
	## The faction whose symbol it shows; "" for nobody.
	var faction: String = ""
	var color: Color = NOBODY_COLOR
	## -1: unknown.
	var control: int = 0
	var mine: bool = false

## Whether it says what its symbols mean.
var explained: bool = false:
	set(value):
		explained = value
		if _legend != null:
			_legend.visible = value

var _face: Face
var _name: Label
var _land: Label
var _move: HBoxContainer
var _goods: HFlowContainer
var _armies: HFlowContainer
var _notes: Label
var _ring: Control
var _region: VBoxContainer
var _crown: TextureRect
var _region_name: Label
var _bar: Control
var _region_goods: HFlowContainer
var _people: HBoxContainer
## What could be built on a free tile.
var _ground: HBoxContainer
var _why: VBoxContainer
var _reasons: HBoxContainer
var _legend: VBoxContainer
var _ring_slices: Array[Slice] = []
var _bar_slices: Array[Slice] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.085, 0.88)
	style.border_color = Color(0.42, 0.35, 0.22)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = _column(self, 6)
	column.custom_minimum_size = Vector2(WIDTH, 0)
	_build_tile(column)
	_region = _column(column, 5)
	_region.add_child(_rule())
	var head: HBoxContainer = _row(_region, 6)
	_crown = icon("crown", 18.0)
	head.add_child(_crown)
	_region_name = _label(head, 15, INK)
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.custom_minimum_size = Vector2(160, BAR_HEIGHT)
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.draw.connect(_draw_bar)
	head.add_child(_bar)
	_people = _row(_region, 5)
	_region_goods = _flow(_region)
	_why = _column(column, 5)
	_why.add_child(_rule())
	_reasons = _row(_why, 14)
	_legend = _column(column, 5)
	_legend.visible = explained
	_legend.add_child(_rule())
	var meanings: HFlowContainer = _flow(_legend)
	for meaning: PackedStringArray in [PackedStringArray(["crown", Lang.t("main tile")]), PackedStringArray(["castle", Lang.t("home or fort")]),
			PackedStringArray(["swords", Lang.t("troops, their strength")]), PackedStringArray(["flag", Lang.t("your site")]),
			PackedStringArray(["boot", Lang.t("movement cost")]), PackedStringArray(["soldier", Lang.t("units")]),
			PackedStringArray(["people", Lang.t("free people, in the colour of whom they obey")]), PackedStringArray(["hammer", Lang.t("workers")])]:
		var entry: HBoxContainer = _row(meanings, 4)
		entry.add_child(icon(meaning[0], 15.0))
		_label(entry, 12, DIM).text = meaning[1]
	var numbers: Label = _label(_legend, 12, DIM)
	numbers.text = Lang.t("3 / 4: goods you get / made each month.   Ring: who controls the tile, your percent inside.   Bar: who controls the region.")
	numbers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_tile(column: VBoxContainer) -> void:
	var tile: HBoxContainer = _row(column, 10)
	_face = Face.new()
	_face.custom_minimum_size = FACE
	_face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(_face)
	var middle: VBoxContainer = _column(tile, 1)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	var title: HBoxContainer = _row(middle, 8)
	_name = _label(title, 16, INK)
	_land = _label(title, 13, DIM)
	_move = _row(title, 2)
	_goods = _flow(middle)
	_ground = _row(middle, 4)
	_armies = _flow(middle)
	_notes = _label(middle, 12, WARNING)
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.custom_minimum_size = RING
	_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ring.draw.connect(_draw_ring)
	tile.add_child(_ring)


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
## made of.
func show_tile(pos: WorldPos, why: bool) -> void:
	visible = true
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var explored: bool = Sight.explored(state, me, pos)
	var map: RegionMap = RegionControl.on(state, pos.world) if explored else null
	var region: int = map.region_at(pos.cell) if map != null else -1
	var ocean: bool = map != null and map.list[region].ocean
	var site: SiteState = state.site_at(pos) if explored else null
	var known: int = Sight.known_owner(Game.content, state, me, site) if site != null else Sight.UNKNOWN
	if known == Sight.UNKNOWN:
		site = null
	_show_place(pos, site, known, explored, RegionInfo.name_of(pos.world, region) if ocean else "")
	_fill_goods(_goods, RegionInfo.tile_goods(pos.world, pos.cell) if site != null else RegionInfo.Goods.new(), map != null)
	_show_armies(pos, explored)
	_show_ground(pos, explored)
	_ring.visible = map != null and not ocean
	_region.visible = map != null and (not ocean or site != null)
	_why.visible = false
	if map == null:
		return
	_ring_slices = tile_slices(pos.world, pos.cell)
	_ring.queue_redraw()
	var holder: int = RegionInfo.main_holder(pos.world, region)
	_crown.visible = not ocean
	_crown.modulate = MapView.owner_color(holder) if holder >= 0 else DIM
	_region_name.text = RegionInfo.name_of(pos.world, region)
	_bar.visible = not ocean
	_bar_slices = slices_of(pos.world, region)
	_bar.queue_redraw()
	_fill_goods(_region_goods, RegionInfo.goods(pos.world, region), true)
	_show_people(pos.world, region)
	if why and not ocean:
		_show_reasons(pos)


## The picture, name, way cost and warnings of a tile. [param ocean]: the name of the open ocean it lies in.
func _show_place(pos: WorldPos, site: SiteState, known: int, explored: bool, ocean: String) -> void:
	var terrain: TerrainDef = Game.content.get_terrain(Game.core.state.worlds[pos.world].terrain_at(pos.cell)) if explored else null
	_face.site_id = site.def_id if site != null else ""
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
		_name.text = Game.content.get_site(site.def_id).name
	elif not ocean.is_empty():
		_name.text = ocean
		_land.text = Lang.t("Open ocean")
	_clear(_move)
	_move.add_child(icon("boot", 14.0, DIM))
	_label(_move, 13, DIM).text = "%d" % terrain.move_cost if terrain.passable else "-"
	var notes: PackedStringArray = _notes_on(pos, terrain, site)
	_notes.visible = not notes.is_empty()
	_notes.text = "   ".join(notes)


## What to look out for on a tile, in words: rare and worth reading.
static func _notes_on(pos: WorldPos, terrain: TerrainDef, site: SiteState) -> PackedStringArray:
	var state: GameState = Game.core.state
	var notes: PackedStringArray = PackedStringArray()
	if terrain.harm_percent > 0:
		notes.append((Lang.t("Bitter cold: armies without a shelter lose %d%% a month") if terrain.harm_type == "cold"
			else Lang.t("Scorching heat: armies without a shelter lose %d%% a month")) % terrain.harm_percent)
	if terrain.conceals:
		notes.append(Lang.t("Hides armies"))
	if site != null:
		var def: SiteDef = Game.content.get_site(site.def_id)
		var status: String = RegionInfo.site_status(site)
		if not status.is_empty():
			notes.append(status)
		if site.link != null:
			notes.append(Lang.t("Leads to %s (%d, %d)") % [MapView.world_name(site.link.world), site.link.cell.x, site.link.cell.y])
		if def.holy:
			notes.append(Lang.t("Holy"))
		if site.rumbling:
			notes.append(Lang.t("It rumbles: it erupts when the month ends"))
		if def.dry_every > 0:
			notes.append(Lang.t("Run dry") if def.dry_after(site.worked) else Lang.t("Running dry"))
	if not Sight.sees(Game.content, state, state.current().id, pos):
		notes.append(Lang.t("Out of sight"))
	return notes


## Each army in sight: a soldier in its owner's colour with the number of units, and crossed swords with its strength.
func _show_armies(pos: WorldPos, explored: bool) -> void:
	_clear(_armies)
	var state: GameState = Game.core.state
	if explored:
		for army: ArmyState in state.armies_at(pos):
			if Stealth.hidden_from(Game.content, state, state.current().id, army):
				continue
			var entry: HBoxContainer = _row(_armies, 3)
			entry.add_child(icon("soldier", 16.0, MapView.owner_color(army.owner)))
			_label(entry, 13, INK).text = "%d" % army.units.size()
			entry.add_child(icon("swords", 16.0))
			_label(entry, 13, INK).text = "%d" % roundi(ConquestBot.army_power(Game.content, army))
	_armies.visible = _armies.get_child_count() > 0


## The people of the region, where the current player knows who controls it.
func _show_people(world: int, region: int) -> void:
	_clear(_people)
	var state: GameState = Game.core.state
	_people.visible = Population.on(state, world) != null and not state.worlds[world].regions.list[region].ocean \
		and RegionControl.known_to(Game.content, state, state.current().id, world, region)
	if not _people.visible:
		return
	var people: RegionInfo.People = RegionInfo.people(world, region)
	_people.add_child(icon("people", 18.0, MapView.owner_color(people.commander) if people.commander >= 0 else DIM))
	_label(_people, 14, INK).text = "%d" % people.free
	_people.add_child(icon("hammer", 15.0))
	_label(_people, 14, INK).text = "%d" % people.working
	_label(_people, 13, DIM).text = Lang.t("%+d a month, at most %d") % [people.born, people.most]


## What could be built on the tile.
func _show_ground(pos: WorldPos, explored: bool) -> void:
	_clear(_ground)
	var names: PackedStringArray = RegionInfo.building_ground(pos.world, pos.cell) if explored else PackedStringArray()
	_ground.visible = not names.is_empty()
	if _ground.visible:
		_ground.add_child(icon("hammer", 14.0, DIM))
		_label(_ground, 13, DIM).text = Lang.t("Ground for: %s") % ", ".join(names)


## Fills [param into] with each resource's icon and "you get / made"; only what is made when [param shared] is off (a
## world without regions, where the holder gets everything).
static func _fill_goods(into: HFlowContainer, goods: RegionInfo.Goods, shared: bool) -> void:
	_clear(into)
	for resource_id: String in goods.made:
		if goods.made[resource_id] == 0:
			continue
		var entry: HBoxContainer = _row(into, 3)
		var sign_of: ResourceIcon = ResourceIcon.make(resource_id, 16.0)
		sign_of.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sign_of.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		entry.add_child(sign_of)
		var got: int = goods.got[resource_id] if goods.got.has(resource_id) else 0
		if shared:
			_label(entry, 14, INK if got > 0 else DIM).text = "%d" % got
			_label(entry, 13, DIM).text = "/ %d" % goods.made[resource_id]
		else:
			_label(entry, 14, INK).text = "%d" % goods.made[resource_id]
	into.visible = into.get_child_count() > 0


## What the current player's strength on the tile is made of, and where it is going ("50 -> 69").
func _show_reasons(pos: WorldPos) -> void:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var map: RegionMap = state.worlds[pos.world].regions
	var now: int = map.strength_at(me, map.tile_of(pos.cell))
	var parts: RegionControl.Parts = RegionControl.parts_at(Game.content, state, me, pos.world, pos.cell)
	var goal: int = parts.total()
	_why.visible = now > 0 or goal > 0
	_clear(_reasons)
	for part: Array in [["crown", parts.centre], ["castle", parts.fort], ["swords", parts.troops], ["flag", parts.held]]:
		var amount: int = part[1]
		var symbol: String = part[0]
		var entry: HBoxContainer = _row(_reasons, 4)
		entry.modulate.a = 1.0 if amount > 0 else 0.4
		entry.add_child(icon(symbol, 16.0))
		_label(entry, 13, INK).text = "%+d" % amount if amount > 0 else "0"
	var space: Control = Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reasons.add_child(space)
	if goal != now:
		_reasons.add_child(icon("up" if goal > now else "down", 14.0))
	_label(_reasons, 14, INK).text = "%d" % now if goal == now else "%d → %d" % [now, goal]


## Everyone who controls [param region], as far as the current player knows, the strongest first; then what nobody
## controls. Unknown: one part saying so (control -1).
static func slices_of(world: int, region: int) -> Array[Slice]:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	if not RegionControl.known_to(Game.content, state, me, world, region):
		return _with_rest([], false)
	var found: Array[Slice] = []
	for player: int in RegionControl.strongest(Game.content, state, me, world, region):
		found.append(_slice(player, RegionControl.control_of(Game.content, state, player, world, region)))
	return _with_rest(found, true)


## The same for tile [param cell]: everyone's share of the goods made there.
static func tile_slices(world: int, cell: Vector2i) -> Array[Slice]:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var map: RegionMap = state.worlds[world].regions
	var known: bool = RegionControl.known_to(Game.content, state, me, world, map.region_at(cell)) \
		or Sight.sees(Game.content, state, me, WorldPos.at(world, cell))
	var found: Array[Slice] = []
	for player: int in RegionControl.strongest_at(Game.content, state, me, world, cell):
		found.append(_slice(player, map.share_at(player, map.tile_of(cell))))
	return _with_rest(found, known)


static func _slice(player: int, control: int) -> Slice:
	var made: Slice = Slice.new()
	made.faction = Game.core.state.players[player].faction_id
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
	var number: String = "%d" % slice.control if not slice.faction.is_empty() else ""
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
		if slice.faction.is_empty() or slice.control <= 0:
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


static func _flow(into: Container) -> HFlowContainer:
	var flow: HFlowContainer = HFlowContainer.new()
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 1)
	into.add_child(flow)
	return flow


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

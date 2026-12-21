class_name MapView
extends Node2D
## Draws one world of the running game and turns mouse clicks into commands.
##
## Looks: each tile is 64 px. An army is a card inset in its tile, filled with its owner's colour (grey for
## independents), showing the place it stands on faintly behind its commander's sprite
## ([method PlaceholderArt.draw_in_card]). Several armies on one tile show one card (the selected one's, if it
## is there) with the edges of the others behind it. The selected armies' cards blink gently and their tile
## gets corner brackets, as does a selected site. Crossed swords mark every tile that will be attacked when
## the month ends; an army waiting to attack is drawn on that tile, in the battle, not where it waits. When an
## army moves, its card slides along its path. Troops without a commander have no card: one of them stands on
## the tile as it is, the most common kind among them ([method _draw_loose]), under any commander's card there. Sites fill their tile; owned ones have a border in the owner's
## colour.
##
## Controls: left click selects your army (again on the same tile: the next army there) or moves the selection
## to a tile; Shift+left click adds your armies on a tile to the selection (they move together, see
## [GroupMoveCommand]); right click on the selected army's tile (or on your army when none is selected) opens
## its troops on the battlefield ([signal troops_requested]); elsewhere it moves the selection there, onto your
## own armies too, or deselects when it cannot go there.
##
## Responsible for: terrain, sites, gates, armies (players' and neutral), the selected army's reachable tiles
## and the path or attack preview; selecting armies and sites and sending [MoveCommand]s through the Game
## autoload. Reach and paths span worlds: switch to another world ([method show_world]) and the tiles the
## selected army can reach there through gates light up.
## Must never: change the game state itself. It reads [member GameCore.state] and submits commands.

## The selected army changed (-1 = none).
signal selection_changed(army_id: int)
## The selected site changed (-1 = none). Set when clicking a tile with one of the player's sites.
signal site_selected(site_id: int)
## The mouse moved to another tile (may be outside the map).
signal hover_changed(cell: Vector2i)
## Another world is shown.
signal world_changed(world: int)
## The camera should look at [param point] (map pixels), e.g. after [method go_to].
signal look_requested(point: Vector2)
## The player asked to see the troops of [param army_id] and of your other armies with it.
signal troops_requested(army_id: int)

const TILE: int = PlaceholderArt.MAP_TILE

## Space between a tile's edge and its army card or site, in pixels: the card and the site are 56 px.
const INSET: float = PlaceholderArt.MAP_INSET
## Line drawings (terrain marks, path ends) were laid out for 32 px tiles; this scales them.
const MARK_SCALE: float = TILE / 32.0
const BRACKET_COLOR: Color = Color(1, 0.82, 0.3)
const GRID_COLOR: Color = Color(0, 0, 0, 0.14)
## Landmarks' names: faint parchment letters with a soft dark edge, this far above the top of the landmark.
const NAME_COLOR: Color = Color(1.0, 0.94, 0.78, 0.78)
const NAME_SHADE: Color = Color(0.1, 0.07, 0.04, 0.45)
const NAME_SIZE: int = 15
const NAME_OUTLINE: int = 4
const NAME_GAP: float = 4.0
const NAME_WIDTH: float = 240.0
const REACH_COLOR: Color = Color(1, 1, 1, 0.22)
const PATH_COLOR: Color = Color(1, 0.95, 0.6, 0.95)
const ATTACK_COLOR: Color = Color(1, 0.35, 0.3, 0.95)
const SELECT_COLOR: Color = Color(1, 1, 1)
const NEUTRAL_COLOR: Color = Color(0.55, 0.55, 0.55)
const GATE_COLOR: Color = Color(0.78, 0.6, 1.0)
## The mark in the top left corner of a tile with a way to another world: its size, fill, frame and star
## (placeholder until assets/ui/portal.png exists).
const PORTAL_MARK: float = 20.0
const PORTAL_FILL: Color = Color(0.17, 0.09, 0.3, 0.94)
const PORTAL_FRAME: Color = Color(0.93, 0.8, 0.5)
const PORTAL_STAR: Color = Color(0.96, 0.94, 1.0)
## A landmark standing on a cloud shows this share of its picture (from its top), and the cloud wreath around
## the cut has this many puffs.
const SUMMIT_SHOWN: float = 0.5
const WREATH_PUFFS: int = 9
const SWORD_COLOR: Color = Color(0.93, 0.93, 0.96)
## How fast and how strongly the selected armies' cards blink.
const BLINK_SPEED: float = 5.0
const BLINK_STRENGTH: float = 0.22
## How long a tile flashes after [method go_to], in seconds.
const FLASH_SECONDS: float = 3.0
## How long a moving card takes per tile, and at most for a whole move, in seconds.
const SLIDE_STEP_SECONDS: float = 0.14
const SLIDE_MAX_SECONDS: float = 1.2

## Index of the world being shown.
var world_index: int = 0
## Set before the view enters the tree: it only draws the terrain of world [member world_index] (ground, water,
## soft edges, trees), as the world seen far below another one; no sites, armies or input.
var backdrop: bool = false
## Set by the debug panel: the next left click on the map picks that tile for it (called with a [WorldPos])
## instead of doing anything else; a right click cancels.
var picking: Callable = Callable()
## The lead selected army (the one whose details are shown), or -1.
var selected_army: int = -1
## Further selected armies, moving together with the lead one.
var group: Array[int] = []
var selected_site: int = -1
var _hover: Vector2i = Vector2i(-1, -1)
## The site on each tile of the world shown, filled while the map draws (army cards show the site behind them).
var _site_cells: Dictionary[Vector2i, SiteState] = {}
## The tiles the sites and army cards were last drawn for: the view and [constant VIEW_MARGIN] around it. Big maps
## hold thousands of sites and armies; only those near the view are drawn, again when the view leaves this.
var _drawn: Rect2i = Rect2i()
## Tiles drawn past the edge of the view each way.
const VIEW_MARGIN: int = 8
## The lead army's reach, and every selected army's.
var _reach: Pathfinder.Reach
var _reaches: Array[Pathfinder.Reach] = []
## Drawn above everything and redrawn every frame: the blinking and the flash after [method go_to].
var _overlay: Node2D
## Drawn behind everything else, in this order: the terrain; moving water ([WaterLayer]); its soft edges ([BlendLayer]); the tile grid; the
## trees and hills on it ([DecorLayer]). Sites, paths and army cards are drawn over them all.
var _ground: Node2D
var _water: WaterLayer
var _blend: BlendLayer
var _grid: Node2D
## Landmarks' names, over the trees and mountains, under sites and army cards.
var _names: Node2D
## The sites (under the reach and paths MapView draws itself) and the army cards (over them).
var _sites: Node2D
var _armies: Node2D
## Where the drawing functions of sites and army cards draw: the layer being drawn.
var _canvas: CanvasItem
var _name_font: SystemFont
## The soft round puff of the cloud wreath around a summit (made once).
var _puff: GradientTexture2D
var _decor: DecorLayer
## The world below the one shown, seen through its open sky ([member WorldDef.below]), and the clouds over it.
var _below: MapView
var _clouds: CloudLayer
var _time: float = 0.0
var _flash_pos: WorldPos = null
var _flash_left: float = 0.0
## Cards sliding along their path: army id -> {"world", "points" (tile centres), "time", "length"}.
var _slides: Dictionary[int, Dictionary] = {}


func _ready() -> void:
	if backdrop:
		_make_terrain_layers()
		set_process(false)
		set_process_unhandled_input(false)
		return
	Game.game_started.connect(_on_game_started)
	Game.events_happened.connect(_on_events)
	_below = MapView.new()
	_below.backdrop = true
	_below.show_behind_parent = true
	_below.visible = false
	add_child(_below)
	_clouds = CloudLayer.new()
	_clouds.map_view = self
	_clouds.show_behind_parent = true
	add_child(_clouds)
	_make_terrain_layers()
	_names = Node2D.new()
	_names.show_behind_parent = true
	add_child(_names)
	_names.draw.connect(_draw_landmark_names)
	_sites = Node2D.new()
	_sites.show_behind_parent = true
	add_child(_sites)
	_sites.draw.connect(_draw_sites)
	_armies = Node2D.new()
	add_child(_armies)
	_armies.draw.connect(_draw_armies)
	_overlay = Node2D.new()
	_overlay.z_index = 1
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)


## The terrain's layers, drawn behind everything in this order: ground, moving water, soft edges, grid, trees.
func _make_terrain_layers() -> void:
	_ground = Node2D.new()
	_ground.show_behind_parent = true
	add_child(_ground)
	_water = WaterLayer.new()
	_water.map_view = self
	_water.show_behind_parent = true
	add_child(_water)
	_blend = BlendLayer.new()
	_blend.map_view = self
	_blend.show_behind_parent = true
	add_child(_blend)
	_grid = Node2D.new()
	_grid.show_behind_parent = true
	add_child(_grid)
	_decor = DecorLayer.new()
	_decor.map_view = self
	_decor.show_behind_parent = true
	add_child(_decor)
	_grid.visible = not backdrop


func _process(delta: float) -> void:
	_time += delta
	if Game.core != null and not backdrop and not _drawn.encloses(_view_tiles()):
		_redraw()
	_flash_left = maxf(_flash_left - delta, 0.0)
	if selected_army != -1 or _flash_left > 0.0:
		_overlay.queue_redraw()
	if not _slides.is_empty():
		for army_id: int in _slides.keys():
			var slide: Dictionary = _slides[army_id]
			slide["time"] = DictRead.get_float(slide, "time") + delta
			if DictRead.get_float(slide, "time") >= DictRead.get_float(slide, "length"):
				_slides.erase(army_id)
		_redraw()


## Where [param army] is shown: on the tile it attacks while it waits for the battle, else where it stands.
static func shown_pos(army: ArmyState) -> WorldPos:
	return army.attack_target if army.attack_target != null else army.pos


## Starts the cards of armies that moved sliding along their paths.
func _start_slides(events: Array[GameEvent]) -> void:
	for event: GameEvent in events:
		var army_id: int = DictRead.get_int(event.data, "army", -1)
		if Game.core.state.get_army(army_id) == null:
			continue
		var points: PackedVector2Array = PackedVector2Array()
		var world: int = -1
		if event.type == GameEvent.ARMY_MOVED:
			var from: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "from"))
			var to: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "to"))
			world = to.world
			if from.world == world:
				points.append(cell_center(from.cell))
			for step: Variant in DictRead.get_array(event.data, "path"):
				var place: Array = step if step is Array else []
				if place.size() >= 3 and roundi(DictRead.to_float(place[2])) == world:
					points.append(cell_center(Vector2i(roundi(DictRead.to_float(place[0])), roundi(DictRead.to_float(place[1])))))
			if points.is_empty() or points[points.size() - 1] != cell_center(to.cell):
				points.append(cell_center(to.cell))
		elif event.type == GameEvent.ATTACK_ORDERED:
			var target: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "target"))
			var stop: WorldPos = WorldPos.from_dict(DictRead.get_dict(event.data, "from"))
			world = target.world
			if stop.world == world:
				points.append(cell_center(stop.cell))
			points.append(cell_center(target.cell))
		else:
			continue
		if _slides.has(army_id) and DictRead.get_int(_slides[army_id], "world") == world:
			var earlier: PackedVector2Array = _slides[army_id]["points"]
			for index: int in points.size():
				if index > 0 or earlier.is_empty() or earlier[earlier.size() - 1] != points[0]:
					earlier.append(points[index])
			points = earlier
		if points.size() < 2:
			continue
		_slides[army_id] = {"world": world, "points": points, "time": 0.0,
			"length": minf(SLIDE_STEP_SECONDS * (points.size() - 1), SLIDE_MAX_SECONDS)}


## Where a sliding card's centre is now.
func _slide_point(slide: Dictionary) -> Vector2:
	var points: PackedVector2Array = slide["points"]
	var share: float = clampf(DictRead.get_float(slide, "time") / maxf(DictRead.get_float(slide, "length"), 0.001), 0.0, 1.0)
	var along: float = share * (points.size() - 1)
	var index: int = mini(floori(along), points.size() - 2)
	return points[index].lerp(points[index + 1], along - index)


## Shows the world of [param pos], asks the camera to look at it and makes the tile flash for a moment.
func go_to(pos: WorldPos) -> void:
	show_world(pos.world)
	_flash_pos = pos.duplicate_pos()
	_flash_left = FLASH_SECONDS
	look_requested.emit(cell_center(pos.cell))
	_overlay.queue_redraw()


## Every selected army: the lead one first, then the rest of the group.
func selected_armies() -> Array[int]:
	var chosen: Array[int] = []
	if selected_army != -1:
		chosen.append(selected_army)
	for army_id: int in group:
		if army_id != selected_army and not chosen.has(army_id):
			chosen.append(army_id)
	return chosen


## Adds [param army_id] to the armies moving together, or takes it out. With nothing selected it becomes the
## lead army; taking out the lead army hands the lead to the next one.
func toggle_in_group(army_id: int) -> void:
	if selected_army == -1:
		select_army(army_id)
		return
	if army_id == selected_army:
		if group.is_empty():
			return
		selected_army = group.pop_front()
	elif group.has(army_id):
		group.erase(army_id)
	else:
		group.append(army_id)
	_selection_updated()


## Size of the shown world in pixels.
func world_size() -> Vector2:
	if Game.core == null:
		return Vector2.ZERO
	var map: WorldMap = Game.core.state.worlds[world_index]
	return Vector2(map.width * TILE, map.height * TILE)


## The size of the world shown, in tiles.
func map_size_tiles() -> Vector2i:
	if Game.core == null or world_index >= Game.core.state.worlds.size():
		return Vector2i.ZERO
	var map: WorldMap = Game.core.state.worlds[world_index]
	return Vector2i(map.width, map.height)


## Turns the trees' wind and the moving water on or off (for measuring what they cost: [FrameBenchmark]).
func show_effects(wind: bool, water: bool) -> void:
	_decor.set_wind(wind)
	_water.visible = water
	if _below != null:
		_below.show_effects(wind, water)


## Draws every layer again, for art read anew (debug panel).
func refresh_art() -> void:
	_redraw_terrain()


## Shows or hides the tile grid (debug panel).
func show_grid(on: bool) -> void:
	_grid.visible = on


## As if the mouse moved onto [param cell] ([FrameBenchmark]).
func simulate_hover(cell: Vector2i) -> void:
	_set_hover(cell)


func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell * TILE) + Vector2(TILE, TILE) * 0.5


## Shows world [param index] (wrapping around the game's worlds).
func show_world(index: int) -> void:
	if Game.core == null:
		return
	var count: int = Game.core.state.worlds.size()
	var wrapped: int = posmod(index, count)
	if wrapped == world_index:
		return
	world_index = wrapped
	_hover = Vector2i(-1, -1)
	world_changed.emit(world_index)
	_redraw_terrain()


## Shows the next ([param direction] 1) or previous (-1) world among those the current player can see.
func step_world(direction: int) -> void:
	var shown: Array[int] = shown_worlds()
	if shown.is_empty():
		return
	var at: int = shown.find(world_index)
	show_world(shown[0] if at < 0 else shown[posmod(at + direction, shown.size())])


## The worlds the current player can see, in game order: every world except those hidden until a secret the
## player has not learned (data/worlds.json "hidden_until"), unless one of their armies is there.
static func shown_worlds() -> Array[int]:
	var shown: Array[int] = []
	if Game.core == null:
		return shown
	var state: GameState = Game.core.state
	var player: PlayerState = state.current()
	for index: int in state.worlds.size():
		var def: WorldDef = Game.content.get_world(state.worlds[index].def_id)
		var visible_world: bool = def == null or def.hidden_until.is_empty() or player.secrets.has(def.hidden_until)
		for army: ArmyState in state.armies_of(player.id):
			visible_world = visible_world or army.pos.world == index
		if visible_world:
			shown.append(index)
	return shown


## The display name of a world of the running game.
static func world_name(index: int) -> String:
	if Game.core == null or index < 0 or index >= Game.core.state.worlds.size():
		return "?"
	var def: WorldDef = Game.content.get_world(Game.core.state.worlds[index].def_id)
	return def.name if def != null else Game.core.state.worlds[index].def_id


## Colour of an owner: their faction colour, grey for neutrals and nobody.
static func owner_color(owner_id: int) -> Color:
	if owner_id < 0 or Game.core == null or owner_id >= Game.core.state.players.size():
		return NEUTRAL_COLOR
	var faction: FactionDef = Game.content.get_faction(Game.core.state.players[owner_id].faction_id)
	return faction.color if faction != null else Color.WHITE


## Selects an army (alone) and shows the world it is on.
func select_army(army_id: int) -> void:
	selected_army = army_id
	group.clear()
	_selection_updated()


func _selection_updated() -> void:
	var army_id: int = selected_army
	_refresh_reach()
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	if army != null:
		show_world(army.pos.world)
	selection_changed.emit(selected_army)
	var site: SiteState = Game.core.state.site_at(army.pos) if army != null else null
	select_site(site.id if site != null and site.owner == army.owner else -1)
	_redraw()


func select_site(site_id: int) -> void:
	if site_id != selected_site:
		selected_site = site_id
		site_selected.emit(selected_site)
	_redraw()


## Selects the current player's next army (in id order), wrapping around.
func select_next_army() -> void:
	var own: Array[ArmyState] = Game.core.state.armies_of(Game.core.state.current().id)
	if own.is_empty():
		return
	var next_index: int = 0
	for i: int in own.size():
		if own[i].id == selected_army:
			next_index = (i + 1) % own.size()
	select_army(own[next_index].id)


func _on_game_started() -> void:
	world_index = 0
	_redraw_terrain()
	world_changed.emit(world_index)
	var own: Array[ArmyState] = Game.core.state.armies_of(Game.core.state.current().id)
	select_army(own[0].id if not own.is_empty() else -1)


func _on_events(events: Array[GameEvent]) -> void:
	_start_slides(events)
	for event: GameEvent in events:
		if event.type == GameEvent.CLOUDS_DRIFTED and DictRead.get_int(event.data, "world", -1) == world_index:
			_refresh_ground()
			_clouds.refresh(true)
	_redraw()
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var army: ArmyState = state.get_army(selected_army)
	if army == null or army.owner != me:
		var own: Array[ArmyState] = state.armies_of(me)
		select_army(own[0].id if not own.is_empty() else -1)
		return
	var kept: Array[int] = []
	for army_id: int in group:
		var member: ArmyState = state.get_army(army_id)
		if member != null and member.owner == me:
			kept.append(army_id)
	group = kept
	_selection_updated()


func _refresh_reach() -> void:
	_reach = null
	_reaches.clear()
	if Game.core == null:
		return
	for army_id: int in selected_armies():
		var reach: Pathfinder.Reach = Game.core.reach_of(army_id)
		if reach != null:
			_reaches.append(reach)
	if Game.core.state.get_army(selected_army) != null:
		_reach = Game.core.reach_of(selected_army)


## Whether every selected army can get to [param place] this month (or attack it).
func _can_go(place: Vector3i) -> bool:
	if _reaches.is_empty():
		return false
	for reach: Pathfinder.Reach in _reaches:
		if not reach.can_reach(place) and not reach.can_attack(place):
			return false
	return true


## Sends [param army_id] (with the armies selected with it) through the way to another world on its tile: to
## the other end, or into battle there when it is held ([CommanderPanel], E).
func go_through(army_id: int) -> void:
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	var way: WorldPos = CommanderPanel.way_out(Game.core.state, army) if army != null else null
	if way == null:
		return
	if not selected_armies().has(army_id):
		select_army(army_id)
	_send_to(way)


## Sends the selected armies to [param here]: one [MoveCommand], or a [GroupMoveCommand] for several.
func _send_to(here: WorldPos) -> void:
	var chosen: Array[int] = selected_armies()
	var me: int = Game.core.state.current().id
	if chosen.size() == 1:
		Game.submit(MoveCommand.create(me, chosen[0], here))
	else:
		Game.submit(GroupMoveCommand.create(me, chosen, here))


## Your armies shown on [param here] (see [method shown_pos]), in id order.
func _own_armies_at(here: WorldPos) -> Array[ArmyState]:
	var own: Array[ArmyState] = []
	for army_id: int in Game.core.state.army_ids_sorted():
		var army: ArmyState = Game.core.state.armies[army_id]
		if army.owner == Game.core.state.current().id and shown_pos(army).equals(here):
			own.append(army)
	return own


func _set_hover(cell: Vector2i) -> void:
	if cell != _hover:
		_hover = cell
		hover_changed.emit(cell)
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if Game.core == null:
		return
	if event is InputEventMouseMotion:
		_set_hover(_mouse_cell())
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if not button.pressed:
			return
		if picking.is_valid() and button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var picked: Callable = picking
			picking = Callable()
			if button.button_index == MOUSE_BUTTON_LEFT and Game.core.state.worlds[world_index].in_bounds(_mouse_cell()):
				picked.call(WorldPos.at(world_index, _mouse_cell()))
			get_viewport().set_input_as_handled()
			return
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.shift_pressed:
				_shift_click(_mouse_cell())
			else:
				_click(_mouse_cell())
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_RIGHT:
			_right_click(_mouse_cell())
			get_viewport().set_input_as_handled()


func _click(cell: Vector2i) -> void:
	var state: GameState = Game.core.state
	var map: WorldMap = state.worlds[world_index]
	if not map.in_bounds(cell):
		return
	var here: WorldPos = WorldPos.at(world_index, cell)
	var own: Array[ArmyState] = _own_armies_at(here)
	if not own.is_empty():
		# Select an army here; clicking the selected army's tile again picks the next army on it.
		var next_index: int = 0
		for i: int in own.size():
			if own[i].id == selected_army:
				next_index = (i + 1) % own.size()
		select_army(own[next_index].id)
		return
	if _can_go(Pathfinder.node(here)):
		_send_to(here)
		return
	var site: SiteState = state.site_at(here)
	if site != null and site.owner == state.current().id:
		select_site(site.id)


## Shift+click: your armies on the tile join the selection, or leave it if they are all in it already.
func _shift_click(cell: Vector2i) -> void:
	if not Game.core.state.worlds[world_index].in_bounds(cell):
		return
	var own: Array[ArmyState] = _own_armies_at(WorldPos.at(world_index, cell))
	var chosen: Array[int] = selected_armies()
	var all_in: bool = true
	for army: ArmyState in own:
		all_in = all_in and chosen.has(army.id)
	for army: ArmyState in own:
		if chosen.has(army.id) == all_in:
			toggle_in_group(army.id)


## Right click: on the selected army's tile (or on your army when none is selected) it shows the troops;
## elsewhere the selected armies go there, onto your own armies too; anywhere they cannot go deselects.
func _right_click(cell: Vector2i) -> void:
	var here: WorldPos = WorldPos.at(world_index, cell)
	var own: Array[ArmyState] = _own_armies_at(here)
	var lead: ArmyState = Game.core.state.get_army(selected_army)
	if lead != null and shown_pos(lead).equals(here):
		troops_requested.emit(lead.id)
		return
	if lead == null and not own.is_empty():
		select_army(own[0].id)
		troops_requested.emit(own[0].id)
		return
	var already_there: bool = true
	for army_id: int in selected_armies():
		var army: ArmyState = Game.core.state.get_army(army_id)
		already_there = already_there and army != null and army.pos.equals(here)
	if Game.core.state.worlds[world_index].in_bounds(cell) and not already_there and _can_go(Pathfinder.node(here)):
		_send_to(here)
		return
	select_army(-1)
	select_site(-1)


func _mouse_cell() -> Vector2i:
	var local: Vector2 = get_local_mouse_position()
	return Vector2i(floori(local.x / TILE), floori(local.y / TILE))


## The selected army's reach and the path to the tile under the mouse: the only part redrawn as the mouse moves.
func _draw() -> void:
	if Game.core == null or backdrop:
		return
	_canvas = self
	_draw_reach()
	_draw_path()


## The tiles on screen (a little more where the view is not a whole number of tiles).
func _view_tiles() -> Rect2i:
	var inverse: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var screen: Rect2 = get_viewport_rect()
	var corner_a: Vector2 = inverse * screen.position
	var corner_b: Vector2 = inverse * screen.end
	var top_left: Vector2i = Vector2i((corner_a.min(corner_b) / TILE).floor())
	var bottom_right: Vector2i = Vector2i((corner_a.max(corner_b) / TILE).ceil())
	return Rect2i(top_left, bottom_right - top_left)


## Every site on the world shown near the view, under the paths and army cards.
func _draw_sites() -> void:
	if Game.core == null:
		return
	_canvas = _sites
	var state: GameState = Game.core.state
	_site_cells.clear()
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.pos.world == world_index:
			if _drawn.has_point(site.pos.cell):
				_draw_site(site)
			if not _site_cells.has(site.pos.cell):
				_site_cells[site.pos.cell] = site


## The army cards, over the sites and paths.
func _draw_armies() -> void:
	if Game.core == null:
		return
	_canvas = _armies
	var state: GameState = Game.core.state
	if _site_cells.is_empty():
		for site_id: int in state.site_ids_sorted():
			var site: SiteState = state.sites[site_id]
			if site.pos.world == world_index and not _site_cells.has(site.pos.cell):
				_site_cells[site.pos.cell] = site
	# One card per tile: the selected army's when it is there, else one of yours, else the first. Back rows
	# first. Sliding cards are drawn on top, where they are on their way.
	var by_tile: Dictionary[Vector2i, Array] = {}
	var sliding: Array[ArmyState] = []
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		if _slides.has(army_id):
			sliding.append(army)
			continue
		var at: WorldPos = shown_pos(army)
		if at.world == world_index and _drawn.has_point(at.cell):
			if not by_tile.has(at.cell):
				by_tile[at.cell] = []
			by_tile[at.cell].append(army)
	var tiles: Array[Vector2i] = by_tile.keys()
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var chosen: Array[int] = selected_armies()
	var me: int = state.current().id
	for cell: Vector2i in tiles:
		var here: Array[ArmyState] = []
		var loose: Array[ArmyState] = []
		for army: ArmyState in by_tile[cell]:
			(loose if army.leaderless() else here).append(army)
		# Troops without a commander stand on the tile; a commander's card covers them unless they are selected.
		if not loose.is_empty() and (here.is_empty() or _selected_among(loose)):
			_draw_loose(loose, _inner(cell), _selected_among(loose))
			continue
		if here.is_empty():
			continue
		var shown: ArmyState = here[0]
		for army: ArmyState in here:
			if army.owner == me and shown.owner != me:
				shown = army
		for army: ArmyState in here:
			if chosen.has(army.id) and not chosen.has(shown.id):
				shown = army
			if army.id == selected_army:
				shown = army
		_draw_army(shown, _inner(cell), here.size() - 1)
	# Ways to other worlds are marked over the cards, so the mark shows even with an army on it.
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.link != null and site.pos.world == world_index and _drawn.has_point(site.pos.cell):
			_draw_portal_mark(site)
	_draw_attacks()
	for army: ArmyState in sliding:
		var slide: Dictionary = _slides[army.id]
		if DictRead.get_int(slide, "world") == world_index:
			var size_px: Vector2 = Vector2(TILE, TILE) - Vector2(INSET, INSET) * 2.0
			_draw_army(army, Rect2(_slide_point(slide) - size_px * 0.5, size_px))


## Crossed swords on every tile that will be attacked when the month ends.
func _draw_attacks() -> void:
	var marked: Dictionary[Vector2i, bool] = {}
	for army_id: int in Game.core.state.army_ids_sorted():
		var army: ArmyState = Game.core.state.armies[army_id]
		if army.attack_target != null and army.attack_target.world == world_index and not marked.has(army.attack_target.cell):
			marked[army.attack_target.cell] = true
			MiniIcon.draw_icon(_canvas, MiniIcon.Kind.SWORDS, _inner(army.attack_target.cell).grow(-2), SWORD_COLOR)


## The blinking of the selected armies' cards and the flash of the tile [method go_to] went to.
func _draw_overlay() -> void:
	if Game.core == null:
		return
	var glow: float = BLINK_STRENGTH * (0.5 + 0.5 * sin(_time * BLINK_SPEED))
	var lit: Dictionary[Vector2i, bool] = {}
	for army_id: int in selected_armies():
		var army: ArmyState = Game.core.state.get_army(army_id)
		if army == null or _slides.has(army_id):
			continue
		var at: WorldPos = shown_pos(army)
		if at.world == world_index and not lit.has(at.cell):
			lit[at.cell] = true
			_overlay.draw_rect(_inner(at.cell), Color(1, 1, 1, glow))
	if _flash_left > 0.0 and _flash_pos != null and _flash_pos.world == world_index:
		var pulse: float = 0.5 + 0.5 * sin(_time * 8.0)
		var rect: Rect2 = Rect2(Vector2(_flash_pos.cell * TILE), Vector2(TILE, TILE)).grow(3.0 + pulse * 4.0)
		_overlay.draw_rect(rect, Color(1, 0.3, 0.25, minf(_flash_left, 1.0)), false, 4.0)


## Redraws what changes as the game goes on: sites, armies, paths. Done on every selection, event and frame of an
## army's move; moving the mouse redraws only the path ([method queue_redraw]).
func _redraw() -> void:
	_drawn = _view_tiles().grow(VIEW_MARGIN)
	queue_redraw()
	_sites.queue_redraw()
	_armies.queue_redraw()


## Redraws the terrain and everything on it (ground, water, soft edges, grid, trees, landmark names): costly, and
## needed only when another world is shown or a game starts (the terrain never changes during a game).
func _redraw_terrain() -> void:
	_refresh_ground()
	_water.refresh()
	_blend.refresh()
	_refresh_grid()
	_decor.redraw()
	if backdrop:
		return
	_redraw()
	_names.queue_redraw()
	_show_below()
	_clouds.refresh()


## Shows the world below the one shown (if it has one) through its open sky.
func _show_below() -> void:
	var map: WorldMap = Game.core.state.worlds[world_index] if Game.core != null and world_index < Game.core.state.worlds.size() else null
	var def: WorldDef = Game.content.get_world(map.def_id) if map != null else null
	var below: int = Game.core.state.world_index_of(def.below) if def != null and not def.below.is_empty() else -1
	_below.visible = below >= 0
	if below >= 0:
		_below.world_index = below
		_below._redraw_terrain()


## Draws the ground of the world shown again, in pieces ([MapChunks]).
func _refresh_ground() -> void:
	MapChunks.clear(_ground)
	if Game.core == null or world_index >= Game.core.state.worlds.size():
		return
	var map: WorldMap = Game.core.state.worlds[world_index]
	var grounds: Array[TerrainGround] = TerrainGround.of_map(Game.content, map, world_index)
	MapChunks.fill(_ground, Vector2i(map.width, map.height), func(canvas: CanvasItem, part: Rect2i) -> void:
		_draw_terrain(canvas, map, grounds, part))


func _draw_terrain(canvas: CanvasItem, map: WorldMap, grounds: Array[TerrainGround], part: Rect2i) -> void:
	# Tiles never overlap: each picture's tiles are drawn together, so they batch into few draw calls.
	var by_art: Dictionary[Texture2D, Array] = {}
	for y: int in range(part.position.y, part.end.y):
		for x: int in range(part.position.x, part.end.x):
			var cell: Vector2i = Vector2i(x, y)
			var rect: Rect2 = Rect2(Vector2(cell * TILE), Vector2(TILE, TILE))
			var ground: TerrainGround = grounds[y * map.width + x]
			if ground.art != null:
				if not by_art.has(ground.art):
					by_art[ground.art] = []
				by_art[ground.art].append([rect, ground.region])
				continue
			var terrain_id: String = map.terrain_at(cell)
			var terrain: TerrainDef = Game.content.get_terrain(terrain_id)
			if terrain != null and terrain.see_through:
				continue
			canvas.draw_rect(rect, terrain.color if terrain != null else Color.MAGENTA)
			# No mark where trees stand on the tile instead.
			if PlaceholderArt.decor(terrain_id).is_empty():
				_draw_terrain_mark(canvas, terrain_id, rect)
	for art: Texture2D in by_art:
		for tile: Array in by_art[art]:
			var rect: Rect2 = tile[0]
			var region: Rect2 = tile[1]
			canvas.draw_texture_rect_region(art, rect, region)


## The names of the landmarks ([MapLandmark]) shown, floating faintly just above each, free to reach over the
## tiles and decorations around it.
func _draw_landmark_names() -> void:
	if Game.core == null or world_index >= Game.core.state.worlds.size():
		return
	var map: WorldMap = Game.core.state.worlds[world_index]
	for landmark: MapLandmark in MapLandmark.of_map(Game.content, map, world_index, MapLandmark.site_cells(Game.content, Game.core.state, world_index)).values():
		var terrain: TerrainDef = Game.content.get_terrain(map.terrain_at(landmark.cell))
		var grown: float = terrain.decor_scale if terrain != null else 1.3
		var stands: Vector2 = (Vector2(landmark.cell) + Vector2(0.5, 1.0)) * TILE
		var top: Vector2 = DecorLayer.top_of(landmark.art, stands, grown)
		var width: float = NAME_WIDTH
		var spot: Vector2 = Vector2(top.x - width * 0.5, top.y - NAME_GAP)
		_names.draw_string_outline(_landmark_font(), spot, landmark.name, HORIZONTAL_ALIGNMENT_CENTER, width, NAME_SIZE, NAME_OUTLINE,
			NAME_SHADE)
		_names.draw_string(_landmark_font(), spot, landmark.name, HORIZONTAL_ALIGNMENT_CENTER, width, NAME_SIZE, NAME_COLOR)


## The tile grid, over the ground and its soft edges, under the trees.
## Draws the grid of the world shown again, in pieces ([MapChunks]).
func _refresh_grid() -> void:
	MapChunks.clear(_grid)
	if Game.core == null or world_index >= Game.core.state.worlds.size():
		return
	var map: WorldMap = Game.core.state.worlds[world_index]
	var sky: bool = _has_open_sky(map)
	MapChunks.fill(_grid, Vector2i(map.width, map.height), func(canvas: CanvasItem, part: Rect2i) -> void:
		_draw_grid(canvas, map, sky, part))


func _draw_grid(canvas: CanvasItem, map: WorldMap, sky: bool, part: Rect2i) -> void:
	if sky:
		# Over open sky the grid would seem to lie on the world below: only the edges of tiles one can stand on.
		for y: int in range(part.position.y, part.end.y):
			for x: int in range(part.position.x, part.end.x):
				if _open_sky(map, Vector2i(x, y)):
					continue
				var corner: Vector2 = Vector2(x, y) * TILE
				canvas.draw_line(corner, corner + Vector2(TILE, 0), GRID_COLOR, 1.0)
				canvas.draw_line(corner, corner + Vector2(0, TILE), GRID_COLOR, 1.0)
				if x == map.width - 1 or _open_sky(map, Vector2i(x + 1, y)):
					canvas.draw_line(corner + Vector2(TILE, 0), corner + Vector2(TILE, TILE), GRID_COLOR, 1.0)
				if y == map.height - 1 or _open_sky(map, Vector2i(x, y + 1)):
					canvas.draw_line(corner + Vector2(0, TILE), corner + Vector2(TILE, TILE), GRID_COLOR, 1.0)
		return
	var top: float = part.position.y * TILE
	var bottom: float = part.end.y * TILE
	var left: float = part.position.x * TILE
	var right: float = part.end.x * TILE
	for x: int in range(part.position.x, part.end.x + 1):
		canvas.draw_line(Vector2(x * TILE, top), Vector2(x * TILE, bottom), GRID_COLOR, 1.0)
	for y: int in range(part.position.y, part.end.y + 1):
		canvas.draw_line(Vector2(left, y * TILE), Vector2(right, y * TILE), GRID_COLOR, 1.0)


## Whether [param cell] is open sky: see-through and not walkable (the world below shows there).
func _open_sky(map: WorldMap, cell: Vector2i) -> bool:
	var terrain: TerrainDef = Game.content.get_terrain(map.terrain_at(cell))
	return terrain != null and terrain.see_through and not terrain.passable


func _has_open_sky(map: WorldMap) -> bool:
	var def: WorldDef = Game.content.get_world(map.def_id)
	return def != null and not def.below.is_empty()


## Small marks so terrain reads at a glance even in placeholder colours.
func _draw_terrain_mark(canvas: CanvasItem, terrain_id: String, rect: Rect2) -> void:
	canvas.draw_set_transform(rect.get_center(), 0.0, Vector2(MARK_SCALE, MARK_SCALE))
	var center: Vector2 = Vector2.ZERO
	var shade: Color = Color(0, 0, 0, 0.22)
	match terrain_id:
		"forest":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -9), center + Vector2(7, 6), center + Vector2(-7, 6)]), shade)
		"hills":
			canvas.draw_arc(center + Vector2(0, 6), 9, PI, TAU, 10, shade, 2.0)
		"mountains":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -11), center + Vector2(11, 9), center + Vector2(-11, 9)]), shade)
		"swamp":
			canvas.draw_line(center + Vector2(-8, 2), center + Vector2(8, 2), shade, 2.0)
			canvas.draw_line(center + Vector2(-5, 7), center + Vector2(5, 7), shade, 2.0)
		"sea":
			canvas.draw_arc(center + Vector2(-4, 0), 4, PI, TAU, 6, Color(1, 1, 1, 0.15), 1.5)
			canvas.draw_arc(center + Vector2(4, 0), 4, PI, TAU, 6, Color(1, 1, 1, 0.15), 1.5)
		"cavern":
			canvas.draw_circle(center + Vector2(-6, 4), 1.5, shade)
			canvas.draw_circle(center + Vector2(5, -3), 1.5, shade)
		"fungal_grove":
			canvas.draw_line(center + Vector2(0, 0), center + Vector2(0, 8), shade, 2.0)
			canvas.draw_arc(center + Vector2(0, 1), 7, PI, TAU, 10, shade, 3.0)
		"crags":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-5, -8), center + Vector2(2, 8), center + Vector2(-11, 8)]), shade)
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(6, -4), center + Vector2(12, 8), center + Vector2(0, 8)]), shade)
		"deep_rock":
			canvas.draw_line(center + Vector2(-9, -9), center + Vector2(9, 9), Color(1, 1, 1, 0.05), 1.0)
			canvas.draw_line(center + Vector2(-9, 0), center + Vector2(0, 9), Color(1, 1, 1, 0.05), 1.0)
	canvas.draw_set_transform(Vector2.ZERO)


## A site fills its tile (inset by [constant INSET]) with its art, or a plaque in its colour with its letter;
## an owned site has a border in its owner's colour.
func _draw_site(site: SiteState) -> void:
	var rect: Rect2 = _inner(site.pos.cell)
	var def: SiteDef = Game.content.get_site(site.def_id)
	var landmark: Texture2D = PlaceholderArt.texture("decor", def.landmark) if def != null and not def.landmark.is_empty() else null
	if landmark != null:
		_draw_landmark_site(site, def, landmark)
	else:
		_draw_site_face(site.def_id, rect, 1.0)
		var border: Color = owner_color(site.owner) if site.owner >= 0 else Color(0, 0, 0, 0.45)
		_canvas.draw_rect(rect, border, false, 4.0 if site.owner >= 0 else 1.5)
	if site.id == selected_site and not _army_on(site.pos):
		_draw_brackets(site.pos.cell)


## A site drawn as a landmark ([member SiteDef.landmark]): its picture standing on the tile, grown, with its
## name floating above it like a landmark's. On a cloud only its top shows, rising out of a wreath of cloud
## (Skyreach Peak's summit in the Cloud Realm).
func _draw_landmark_site(site: SiteState, def: SiteDef, art: Texture2D) -> void:
	var stands: Vector2 = (Vector2(site.pos.cell) + Vector2(0.5, 0.95)) * TILE
	var rect: Rect2 = DecorLayer.rect_of(art, stands, def.landmark_scale)
	var top: Vector2 = DecorLayer.top_of(art, stands, def.landmark_scale)
	var terrain: TerrainDef = Game.content.get_terrain(Game.core.state.worlds[site.pos.world].terrain_at(site.pos.cell))
	if terrain != null and terrain.cloud > 0.0:
		# The top part of the picture, its cut sunk into the cloud just below the tile's middle.
		var top_share: float = MapLandmark.top_share(art)
		var cut_share: float = top_share + (1.0 - top_share) * SUMMIT_SHOWN
		var cut_y: float = (float(site.pos.cell.y) + 0.62) * TILE
		var shift: float = cut_y - (rect.position.y + rect.size.y * cut_share)
		var shown: Rect2 = Rect2(rect.position + Vector2(0, shift), Vector2(rect.size.x, rect.size.y * cut_share))
		_canvas.draw_texture_rect_region(art, shown, Rect2(Vector2.ZERO, Vector2(art.get_width(), art.get_height() * cut_share)))
		_draw_cloud_wreath(site.pos.cell, Vector2(stands.x, cut_y), rect.size.x * 0.42)
		top.y += shift
	else:
		_canvas.draw_texture_rect(art, rect, false)
	if site.owner >= 0:
		_canvas.draw_rect(_inner(site.pos.cell), owner_color(site.owner), false, 3.0)
	var spot: Vector2 = Vector2(top.x - NAME_WIDTH * 0.5, top.y - NAME_GAP)
	_canvas.draw_string_outline(_landmark_font(), spot, def.name, HORIZONTAL_ALIGNMENT_CENTER, NAME_WIDTH, NAME_SIZE + 2,
		NAME_OUTLINE, NAME_SHADE)
	_canvas.draw_string(_landmark_font(), spot, def.name, HORIZONTAL_ALIGNMENT_CENTER, NAME_WIDTH, NAME_SIZE + 2, NAME_COLOR)


## Soft puffs of cloud along a line [param width] wide at [param center], hiding where a summit's picture is
## cut; placed by the tile, so they stay put.
func _draw_cloud_wreath(cell: Vector2i, center: Vector2, width: float) -> void:
	if _puff == null:
		var fade: Gradient = Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 1, 1, 0))
		fade.add_point(0.55, Color(1, 1, 1, 0.9))
		_puff = GradientTexture2D.new()
		_puff.gradient = fade
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.width = 64
		_puff.height = 64
	for i: int in WREATH_PUFFS:
		var roll: int = hash([cell, i, "puff"]) & 0x7fffffff
		var along: float = (float(i) / (WREATH_PUFFS - 1) - 0.5) * width * 2.0
		var size: float = TILE * (0.55 + float(roll % 100) / 100.0 * 0.35) * (1.0 - absf(along) / (width * 2.6))
		var lift: float = (float((roll >> 8) % 100) / 100.0 - 0.5) * TILE * 0.16 + absf(along) * 0.12
		var spot: Vector2 = center + Vector2(along, lift)
		# A faint blue-grey underside first, then the bright puff a little above it.
		var puff: Vector2 = Vector2(size, size * 0.75)
		_canvas.draw_texture_rect(_puff, Rect2(spot - puff * 0.5 + Vector2(0, size * 0.1), puff * 0.9), false,
			Color(0.78, 0.83, 0.92, 0.35))
		_canvas.draw_texture_rect(_puff, Rect2(spot - puff * 0.5, puff), false)


## The mark of a way to another world, in the tile's top left corner, with the number of the world it leads
## to beside it: a framed square with a four-pointed star (or assets/ui/portal.png).
func _draw_portal_mark(site: SiteState) -> void:
	var box: Rect2 = Rect2(Vector2(site.pos.cell * TILE) + Vector2(3, 3), Vector2(PORTAL_MARK, PORTAL_MARK))
	var art: Texture2D = PlaceholderArt.texture("ui", "portal")
	if art != null:
		_canvas.draw_texture_rect(art, box, false)
	else:
		_canvas.draw_rect(box, PORTAL_FILL)
		_canvas.draw_rect(box, PORTAL_FRAME, false, 1.5)
		var center: Vector2 = box.get_center()
		_canvas.draw_circle(center, PORTAL_MARK * 0.32, Color(GATE_COLOR, 0.45))
		var star: PackedVector2Array = PackedVector2Array()
		for point: int in 8:
			var reach: float = PORTAL_MARK * (0.42 if point % 2 == 0 else 0.11)
			star.append(center + Vector2.from_angle(point * TAU / 8.0 - PI / 2.0) * reach)
		_canvas.draw_colored_polygon(star, PORTAL_STAR)
	var number: Vector2 = box.position + Vector2(PORTAL_MARK + 3, PORTAL_MARK - 4)
	_canvas.draw_string_outline(ThemeDB.fallback_font, number, str(site.link.world + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4,
		Color(0.1, 0.05, 0.2, 0.85))
	_canvas.draw_string(ThemeDB.fallback_font, number, str(site.link.world + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PORTAL_STAR)


## The serif font of landmark names.
func _landmark_font() -> SystemFont:
	if _name_font == null:
		_name_font = SystemFont.new()
		_name_font.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "Times New Roman", "serif"])
		_name_font.font_italic = true
	return _name_font


## The site's art in [param rect], or its placeholder plaque, at [param alpha].
func _draw_site_face(def_id: String, rect: Rect2, alpha: float) -> void:
	var def: SiteDef = Game.content.get_site(def_id)
	var art: Texture2D = PlaceholderArt.texture("sites", def_id)
	if art != null:
		_canvas.draw_texture_rect(art, rect, false, Color(1, 1, 1, alpha))
		return
	var plaque: Color = (def.color if def != null else Color.WHITE).darkened(0.1)
	_canvas.draw_rect(rect, Color(plaque, alpha))
	var symbol: String = def.symbol if def != null else "?"
	_canvas.draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, rect.size.y * 0.68), symbol, HORIZONTAL_ALIGNMENT_CENTER,
		rect.size.x, int(rect.size.y * 0.5), Color(0, 0, 0, 0.55 * alpha))


## The tile [param cell] less [constant INSET] on every side: where a site or an army card is drawn.
func _inner(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)).grow(-INSET)


func _army_on(pos: WorldPos) -> bool:
	return not Game.core.state.armies_at(pos).is_empty()


## Corner brackets around tile [param cell]: the selection.
func _draw_brackets(cell: Vector2i) -> void:
	_draw_brackets_around(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)))


## Corner brackets around the tile-sized [param tile] (which may sit between tiles while a card slides).
func _draw_brackets_around(tile: Rect2) -> void:
	var rect: Rect2 = tile.grow(1)
	var arm: float = TILE * 0.28
	var width: float = 4.0
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at: Vector2 = rect.position + rect.size * corner
		var out_x: float = -1.0 if corner.x == 0 else 1.0
		var out_y: float = -1.0 if corner.y == 0 else 1.0
		_canvas.draw_line(at, at - Vector2(out_x * arm, 0), BRACKET_COLOR, width)
		_canvas.draw_line(at, at - Vector2(0, out_y * arm), BRACKET_COLOR, width)


## Where the selected armies can go together (each tile must be in every one's reach).
func _draw_reach() -> void:
	if _reach == null:
		return
	for place: Vector3i in _reach.costs:
		if place != _reach.start and place.z == world_index and _reach.can_reach(place) and _can_go(place):
			draw_rect(Rect2(Vector2(place.x, place.y) * TILE, Vector2(TILE, TILE)), REACH_COLOR)
	for place: Vector3i in _reach.attack_from:
		if place.z == world_index and _can_go(place):
			draw_rect(Rect2(Vector2(place.x, place.y) * TILE, Vector2(TILE, TILE)).grow(-2), ATTACK_COLOR, false, 3.0)


## The route to the hovered tile. Only the stretches on this world are drawn; a ring marks where the route
## comes out of a gate.
func _draw_path() -> void:
	var target: Vector3i = Vector3i(_hover.x, _hover.y, world_index)
	if _reach == null or target == _reach.start or not _can_go(target):
		return
	var attacking: bool = _reach.can_attack(target)
	var color: Color = ATTACK_COLOR if attacking else PATH_COLOR
	var route: Array[Vector3i] = [_reach.start]
	route.append_array(_reach.path_to(target))
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in route.size():
		var step: Vector3i = route[index]
		if step.z != world_index:
			if points.size() > 1:
				draw_polyline(points, color, 3.0, true)
			points.clear()
			continue
		var at: Vector2 = cell_center(Vector2i(step.x, step.y))
		if index > 0 and route[index - 1].z != world_index:
			draw_arc(at, 18.0, 0, TAU, 28, GATE_COLOR, 3.5, true)
		points.append(at)
	if points.size() > 1:
		draw_polyline(points, color, 3.0, true)
	var end: Vector2 = cell_center(_hover)
	if attacking:
		# Crossed swords: the move ends in a battle.
		draw_line(end + Vector2(-14, -14), end + Vector2(14, 14), color, 4.0)
		draw_line(end + Vector2(14, -14), end + Vector2(-14, 14), color, 4.0)
	draw_circle(end + Vector2(0, -22), 12.0, Color(0, 0, 0, 0.7))
	draw_string(ThemeDB.fallback_font, end + Vector2(-12, -16), str(_reach.cost_to(target)), HORIZONTAL_ALIGNMENT_CENTER, 24, 17, color)


func _selected_among(armies: Array[ArmyState]) -> bool:
	var chosen: Array[int] = selected_armies()
	for army: ArmyState in armies:
		if chosen.has(army.id):
			return true
	return false


## Troops without a commander in [param loose] on a tile ([param card] is its inner square): no card, just one
## of them standing there, the most common kind, with a shadow at its feet and a small count when there are
## several. [param selected] adds the corner brackets.
func _draw_loose(loose: Array[ArmyState], card: Rect2, selected: bool) -> void:
	var counts: Dictionary[String, int] = {}
	var total: int = 0
	for army: ArmyState in loose:
		for unit: UnitState in army.units:
			counts[unit.def_id] = counts.get(unit.def_id, 0) + 1
			total += 1
	var most: String = ""
	for def_id: String in counts:
		if most.is_empty() or counts[def_id] > counts[most] or (counts[def_id] == counts[most] and def_id < most):
			most = def_id
	var feet: Vector2 = Vector2(card.get_center().x, card.end.y - 3.0)
	_canvas.draw_set_transform(feet, 0.0, Vector2(1.0, 0.3))
	_canvas.draw_circle(Vector2.ZERO, card.size.x * 0.22, Color(0, 0, 0, 0.35))
	_canvas.draw_set_transform(Vector2.ZERO)
	var def: UnitDef = Game.content.get_unit(most)
	var art: CanvasTexture = PlaceholderArt.smooth_texture("units", most)
	if art != null:
		PlaceholderArt.draw_in_card(_canvas, art, card, 1, def.draw_size / 100.0 if def != null else 1.0)
	elif def != null:
		var color: Color = owner_color(loose[0].owner)
		var radius: float = card.size.x * 0.2
		var center: Vector2 = Vector2(feet.x, feet.y - radius - 2.0)
		_canvas.draw_circle(center, radius, color)
		_canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-radius, radius * 0.45), def.symbol, HORIZONTAL_ALIGNMENT_CENTER,
			radius * 2.0, int(radius * 1.2), color.darkened(0.75))
	if selected:
		_draw_brackets_around(card.grow(INSET))
	if total > 1:
		var badge: Vector2 = card.end - Vector2(7, 7)
		_canvas.draw_circle(badge, 7.5, Color(0.1, 0.1, 0.12, 0.75))
		_canvas.draw_string(ThemeDB.fallback_font, badge + Vector2(-12, 4), str(mini(total, 99)), HORIZONTAL_ALIGNMENT_CENTER, 24, 11,
			Color.WHITE)


## [param army]'s card in [param card]; [param behind] more armies on the tile show as card edges behind it.
func _draw_army(army: ArmyState, card: Rect2, behind: int = 0) -> void:
	var color: Color = owner_color(army.owner)
	for layer: int in range(mini(behind, 2), 0, -1):
		var back: Rect2 = Rect2(card.position + Vector2(layer * 5.0, -layer * 5.0), card.size)
		_canvas.draw_rect(back, color.darkened(0.35))
		_canvas.draw_rect(back, Color(0, 0, 0, 0.85), false, 1.5)
	# The card: the owner's colour, with the place the army stands on faintly behind it.
	if behind > 0:
		_canvas.draw_rect(card.grow(1.0), Color(0, 0, 0, 0.85), false, 1.5)
	_canvas.draw_rect(card, color.darkened(0.45))
	var site: SiteState = _site_cells[shown_pos(army).cell] if not _slides.has(army.id) and _site_cells.has(shown_pos(army).cell) else null
	if site != null:
		_draw_site_face(site.def_id, card, 0.3)
	_canvas.draw_rect(card, Color(color, 0.35))
	var leader: UnitState = army.commander()
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	var art: CanvasTexture = PlaceholderArt.smooth_texture("units", leader.def_id) if leader != null else null
	if art != null:
		# Every sprite is card-sized on the map, large beings included; draw_size fine-tunes it per unit.
		PlaceholderArt.draw_in_card(_canvas, art, card, 1, def.draw_size / 100.0 if def != null else 1.0)
	else:
		var radius: float = card.size.x * 0.34
		var center: Vector2 = card.get_center()
		_canvas.draw_circle(center, radius, color)
		_canvas.draw_circle(center, radius, color.darkened(0.6), false, 2.0)
		var symbol: String = def.symbol if def != null else "?"
		_canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-radius, radius * 0.45), symbol, HORIZONTAL_ALIGNMENT_CENTER,
			radius * 2.0, int(radius * 1.2), color.darkened(0.75))
	# A bevelled frame: light above and left, dark below and right, in the owner's colour.
	var light: Color = color.lightened(0.35)
	var dark: Color = color.darkened(0.6)
	_canvas.draw_line(card.position, Vector2(card.end.x, card.position.y), light, 2.0)
	_canvas.draw_line(card.position, Vector2(card.position.x, card.end.y), light, 2.0)
	_canvas.draw_line(Vector2(card.position.x, card.end.y), card.end, dark, 2.0)
	_canvas.draw_line(Vector2(card.end.x, card.position.y), card.end, dark, 2.0)
	if selected_armies().has(army.id):
		_draw_brackets_around(card.grow(INSET))
	# Unit count badge.
	var badge: Vector2 = card.end - Vector2(9, 9)
	_canvas.draw_circle(badge, 9.5, Color(0.1, 0.1, 0.12, 0.9))
	var count: String = str(army.units.size()) if army.units.size() < 100 else "99+"
	_canvas.draw_string(ThemeDB.fallback_font, badge + Vector2(-12, 5), count, HORIZONTAL_ALIGNMENT_CENTER, 24, 13, Color.WHITE)


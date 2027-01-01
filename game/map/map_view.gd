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
## Controls: right click selects your army; on a selected army it opens its troops on the battlefield ([signal
## troops_requested]); Shift+click adds your armies on a tile to the selection (they move together, see
## [GroupMoveCommand]). With an army selected, left click on a tile draws its way there ([Route]) and a second click
## on the same tile sends it off ([method advance]), as far as it gets this month: every army keeps its way until it
## arrives. Right click on troops that are not yours shows them on the battlefield ([signal onlook_requested]). Right click on the
## ground drops the way, once more the selection.
##
## Responsible for: terrain, sites, gates, armies (players' and neutral), the selected army's reachable tiles
## and the path or attack preview; selecting armies and sites and sending [MoveCommand]s through the Game
## autoload. Reach and paths span worlds: switch to another world ([method show_world]) and the tiles the
## selected army can reach there through gates light up.
## In the fog of war ([Sight], [FogLayer]) only what the current player knows is drawn.
## Must never: change the game state itself. It reads [member GameCore.state] and submits commands.

## The selected army changed (-1 = none).
signal selection_changed(army_id: int)
## The selected site changed (-1 = none). Set when clicking a tile with one of the player's sites.
signal site_selected(site_id: int)
## Another tile is focused ([member focused]), or none.
signal focus_changed
## The player asked for everything about a tile.
signal tile_requested(pos: WorldPos)
## The mouse moved to another tile (may be outside the map).
signal hover_changed(cell: Vector2i)
## Another world is shown.
signal world_changed(world: int)
## The light map of the world shown changed ([method light_map]).
signal light_changed
## The camera should look at [param point] (map pixels), e.g. after [method go_to].
signal look_requested(point: Vector2)
## The way planned for a selected army was set, dropped or changed.
signal routes_changed
## Choosing where a building goes began or ended ([member placing]).
signal placing_changed
## The player asked to see the troops of [param army_id] and of your other armies with it.
signal troops_requested(army_id: int)
## The player asked to look at the troops on [param pos] that are not theirs ([Onlook]).
signal onlook_requested(pos: WorldPos)

const TILE: int = PlaceholderArt.MAP_TILE

## Space between a tile's edge and its army card or site, in pixels: the card and the site are 56 px.
const INSET: float = PlaceholderArt.MAP_INSET
## Line drawings (terrain marks, path ends) were laid out for 32 px tiles; this scales them.
const BRACKET_COLOR: Color = Color(1, 0.82, 0.3)
## How long the building under the mouse takes to blink once, in seconds.
const GHOST_SECONDS: float = 1.1
## Landmarks' names: faint parchment letters with a soft dark edge, this far above the top of the landmark.
const NAME_COLOR: Color = Color(1.0, 0.94, 0.78, 0.78)
const NAME_SHADE: Color = Color(0.1, 0.07, 0.04, 0.45)
const NAME_SIZE: int = 15
const NAME_OUTLINE: int = 4
const NAME_GAP: float = 4.0
const NAME_WIDTH: float = 240.0
const REACH_COLOR: Color = Color(1, 1, 1, 0.22)
## A planned way: what is walked this month, and in later ones.
const NOW_COLOR: Color = Color(0.62, 1.0, 0.5)
const LATER_COLOR: Color = Color(1.0, 0.76, 0.32)
## The borders of the land whose control a site strengthens, and of what it sees.
const CONTROL_REACH: Color = Color(0.86, 0.6, 1.0, 0.45)
const SIGHT_REACH: Color = Color(1.0, 1.0, 1.0, 0.45)
## The grounds the boats of a dock fish.
const FISHED: Color = Color(1.0, 0.92, 0.62, 0.9)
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
## The loading screen still hides the map ([LoadingScreen]): then no frame waits for what other threads are working out.
var _covered: bool = false
## The worlds whose terrain changed and whose art does not know it yet.
var _drifted: Array[int] = []
## Set before the view enters the tree: it only draws the terrain of world [member world_index] (ground, water,
## soft edges, trees), as the world seen far below another one; no sites, armies or input.
## Set by the debug panel: the next left click on the map picks that tile for it (called with a [WorldPos])
## instead of doing anything else; a right click cancels.
var picking: Callable = Callable()
## Which tiles of the world shown can be picked then: they light up; none light up when it is empty ([method pick_among]).
var _pickable: Dictionary[Vector2i, int] = {}
## The lead selected army (the one whose details are shown), or -1.
var selected_army: int = -1
## Further selected armies, moving together with the lead one.
var group: Array[int] = []
var selected_site: int = -1
## The tile last left-clicked: the status bar stays on it until a right click. Null: it follows the mouse.
var focused: WorldPos = null
var _hover: Vector2i = Vector2i(-1, -1)
## The site on each tile of the world shown, filled while the map draws (army cards show the site behind them).
var _site_cells: Dictionary[Vector2i, SiteState] = {}
## The tiles the sites and army cards were last drawn for: the view and [constant VIEW_MARGIN] around it. Big maps
## hold thousands of sites and armies; only those near the view are drawn, again when the view leaves this.
var _drawn: Rect2i = Rect2i()
## Tiles drawn past the edge of the view each way.
const VIEW_MARGIN: int = 8
## The same while the map stands still for the month's end, for the camera may still move ([method draw_farther]).
const FAR_MARGIN: int = 24
## Microseconds a frame may spend making the worlds' art ([method _build_worlds]): when the view lacks some, and
## otherwise (the rest of the world shown, then the other worlds, in the background).
const FRONT_BUDGET_USEC: int = 12000
const BUILD_BUDGET_USEC: int = 3000
## The lead army's reach (null: it cannot move), and that of every selected army that can move, by army id.
var _reach: Pathfinder.Reach
var _reaches: Dictionary[int, Pathfinder.Reach] = {}
## Choosing where a building goes ([method start_placing]): the builder (army id, -1: not now), the building, and the tiles where it can
## stand.
var placing: int = -1
var _placed: SiteDef = null
## For each tile where it can stand, how many percent it would make there ([Yields]); 0 for a building the ground does not matter to.
var _places: Dictionary[Vector2i, int] = {}
## The ways of the selected armies there, worked out when first asked for ([method route_of]).
var _routes: Dictionary[int, Route] = {}
## The ways [method plan] found and orders now: only the orders change by that, so they need not be looked for again to be drawn.
var _just_found: Dictionary[int, Route] = {}
## Drawn above everything and redrawn every frame: the blinking and the flash after [method go_to].
var _overlay: Node2D
## The building chosen under the mouse while its place is picked: on its own, as it blinks.
var _ghost: Node2D
## Drawn behind everything else, in this order: the terrain; moving water ([WaterLayer]); its soft edges ([BlendLayer]); the tile grid; the
## trees and hills on it ([DecorLayer]). Sites, paths and army cards are drawn over them all.
## Every world's map as drawn, made once and kept ([WorldArt]), by world index; children of [member _worlds].
var _arts: Dictionary[int, WorldArt] = {}
var _worlds: Node2D
## The world seen far below the one shown (-1: none).
var _below_index: int = -1
## Average microseconds a piece of the map takes to draw ([MapChunks]), measured, and pieces started this frame.
var _piece_cost: float = 3000.0
var _started_last: int = 0
var _grid_on: bool = true
var _wind_on: bool = true
var _water_on: bool = true
## Worlds whose clouds drifted: their new clouds fade in when made.
var _cloud_fades: Dictionary[int, bool] = {}
## Landmarks' names, over the trees and mountains, under sites and army cards.
## The sites (under the reach and paths MapView draws itself) and the army cards (over them).
var _sites: Node2D
var _armies: Node2D
## The chests, over the armies.
var _chests: ChestMarks
var _crosses: TreasureMarks
## What the bands know and want, a cheat (hidden unless the debug panel shows it).
var minds: MindsLayer
## Where the drawing functions of sites and army cards draw: the layer being drawn.
var _canvas: CanvasItem
var _name_font: SystemFont
## The soft round puff of the cloud wreath around a summit (made once).
var _puff: GradientTexture2D
## The world below the one shown, seen through its open sky ([member WorldDef.below]), and the clouds over it.
var _clouds: CloudLayer
## The currents of a world beneath the sea, on its floor.
var _currents: CurrentLayer
var _signs: SeaSigns
## The fog of war over the land and the sites.
var fog: FogLayer
## The regions' borders, names and control, under the fog.
var regions: RegionLayer
var _time: float = 0.0
var _flash_pos: WorldPos = null
var _flash_left: float = 0.0
## Cards sliding along their path: army id -> {"world", "points" (tile centres), "time", "length"}.
var _slides: Dictionary[int, Dictionary] = {}


func _ready() -> void:
	Game.game_started.connect(_on_game_started)
	Game.events_happened.connect(_on_events)
	# Drawn behind the sites and armies: the world below (z -2), its clouds (z -1), the world shown.
	_worlds = Node2D.new()
	_worlds.show_behind_parent = true
	add_child(_worlds)
	_clouds = CloudLayer.new()
	_clouds.show_behind_parent = true
	_clouds.z_index = -1
	_clouds.visible = false
	add_child(_clouds)
	regions = RegionLayer.new()
	regions.show_behind_parent = true
	add_child(regions)
	_currents = CurrentLayer.new()
	_currents.show_behind_parent = true
	add_child(_currents)
	_signs = SeaSigns.new()
	_signs.show_behind_parent = true
	add_child(_signs)
	_sites = Node2D.new()
	_sites.show_behind_parent = true
	add_child(_sites)
	_sites.draw.connect(_draw_sites)
	add_child(regions.over)
	fog = FogLayer.new()
	fog.show_behind_parent = true
	add_child(fog)
	_armies = Node2D.new()
	add_child(_armies)
	_armies.draw.connect(_draw_armies)
	_crosses = TreasureMarks.new()
	add_child(_crosses)
	_chests = ChestMarks.new()
	add_child(_chests)
	minds = MindsLayer.new()
	minds.visible = false
	add_child(minds)
	add_child(regions.badges)
	_ghost = Node2D.new()
	_ghost.z_index = 1
	add_child(_ghost)
	_ghost.draw.connect(_draw_ghost)
	_overlay = Node2D.new()
	_overlay.z_index = 1
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)


func _process(delta: float) -> void:
	_time += delta
	if not _drifted.is_empty():
		# One a frame: working out a big world anew takes a while.
		_arts[_drifted.pop_front()].terrain_changed(Game.core.state)
	if Game.core != null:
		_build_worlds()
	if Game.core != null and not _drawn.encloses(_view_tiles()):
		_redraw()
	_flash_left = maxf(_flash_left - delta, 0.0)
	if selected_army != -1 or _flash_left > 0.0:
		_overlay.queue_redraw()
	_ghost.visible = placing >= 0
	if _ghost.visible:
		_ghost.queue_redraw()
	if not _slides.is_empty():
		for army_id: int in _slides.keys():
			var slide: Dictionary = _slides[army_id]
			slide["time"] = DictRead.get_float(slide, "time") + delta
			if DictRead.get_float(slide, "time") >= DictRead.get_float(slide, "length"):
				_slides.erase(army_id)
		# Only the cards move: the sites under them stay as they are.
		_armies.queue_redraw()
		_overlay.queue_redraw()


## Whether armies are walking on the screen now.
func is_moving() -> bool:
	return not _slides.is_empty()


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
	_wind_on = wind
	_water_on = water
	for art: WorldArt in _arts.values():
		art.set_wind(wind)
		art.show_water(water)


## Makes every world's art again, for art read anew (debug panel).
func refresh_art() -> void:
	TerrainGround.forget()
	DecorLayer.forget()
	PlaceholderTile.forget()
	_make_worlds()


## Shows or hides the tile grid (debug panel).
func show_grid(on: bool) -> void:
	_grid_on = on
	for art: WorldArt in _arts.values():
		art.show_grid(on)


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
	if placing >= 0:
		_find_places()
	_hover = Vector2i(-1, -1)
	_show_art()
	world_changed.emit(world_index)
	_redraw()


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
		if def != null and def.inside:
			visible_world = state.leviathan != null and state.leviathan.owner == player.id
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
		_overlay.queue_redraw()
		site_selected.emit(selected_site)
	_redraw()


## Keeps the status bar on [param pos] ([member focused]); null: on the tile under the mouse again.
func focus(pos: WorldPos) -> void:
	if pos == focused or (pos != null and focused != null and pos.equals(focused)):
		return
	focused = pos.duplicate_pos() if pos != null else null
	_overlay.queue_redraw()
	focus_changed.emit()


## Goes to the selected army, wherever it is; without one to the nearest army or site of the player on this world, else to their home.
func find_own() -> void:
	var state: GameState = Game.core.state
	var army: ArmyState = state.get_army(selected_army)
	if army != null and army.owner == state.current().id:
		go_to(army.pos)
		return
	var camera: Camera2D = get_viewport().get_camera_2d()
	var here: Vector2i = Vector2i((to_local(camera.global_position) / TILE).floor()) if camera != null else Vector2i.ZERO
	var place: WorldPos = Bearings.nearest(Bearings.own_places(state, world_index), here)
	var home: SiteState = state.get_site(state.current().home_site)
	if place == null and home != null and home.owner == state.current().id:
		place = home.pos
	if place != null:
		go_to(place)


## Selects the current player's next army (in id order), wrapping around, and shows where it is.
func select_next_army() -> void:
	var own: Array[ArmyState] = Game.core.state.armies_of(Game.core.state.current().id)
	if own.is_empty():
		return
	var next_index: int = 0
	for i: int in own.size():
		if own[i].id == selected_army:
			next_index = (i + 1) % own.size()
	select_army(own[next_index].id)
	go_to(own[next_index].pos)


func _on_game_started() -> void:
	world_index = 0
	_covered = Game.loading
	stop_placing()
	focus(null)
	_make_worlds()
	world_changed.emit(world_index)
	_redraw()
	var own: Array[ArmyState] = Game.core.state.armies_of(Game.core.state.current().id)
	select_army(own[0].id if not own.is_empty() else -1)


func _on_events(events: Array[GameEvent]) -> void:
	_start_slides(events)
	if placing >= 0:
		_find_places()
	_show_fog(true)
	# Sites built or lost light the map differently: each world's light map is made again if so.
	var lit: Array[Array] = LightMap.glows_by_world(Game.content, Game.core.state)
	for index: int in _arts:
		_arts[index].refresh_light(lit[index])
	for event: GameEvent in events:
		var drifted: int = DictRead.get_int(event.data, "world", -1)
		if event.type == GameEvent.CLOUDS_DRIFTED and _arts.has(drifted):
			_cloud_fades[drifted] = true
		elif event.type != GameEvent.TERRAIN_CHANGED or not _arts.has(drifted):
			continue
		if not _drifted.has(drifted):
			_drifted.append(drifted)
	_signs.show_world(Game.content, Game.core.state, world_index)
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


## The selected armies that can be sent somewhere: led by a commander and not waiting to attack.
func movers() -> Array[int]:
	var able: Array[int] = []
	for army_id: int in selected_armies():
		var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
		if army != null and not army.leaderless() and army.attack_target == null:
			able.append(army_id)
	return able


func _refresh_reach() -> void:
	_reach = null
	_reaches.clear()
	_routes.clear()
	_routes.merge(_just_found)
	for army_id: int in movers():
		_reaches[army_id] = Game.core.reach_of(army_id)
	if _reaches.has(selected_army):
		_reach = _reaches[selected_army]


## Whether every one of [param armies] can get to [param place] this month, or, with [param fight], attack it.
func _can_go(place: Vector3i, armies: Array[int], fight: bool = true) -> bool:
	for army_id: int in armies:
		if not _reaches.has(army_id) or not (_reaches[army_id].can_reach(place) or (fight and _reaches[army_id].can_attack(place))):
			return false
	return not armies.is_empty()


## Where army [param army_id] goes by itself when the turn ends ([method Orders.goal_of]); null for nowhere.
func _goal_of(army_id: int) -> WorldPos:
	var army: ArmyState = Game.core.state.get_army(army_id)
	return Orders.goal_of(Game.content, Game.core.state, army) if army != null else null


## The way planned for the selected army [param army_id], or null.
func route_of(army_id: int) -> Route:
	var goal: WorldPos = _goal_of(army_id) if _reaches.has(army_id) else null
	if goal == null:
		return null
	if not _routes.has(army_id):
		_routes[army_id] = Route.find(Game.content, Game.core.state, Game.core.state.get_army(army_id), goal)
	return _routes[army_id]


## Whether a selected army has a way to go on ([method advance]), or a builder plans they wait with.
func has_route() -> bool:
	for army_id: int in movers():
		if Game.core.state.get_army(army_id).waits or route_of(army_id) != null:
			return true
	return false


## Plans the way of every selected army to [param here]. Nothing changes when one of them has no way there.
func plan(here: WorldPos) -> void:
	var armies: Array[int] = movers()
	var found: Dictionary[int, Route] = {}
	for army_id: int in armies:
		var army: ArmyState = Game.core.state.get_army(army_id)
		if army.pos.equals(here):
			continue
		var route: Route = Route.find(Game.content, Game.core.state, army, here)
		if route == null:
			Game.command_refused.emit(_no_way(army, here))
			return
		found[army_id] = route
	var me: int = Game.core.state.current().id
	_just_found = found
	for army_id: int in armies:
		Game.submit(PlanWayCommand.create(me, army_id, here if found.has(army_id) else null))
	_just_found.clear()
	_overlay.queue_redraw()
	routes_changed.emit()


## Why [param army] has no way to [param here].
func _no_way(army: ArmyState, here: WorldPos) -> String:
	if not Sight.explored(Game.core.state, army.owner, here):
		return Lang.t("That land is unexplored: a way there can only be planned within this month's movement.")
	var barred: String = MoveCommand.barred_from(Game.content, Game.core.state, army, here)
	return barred if not barred.is_empty() else Lang.t("No way there is known.")


## Drops the ways of the selected armies (a builder keeps their plans). Returns whether there were any.
func drop_routes() -> bool:
	var dropped: bool = false
	for army_id: int in selected_armies():
		var army: ArmyState = Game.core.state.get_army(army_id)
		if army != null and army.goal != null:
			dropped = true
			Game.submit(PlanWayCommand.create(army.owner, army_id, null))
	if dropped:
		_overlay.queue_redraw()
		routes_changed.emit()
	return dropped


## Sends the selected armies along their ways, as far as they get this month; those with the same target go together.
func advance() -> void:
	for army_id: int in movers():
		if Game.core.state.get_army(army_id).waits:
			_resume(army_id)
	var parties: Dictionary[Vector3i, Array] = {}
	for army_id: int in movers():
		if route_of(army_id) != null:
			var goal: Vector3i = route_of(army_id).target
			if not parties.has(goal):
				parties[goal] = []
			parties[goal].append(army_id)
	for goal: Vector3i in parties:
		var party: Array[int] = []
		party.assign(parties[goal])
		if _can_go(goal, party):
			_go_on(party, Pathfinder.pos_of(goal))
			continue
		# Not there this month: the farthest tile of the first one's way that all of them reach.
		var route: Route = route_of(party[0])
		var stop: int = route.steps.size() - 1 if route != null else -1
		while stop >= 0 and (route.months[stop] > 1 or route.steps[stop] == goal or not _can_go(route.steps[stop], party, false)):
			stop -= 1
		if stop >= 0:
			_go_on(party, Pathfinder.pos_of(route.steps[stop]))
		else:
			Game.command_refused.emit(Lang.t("Not enough movement left this month. The way stays planned for the next."))


## Sends [param party] on along its way; a builder on the way to a building goes on with that.
func _go_on(party: Array[int], here: WorldPos) -> void:
	var building: Array[int] = party.filter(func(army_id: int) -> bool:
		var army: ArmyState = Game.core.state.get_army(army_id)
		return army.goal == null and not army.works.is_empty())
	_send(party, here)
	for army_id: int in building:
		if Game.core.state.get_army(army_id) != null:
			_resume(army_id)


func _resume(army_id: int) -> void:
	Game.submit(PlanBuildingCommand.create(Game.core.state.current().id, army_id, "", WorldPos.new(), PlanBuildingCommand.RESUME))


# --- Planning buildings ---

## Builder [param army_id] is to put up [param building]: the tiles where it can stand light up, and a click on one plans it
## ([method place_building]). A right click or Esc ends it.
func start_placing(army_id: int, building: SiteDef) -> void:
	var army: ArmyState = Game.core.state.get_army(army_id)
	if army == null or building == null:
		return
	show_world(army.pos.world)
	placing = army_id
	_placed = building
	_find_places()
	placing_changed.emit()


## The next left click on the map calls [param then] with its tile; [param cells] light up until then.
func pick_among(cells: Dictionary[Vector2i, int], then: Callable) -> void:
	stop_placing()
	_pickable = cells
	picking = then
	_overlay.queue_redraw()


func stop_placing() -> void:
	if placing < 0:
		return
	placing = -1
	_placed = null
	_places.clear()
	_overlay.queue_redraw()
	placing_changed.emit()


func _find_places() -> void:
	_places.clear()
	var army: ArmyState = Game.core.state.get_army(placing)
	if army == null or army.owner != Game.core.state.current().id:
		stop_placing()
		return
	for cell: Vector2i in BuildCommand.places(Game.content, Game.core.state, army.owner, world_index, _placed):
		_places[cell] = Yields.percent(Game.content, Game.core.state, WorldPos.at(world_index, cell), _placed, army.owner) if Yields.matters(_placed) else 0
	for other: ArmyState in Game.core.state.armies_of(army.owner):
		for plan_there: BuildPlan in other.works:
			if plan_there.pos.world == world_index:
				_places.erase(plan_there.pos.cell)
	_overlay.queue_redraw()


## The building chosen, when it can stand on tile [param cell]; null when none is chosen or it cannot.
func offered_at(cell: Vector2i) -> SiteDef:
	return _placed if placing >= 0 and _places.has(cell) else null


## Red for ground that makes a building earn as little as it can, yellow for middling, green for the best.
static func ground_color(percent: int) -> Color:
	var least: int = Game.content.ground_least
	var good: float = clampf((percent - least) / maxf(8.0 * Game.content.ground_each, 1.0), 0.0, 1.0)
	var bad_one: Color = Color(0.95, 0.32, 0.25)
	var middling: Color = Color(1.0, 0.88, 0.3)
	return bad_one.lerp(middling, good * 2.0) if good < 0.5 else middling.lerp(Color(0.35, 1.0, 0.4), good * 2.0 - 1.0)


## Plans the building chosen at [param here], in place of the builder's other plans or ([param more]) after them, and goes on choosing;
## on one of their plans it drops that.
func place_building(here: WorldPos, more: bool) -> void:
	var army: ArmyState = Game.core.state.get_army(placing)
	if army == null or not Game.core.state.worlds[here.world].in_bounds(here.cell):
		return
	if PlanBuildingCommand.plan_at(army, here) >= 0:
		Game.submit(PlanBuildingCommand.create(army.owner, army.id, "", here, PlanBuildingCommand.REMOVE))
		return
	var done: bool = Game.submit(PlanBuildingCommand.create(army.owner, army.id, _placed.id, here, PlanBuildingCommand.ADD if more else PlanBuildingCommand.SET))
	if done and not more:
		stop_placing()


## Drops the plan of one of the player's builders on [param here]. Returns whether there was one.
func _drop_plan(here: WorldPos) -> bool:
	for army: ArmyState in Game.core.state.armies_of(Game.core.state.current().id):
		if PlanBuildingCommand.plan_at(army, here) >= 0:
			return Game.submit(PlanBuildingCommand.create(army.owner, army.id, "", here, PlanBuildingCommand.REMOVE))
	return false


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if placing >= 0 and key != null and key.pressed and key.physical_keycode == KEY_ESCAPE:
		stop_placing()
		get_viewport().set_input_as_handled()


## The buildings the player's builders are to put up, faint, each with its number in the builder's list.
func _draw_plans() -> void:
	for army: ArmyState in Game.core.state.armies_of(Game.core.state.current().id):
		for index: int in army.works.size():
			var plan_there: BuildPlan = army.works[index]
			if plan_there.pos.world != world_index or not _drawn.has_point(plan_there.pos.cell) or Game.core.state.site_at(plan_there.pos) != null:
				continue
			var rect: Rect2 = _inner(plan_there.pos.cell)
			_draw_site_face(plan_there.def_id, rect, 0.45)
			_canvas.draw_rect(rect, Color(1.0, 0.95, 0.75, 0.8), false, 2.0)
			if army.works.size() > 1:
				_canvas.draw_string_outline(ThemeDB.fallback_font, rect.position + Vector2(5, 19), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color(0, 0, 0, 0.8))
				_canvas.draw_string(ThemeDB.fallback_font, rect.position + Vector2(5, 19), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.95, 0.75))


## The tiles where the building chosen can stand, with how much it would make there, and its picture and reach under the mouse.
func _draw_placing() -> void:
	var view: Rect2i = _view_tiles().grow(1)
	for cell: Vector2i in _places:
		if view.has_point(cell) and cell != _hover:
			var tile: Rect2 = Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)).grow(-1.0)
			var color: Color = ground_color(_places[cell]) if _places[cell] > 0 else Color(0.45, 1.0, 0.45)
			_overlay.draw_rect(tile, Color(color, 0.28))
			_overlay.draw_rect(tile, Color(color, 0.75), false, 1.5)
			if _places[cell] > 0:
				_draw_percent(tile, _places[cell], color)
	if Game.core.state.worlds[world_index].in_bounds(_hover):
		_canvas = _overlay
		var rect: Rect2 = _inner(_hover)
		_overlay.draw_rect(rect, Color(0.55, 1.0, 0.5) if _places.has(_hover) else ATTACK_COLOR, false, 3.0)
		if _places.has(_hover):
			if _places[_hover] > 0:
				_draw_percent(rect, _places[_hover], ground_color(_places[_hover]))
			_draw_reaches(_hover, _placed.id, Game.content.regions.force_of(_placed.id))


## The building chosen on the tile under the mouse, blinking slightly so it is easy to see.
func _draw_ghost() -> void:
	if placing < 0 or _placed == null or Game.core == null or not Game.core.state.worlds[world_index].in_bounds(_hover):
		return
	_canvas = _ghost
	_draw_site_face(_placed.id, _inner(_hover), ghost_alpha(_places.has(_hover), _time))
	_canvas = self


## How solid the building under the mouse is at [param time] (seconds): it swells from its faintest, which is what it was without
## blinking, and back, about once a second. [param fits]: it can stand there.
static func ghost_alpha(fits: bool, time: float) -> float:
	var swell: float = 0.5 - 0.5 * cos(time * TAU / GHOST_SECONDS)
	return lerpf(0.8, 1.0, swell) if fits else lerpf(0.35, 0.7, swell)


## "120%" in the middle of [param tile], larger when the map is zoomed out.
func _draw_percent(tile: Rect2, percent: int, color: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	var font_size: int = roundi(17 * _zoomed_out(1.4))
	var text: String = "%d%%" % percent
	var at: Vector2 = Vector2(tile.position.x, tile.get_center().y + font_size * 0.36)
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, tile.size.x, font_size, 6, Color(0, 0, 0, 0.85))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, tile.size.x, font_size, color.lerp(Color.WHITE, 0.35))


## The site whose reach the map shows ([method _draw_reaches]): on the tile the status bar stays on, else the selected site. The player's
## home, where armies often stand, only when its tile was clicked, not when just an army in it is selected.
func reaching_site() -> SiteState:
	var state: GameState = Game.core.state
	var site: SiteState = state.site_at(focused) if focused != null else state.get_site(selected_site)
	if site == null or site.pos.world != world_index or site.building > 0 or not _knows_site(site.pos):
		return null
	if focused == null and selected_army != -1 and site.id == state.current().home_site:
		return null
	return site


func _draw_site_reach() -> void:
	var state: GameState = Game.core.state
	var site: SiteState = reaching_site()
	if site != null:
		_draw_reaches(site.pos.cell, site.def_id, RegionControl.force_at(Game.content, state, site))


## How far a site of kind [param site_id] on tile [param cell] reaches: a border around the tiles whose control it strengthens
## ([param force]), and one around those it sees, when it sees farther than others.
func _draw_reaches(cell: Vector2i, site_id: String, force: Vector2i) -> void:
	if force.x > 0 and RegionControl.on(Game.core.state, world_index) != null:
		_draw_area(cell, force.y + 1, func(away: Vector2i) -> bool: return RegionControl.reaches(force, away), CONTROL_REACH)
	_draw_fished(cell, Game.content.get_site(site_id).fishing)
	var far: int = Sight.far_of(Game.content, site_id)
	if far > Game.content.sight_site:
		_draw_area(cell, far, func(away: Vector2i) -> bool: return Sight.reaches(far, away), SIGHT_REACH)


## Lines to the grounds on the sea that the boats of a dock on tile [param cell] reach, [param reach] tiles away at most ([Fishing]).
func _draw_fished(cell: Vector2i, reach: int) -> void:
	if reach <= 0:
		return
	var state: GameState = Game.core.state
	var wide: float = _zoomed_out(3.0)
	var half: Vector2 = Vector2(TILE, TILE) * 0.5
	for ground: Fishing.Ground in Fishing.in_reach(Game.content, state, WorldPos.at(world_index, cell), reach, state.current().id):
		var from: Vector2 = Vector2(cell * TILE) + half
		var to: Vector2 = Vector2(ground.pos.cell * TILE) + half
		var ring: float = TILE * 0.62
		var start: Vector2 = from + from.direction_to(to) * TILE * 0.7
		var end: Vector2 = to - from.direction_to(to) * ring
		for pen: Array in [[Color(0, 0, 0, 0.35), 7.0], [FISHED, 3.5]]:
			var color: Color = pen[0]
			var broad: float = pen[1]
			_overlay.draw_arc(to, ring, 0.0, TAU, 32, color, broad * wide, true)
			_overlay.draw_dashed_line(start, end, color, broad * wide, TILE * 0.22)


## A border around the tiles near [param cell] (at most [param most] away) that [param inside] says yes to; see-through, so the map stays readable.
func _draw_area(cell: Vector2i, most: int, inside: Callable, color: Color) -> void:
	var lines: PackedVector2Array = PackedVector2Array()
	for y: int in range(-most, most + 1):
		for x: int in range(-most, most + 1):
			var away: Vector2i = Vector2i(x, y)
			if not inside.call(away):
				continue
			var corner: Vector2 = Vector2((cell + away) * TILE)
			_overlay.draw_rect(Rect2(corner, Vector2(TILE, TILE)), Color(color, 0.05))
			for side: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				if not inside.call(away + side):
					var middle: Vector2 = corner + Vector2(TILE, TILE) * 0.5 + Vector2(side) * TILE * 0.5
					var along: Vector2 = Vector2(side.y, side.x).abs() * TILE * 0.5
					# In dashes, unlike the borders of regions.
					for dash: float in [-0.75, -0.25, 0.25, 0.75]:
						lines.append(middle + along * (dash - 0.16))
						lines.append(middle + along * (dash + 0.16))
	if lines.is_empty():
		return
	var wide: float = _zoomed_out(3.0)
	_overlay.draw_multiline(lines, Color(0, 0, 0, 0.25), 8.0 * wide)
	_overlay.draw_multiline(lines, color, 4.0 * wide)


## Sends [param army_id] (with the armies selected with it) through the way to another world on its tile: to
## the other end, or into battle there when it is held ([CommanderPanel], E).
func go_through(army_id: int) -> void:
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	if army == null:
		return
	var way: WorldPos = CommanderPanel.way_out(Game.core.state, army)
	if not selected_armies().has(army_id):
		select_army(army_id)
	if way == null:
		# Down from the sea or up again: every selected army that can.
		if Depths.other_side(Game.content, Game.core.state, army.pos) != null:
			for diver: int in [army_id] + selected_armies().filter(func(other: int) -> bool: return other != army_id):
				Game.submit(DiveCommand.create(army.owner, diver))
		return
	_send(selected_armies(), way)


## Sends [param chosen] to [param here]: one [MoveCommand], or a [GroupMoveCommand] for several.
func _send(chosen: Array[int], here: WorldPos) -> void:
	var me: int = Game.core.state.current().id
	if chosen.size() == 1:
		Game.submit(MoveCommand.create(me, chosen[0], here))
	else:
		Game.submit(GroupMoveCommand.create(me, chosen, here))


## Your armies shown on [param here] (see [method shown_pos]), in id order, those with a commander first.
func _own_armies_at(here: WorldPos) -> Array[ArmyState]:
	var led: Array[ArmyState] = []
	var loose: Array[ArmyState] = []
	for army_id: int in Game.core.state.army_ids_sorted():
		var army: ArmyState = Game.core.state.armies[army_id]
		if army.owner == Game.core.state.current().id and shown_pos(army).equals(here):
			(loose if army.leaderless() else led).append(army)
	led.append_array(loose)
	return led


func _set_hover(cell: Vector2i) -> void:
	if cell != _hover:
		_hover = cell
		regions.hover(cell)
		if placing >= 0:
			_overlay.queue_redraw()
		hover_changed.emit(cell)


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
			_pickable.clear()
			_overlay.queue_redraw()
			if button.button_index == MOUSE_BUTTON_LEFT and Game.core.state.worlds[world_index].in_bounds(_mouse_cell()):
				picked.call(WorldPos.at(world_index, _mouse_cell()))
			get_viewport().set_input_as_handled()
			return
		if placing >= 0 and button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if button.button_index == MOUSE_BUTTON_RIGHT:
				stop_placing()
			else:
				place_building(WorldPos.at(world_index, _mouse_cell()), button.shift_pressed)
			get_viewport().set_input_as_handled()
			return
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.shift_pressed:
				_shift_click(_mouse_cell())
			else:
				_click(_mouse_cell())
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_RIGHT:
			if button.shift_pressed:
				_shift_click(_mouse_cell())
			else:
				_right_click(_mouse_cell())
			get_viewport().set_input_as_handled()


## Left click: the status bar stays on the tile ([method focus]). With an army selected, its way there, or off it goes
## when that way is drawn already. With none that can move it selects your army or your site there.
func _click(cell: Vector2i) -> void:
	var state: GameState = Game.core.state
	if not state.worlds[world_index].in_bounds(cell):
		return
	var here: WorldPos = WorldPos.at(world_index, cell)
	focus(here)
	var armies: Array[int] = movers()
	if not armies.is_empty():
		var there: bool = true
		var planned: bool = true
		for army_id: int in armies:
			var at_goal: bool = state.get_army(army_id).pos.equals(here)
			there = there and at_goal
			planned = planned and (at_goal or (_goal_of(army_id) != null and _goal_of(army_id).equals(here) and route_of(army_id) != null))
		if there:
			drop_routes()
		elif planned:
			advance()
		else:
			plan(here)
		return
	var own: Array[ArmyState] = _own_armies_at(here)
	var site: SiteState = state.site_at(here)
	if not own.is_empty():
		select_army(own[0].id)
	elif site != null and site.owner == state.current().id:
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


## Right click: selects your army there, or shows its troops when it is selected already. Elsewhere it drops the building planned
## there, else it shows the troops of others in sight there, else it drops the way planned; without one it opens the window about the site there, and on free ground it drops the selection. The status
## bar follows the mouse again.
func _right_click(cell: Vector2i) -> void:
	var own: Array[ArmyState] = _own_armies_at(WorldPos.at(world_index, cell))
	if own.is_empty():
		var here: WorldPos = WorldPos.at(world_index, cell)
		if _drop_plan(here):
			return
		if not Onlook.armies_at(Game.content, Game.core.state, Game.core.state.current().id, here).is_empty():
			onlook_requested.emit(here)
			return
		if drop_routes():
			return
		if _knows_site(here):
			focus(here)
			tile_requested.emit(here)
			return
		focus(null)
		select_army(-1)
		select_site(-1)
		return
	focus(null)
	for army_id: int in selected_armies():
		for army: ArmyState in own:
			if army.id == army_id:
				troops_requested.emit(army_id)
				return
	select_army(own[0].id)


## Whether the current player knows of a site on [param here].
func _knows_site(here: WorldPos) -> bool:
	var state: GameState = Game.core.state
	if not state.worlds[here.world].in_bounds(here.cell) or not Sight.explored(state, state.current().id, here):
		return false
	var site: SiteState = state.site_at(here)
	return site != null and Sight.known_owner(Game.content, state, state.current().id, site) != Sight.UNKNOWN


func _mouse_cell() -> Vector2i:
	var local: Vector2 = get_local_mouse_position()
	return Vector2i(floori(local.x / TILE), floori(local.y / TILE))


## The selected army's reach.
func _draw() -> void:
	if Game.core == null:
		return
	_canvas = self
	_draw_reach()


## The tiles on screen (a little more where the view is not a whole number of tiles).
func _view_tiles() -> Rect2i:
	var screen: Rect2 = get_viewport_rect()
	var corner_a: Vector2
	var corner_b: Vector2
	var camera: Camera2D = get_viewport().get_camera_2d()
	if camera != null:
		# Where the camera stands now, though the screen follows it only in the next frame (a world just shown).
		var half: Vector2 = screen.size * 0.5 / camera.zoom
		corner_a = to_local(camera.global_position - half)
		corner_b = to_local(camera.global_position + half)
	else:
		var inverse: Transform2D = get_global_transform_with_canvas().affine_inverse()
		corner_a = inverse * screen.position
		corner_b = inverse * screen.end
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
	for site: SiteState in state.sites_on(world_index, true):
		var held: int = Sight.known_owner(Game.content, state, state.current().id, site)
		if held == Sight.UNKNOWN:
			continue
		if _drawn.has_point(site.pos.cell):
			_draw_site(site, held)
		if not _site_cells.has(site.pos.cell):
			_site_cells[site.pos.cell] = site
	_draw_plans()


## The army cards, over the sites and paths.
func _draw_armies() -> void:
	if Game.core == null:
		return
	_canvas = _armies
	var state: GameState = Game.core.state
	if _site_cells.is_empty():
		for site: SiteState in state.sites_on(world_index):
			if not _site_cells.has(site.pos.cell):
				_site_cells[site.pos.cell] = site
	# One card per tile: the selected army's when it is there, else one of yours, else the first. Back rows
	# first. Sliding cards are drawn on top, where they are on their way.
	var by_tile: Dictionary[Vector2i, Array] = {}
	var sliding: Array[ArmyState] = []
	for army_id: int in _slides:
		var slider: ArmyState = state.get_army(army_id)
		if slider != null and not Stealth.hidden_from(Game.content, state, state.current().id, slider):
			sliding.append(slider)
	# The armies on this world, and those of other worlds attacking into it (they wait on the tile they attack).
	var candidates: Array[ArmyState] = state.armies_on(world_index)
	for attacker: ArmyState in state.attacking_armies():
		if attacker.pos.world != world_index:
			candidates.append(attacker)
	for army: ArmyState in candidates:
		if _slides.has(army.id):
			continue
		var at: WorldPos = shown_pos(army)
		if at.world == world_index and _drawn.has_point(at.cell) and not Stealth.hidden_from(Game.content, state, state.current().id, army):
			if not by_tile.has(at.cell):
				by_tile[at.cell] = []
			by_tile[at.cell].append(army)
	for cell: Vector2i in by_tile:
		by_tile[cell].sort_custom(func(a: ArmyState, b: ArmyState) -> bool: return a.id < b.id)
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
			if _any_captives(loose):
				_draw_chain(_inner(cell))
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
		if _any_captives(here + loose):
			_draw_chain(_inner(cell))
	# Ways to other worlds are marked over the cards, so the mark shows even with an army on it.
	for gate: Vector3i in state.gates():
		if gate.z != world_index or not _drawn.has_point(Vector2i(gate.x, gate.y)):
			continue
		var site: SiteState = state.site_at(WorldPos.at(world_index, Vector2i(gate.x, gate.y)))
		if site != null and site.link != null and Sight.known_owner(Game.content, state, me, site) != Sight.UNKNOWN and not Leviathan.veiled(state, me, site):
			_draw_portal_mark(site)
	_draw_attacks()
	for army: ArmyState in sliding:
		var slide: Dictionary = _slides[army.id]
		# An enemy's card shows only where it is seen, not as it comes out of the fog.
		var under: Vector2i = Vector2i((_slide_point(slide) / TILE).floor())
		if DictRead.get_int(slide, "world") == world_index and (army.owner == me or _in_sight(under)):
			var size_px: Vector2 = Vector2(TILE, TILE) - Vector2(INSET, INSET) * 2.0
			var card: Rect2 = Rect2(_slide_point(slide) - size_px * 0.5, size_px)
			_draw_army(army, card)
			if _any_captives([army]):
				_draw_chain(card)


## Puts a chest wherever the player sees items lie on the ground.
func _lay_chests() -> void:
	_chests.clear()
	var state: GameState = Game.core.state if Game.core != null else null
	if state == null or state.ground.is_empty():
		return
	var me: int = state.current().id
	for node: Vector3i in state.ground:
		var pos: WorldPos = WorldPos.at(node.z, Vector2i(node.x, node.y))
		if node.z != world_index or not _drawn.has_point(pos.cell) or not Sight.sees(Game.content, state, me, pos):
			continue
		var taken: bool = state.site_at(pos) != null
		for army: ArmyState in state.armies_at(pos) + state.attacking_armies():
			taken = taken or (shown_pos(army).equals(pos) and not Stealth.hidden_from(Game.content, state, me, army))
		_add_chest(pos.cell, state.ground[node].size(), taken)


## The buried treasures the current player has a cross for ([Treasures]).
func _lay_crosses() -> void:
	_crosses.clear()
	var state: GameState = Game.core.state if Game.core != null else null
	if state == null:
		return
	for mark: Vector3i in state.current().marks:
		if mark.z == world_index and _drawn.has_point(Vector2i(mark.x, mark.y)):
			_crosses.add(_inner(Vector2i(mark.x, mark.y)))


## A chest for the [param count] items that lie on [param cell]; only a small one in its lower left corner when the tile is [param taken] by
## an army or a site (their own numbers are there).
func _add_chest(cell: Vector2i, count: int, taken: bool) -> void:
	var rect: Rect2 = _inner(cell)
	var side: float = rect.size.x * (0.4 if taken else 0.62)
	var at: Vector2 = Vector2(rect.position.x + 1.0, rect.end.y - side - 1.0) if taken else rect.get_center() - Vector2(side, side) * 0.5
	_chests.add(Rect2(at, Vector2(side, side)), cell, 0 if taken else count)


## Crossed swords on every tile that will be attacked when the month ends.
func _draw_attacks() -> void:
	var marked: Dictionary[Vector2i, bool] = {}
	var state: GameState = Game.core.state
	for army: ArmyState in state.attacking_armies():
		# The veiled give nothing away before they strike.
		if army.owner != state.current().id and Veil.hides(Game.content, state, army) and not Veil.seen_through(Game.content, state, state.current().id, army):
			continue
		if army.attack_target.world == world_index and not marked.has(army.attack_target.cell) \
				and (army.owner == state.current().id or _in_sight(army.attack_target.cell)):
			marked[army.attack_target.cell] = true
			MiniIcon.draw_icon(_canvas, MiniIcon.Kind.SWORDS, _inner(army.attack_target.cell).grow(-2), SWORD_COLOR)


## The blinking of the selected armies' cards, their ways and the flash of the tile [method go_to] went to.
func _draw_overlay() -> void:
	if Game.core == null:
		return
	for cell: Vector2i in _pickable:
		var open_tile: Rect2 = Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)).grow(-1.0)
		_overlay.draw_rect(open_tile, Color(0.45, 0.9, 1.0, 0.24))
		_overlay.draw_rect(open_tile, Color(0.45, 0.9, 1.0, 0.7), false, 1.5)
	if placing >= 0:
		_draw_placing()
	else:
		_draw_site_reach()
	_draw_routes()
	if focused != null and focused.world == world_index:
		_canvas = _overlay
		_draw_brackets(focused.cell)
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
## Draws what is around the view too: for a while nothing will be drawn anew, wherever the camera goes.
func draw_farther() -> void:
	_redraw(FAR_MARGIN)


func _redraw(margin: int = VIEW_MARGIN) -> void:
	_drawn = _view_tiles().grow(margin)
	queue_redraw()
	_overlay.queue_redraw()
	_sites.queue_redraw()
	_armies.queue_redraw()
	_lay_chests()
	_lay_crosses()
	minds.world_index = world_index
	minds.queue_redraw()


## Makes every world's art anew (a game started, or art read anew). Each is started at once (its pictures are made
## on other threads) and made a little at a time ([method _build_worlds]), the world shown first.
func _make_worlds() -> void:
	for art: WorldArt in _arts.values():
		art.queue_free()
	_arts.clear()
	_drifted.clear()
	_below_index = -1
	_cloud_fades.clear()
	if Game.core == null:
		return
	for index: int in Game.core.state.worlds.size():
		var art: WorldArt = WorldArt.new()
		_worlds.add_child(art)
		art.start(Game.content, Game.core.state, index, _landmark_font(), index == world_index)
		art.set_wind(_wind_on)
		art.show_water(_water_on)
		art.show_grid(_grid_on)
		art.pictures_changed.connect(_on_pictures.bind(index))
		_arts[index] = art
	_show_art()


## Shows the art of the world shown and of the world seen below it through open sky, and hides the rest: nothing is
## drawn anew. What the view needs and is not made yet is made in the next frame ([method _build_worlds]).
func _show_art() -> void:
	if Game.core == null or not _arts.has(world_index):
		return
	var map: WorldMap = Game.core.state.worlds[world_index]
	var def: WorldDef = Game.content.get_world(map.def_id)
	_below_index = Game.core.state.world_index_of(def.below) if def != null and not def.below.is_empty() else -1
	for index: int in _arts:
		var art: WorldArt = _arts[index]
		art.set_shown(index == world_index or index == _below_index)
		art.set_below(index == _below_index)
		art.z_index = -2 if index == _below_index else 0
	_cloud_fades.erase(world_index)
	_show_clouds(false)
	_show_fog(false)
	light_changed.emit()
	_currents.show_world(Game.core.state, world_index)
	_signs.show_world(Game.content, Game.core.state, world_index)


## Shows the regions and the fog of war of the current player ([param fade]: fading from what they saw before).
func _show_fog(fade: bool) -> void:
	fog.show_fog(Game.content, Game.core.state, Game.core.state.current().id, world_index, fade)
	regions.refresh(world_index, _landmark_font())


## Whether the current player sees what is on tile [param cell] of the world shown.
func _in_sight(cell: Vector2i) -> bool:
	var state: GameState = Game.core.state
	return not state.worlds[world_index].in_bounds(cell) or Sight.sees(Game.content, state, state.current().id, WorldPos.at(world_index, cell))


## Shows the clouds of the world shown, once made ([param fade]: fading from where they were).
func _show_clouds(fade: bool) -> void:
	var art: WorldArt = _arts[world_index]
	_clouds.show_clouds(Game.content.get_world(art.map.def_id), art.cloud_mask if art.clouds_known else null,
		Vector2i(art.map.width, art.map.height), fade)


## A picture of world [param index] made on another thread arrived ([param kind]: "light" or "clouds").
func _on_pictures(kind: String, index: int) -> void:
	if index != world_index:
		return
	if kind == "clouds":
		_show_clouds(_cloud_fades.has(index))
		_cloud_fades.erase(index)
	else:
		light_changed.emit()


## Whether every world's art is made ([WorldArt]).
func worlds_ready() -> bool:
	for art: WorldArt in _arts.values():
		if not art.is_done():
			return false
	return true


## The light map of the world shown ([LightMap]); null until made.
func light_map() -> Texture2D:
	return _arts[world_index].light_map if _arts.has(world_index) else null


## Whether all the view shows is drawn: of the world shown and of the one seen below it.
func is_drawn() -> bool:
	var view: Rect2i = _view_tiles().grow(1)
	for index: int in [world_index, _below_index]:
		if _arts.has(index) and not _arts[index].ready_around(view):
			return false
	return true


## Works on the worlds' art each frame within a time, so neither switching worlds nor the game stalls: what the view
## shows of the world shown (and of the world below it) first, whatever the time when it is missing; then the rest
## of them, then the other worlds, a little each frame, until every world is made.
func _build_worlds() -> void:
	var began: int = Time.get_ticks_usec()
	var spent: int = MapChunks.take_spent()
	if _started_last > 0:
		_piece_cost = lerpf(_piece_cost, float(spent) / _started_last, 0.3)
	_started_last = 0
	DecorLayer.poll()
	var view: Rect2i = _view_tiles().grow(1)
	var front: Array[int] = [world_index]
	if _below_index >= 0:
		front.append(_below_index)
	var missing: bool = false
	for index: int in front:
		missing = missing or (_arts.has(index) and not _arts[index].ready_around(view))
	_covered = _covered and missing
	var budget: int = FRONT_BUDGET_USEC if missing else BUILD_BUDGET_USEC
	# Half the time at most: a piece dearer than the time still gets drawn, one a frame.
	var cost: float = minf(_piece_cost, budget * 0.5)
	var order: Array[int] = front.duplicate()
	for index: int in _arts:
		if not index in order:
			order.append(index)
	for index: int in order:
		if not _arts.has(index) or _arts[index].is_done():
			continue
		var deadline: int = began + budget - roundi(_started_last * cost)
		if Time.get_ticks_usec() >= deadline and not (missing and index in front):
			break
		var urgent: bool = missing and index in front and (not _covered or _arts[index].is_worked_out())
		_started_last += _arts[index].step(deadline, view if index in front else Rect2i(), cost, urgent)


func _exit_tree() -> void:
	DecorLayer.forget()


## A site fills its tile (inset by [constant INSET]) with its art, or a plaque in its colour with its letter;
## an owned site has a border in its owner's colour ([param held]: the owner the player knows of).
func _draw_site(site: SiteState, held: int) -> void:
	var rect: Rect2 = _inner(site.pos.cell)
	var kind: String = Leviathan.seen_as(Game.content, Game.core.state, Game.core.state.current().id, site)
	var def: SiteDef = Game.content.get_site(kind)
	var landmark: Texture2D = PlaceholderArt.texture("decor", def.landmark) if def != null and not def.landmark.is_empty() else null
	if landmark != null:
		_draw_landmark_site(site, held, def, landmark)
	else:
		var closed: bool = Population.is_closed(Game.content, Game.core.state, site)
		_draw_site_face(kind, rect, 0.5 if closed or site.building > 0 else 1.0)
		var border: Color = owner_color(held) if held >= 0 else Color(0, 0, 0, 0.45)
		_canvas.draw_rect(rect, border, false, 4.0 if held >= 0 else 1.5)
		var agent: AgentState = Infiltration.agent_in(site, Game.core.state.current().id)
		if agent != null:
			_draw_site_mark(rect, "unseen", "%d" % floori(agent.hold / 10.0))
		elif (site.hidden or site.cloaked) and site.building == 0:
			_draw_site_mark(rect, "unseen", "")
		if closed:
			_draw_site_mark(rect, "lock", "")
		elif site.building > 0:
			_draw_site_mark(rect, "hammer", "%d" % site.building, Builders.missing_at(Game.content, Game.core.state, site))
		elif site.growing > 0 and def.workers > 0:
			_draw_site_mark(rect, "hammer", "%d" % site.growing, Builders.missing_at(Game.content, Game.core.state, site))


## A dark band along the foot of a site that makes nothing now: a symbol (closed, or being built) and a number (the
## months it still takes), red while the work is [param stopped] for want of a builder.
func _draw_site_mark(rect: Rect2, symbol: String, number: String, stopped: bool = false) -> void:
	var band: Rect2 = Rect2(rect.position.x + 2.0, rect.end.y - 22.0, rect.size.x - 4.0, 20.0)
	_canvas.draw_rect(band, Color(0.07, 0.06, 0.06, 0.85))
	var wide: float = 17.0 + (12.0 if not number.is_empty() else 0.0)
	var left: float = band.get_center().x - wide * 0.5
	_canvas.draw_texture_rect(PlaceholderArt.smooth_texture("ui", symbol), Rect2(left, band.position.y + 2.0, 16.0, 16.0), false)
	if not number.is_empty():
		_canvas.draw_string(ThemeDB.fallback_font, Vector2(left + 19.0, band.position.y + 16.0), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.5, 0.4) if stopped else Color(1.0, 0.95, 0.82))


## A hammer and the months of work left in the upper left corner of an army's [param card] that covers a building site; red while the
## work is [param stopped]: no builder is there, or it is closed.
func _draw_work_badge(card: Rect2, months: int, stopped: bool) -> void:
	var number: String = "%d" % months
	var wide: float = 22.0 + ThemeDB.fallback_font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_canvas.draw_rect(Rect2(card.position, Vector2(wide, 18.0)), Color(0.07, 0.06, 0.06, 0.85))
	_canvas.draw_texture_rect(PlaceholderArt.smooth_texture("ui", "hammer"), Rect2(card.position + Vector2(2, 2), Vector2(14, 14)), false)
	_canvas.draw_string(ThemeDB.fallback_font, card.position + Vector2(18, 14), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
		Color(1.0, 0.5, 0.4) if stopped else Color(1.0, 0.95, 0.82))


const CHAIN_COLOR: Color = Color(1.0, 0.76, 0.35)


## Whether one of [param armies] drags captives along: whoever beats it sets them free.
static func _any_captives(armies: Array[ArmyState]) -> bool:
	return armies.any(func(army: ArmyState) -> bool: return RegionInfo.captives_of(army) > 0)


## A chain in the upper right corner of an army's [param card]: it drags captives along. How many, the bar below tells.
func _draw_chain(card: Rect2) -> void:
	var plate: Rect2 = Rect2(card.end.x - 20.0, card.position.y, 20.0, 18.0)
	_canvas.draw_rect(plate, Color(0.07, 0.06, 0.06, 0.85))
	_canvas.draw_texture_rect(PlaceholderArt.smooth_texture("ui", "slave"), Rect2(plate.position + Vector2(2, 1), Vector2(16, 16)), false, CHAIN_COLOR)


## A site drawn as a landmark ([member SiteDef.landmark]): its picture standing on the tile, grown, with its
## name floating above it like a landmark's. On a cloud only its top shows, rising out of a wreath of cloud
## (Skyreach Peak's summit in the Cloud Realm).
func _draw_landmark_site(site: SiteState, held: int, def: SiteDef, art: Texture2D) -> void:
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
	if held >= 0:
		_canvas.draw_rect(_inner(site.pos.cell), owner_color(held), false, 3.0)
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
	var art: Texture2D = PlaceholderArt.picture("sites", def_id)
	var plaque: Color = site_ground(def)
	if art == null or PlaceholderArt.is_placeholder("sites", def_id):
		_canvas.draw_rect(rect, Color(plaque, alpha))
	if art != null:
		_canvas.draw_texture_rect(art, rect, false, Color(1, 1, 1, alpha))
		return
	var symbol: String = def.symbol if def != null else "?"
	_canvas.draw_string(ThemeDB.fallback_font, rect.position + Vector2(0, rect.size.y * 0.68), symbol, HORIZONTAL_ALIGNMENT_CENTER,
		rect.size.x, int(rect.size.y * 0.5), Color(0, 0, 0, 0.55 * alpha))


## The ground a site's placeholder drawing (or letter) stands on: its colour, softened so the drawing stands out.
static func site_ground(def: SiteDef) -> Color:
	return (def.color if def != null else Color.WHITE).lerp(Color(0.78, 0.72, 0.58), 0.6)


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


## Whether the current player has explored [param place]: a fight there is no secret.
func _known(place: Vector3i) -> bool:
	return Sight.explored(Game.core.state, Game.core.state.current().id, Pathfinder.pos_of(place))


## Where the selected armies can go together (each tile must be in every one's reach).
func _draw_reach() -> void:
	if _reach == null:
		return
	var armies: Array[int] = movers()
	for place: Vector3i in _reach.costs:
		if place != _reach.start and place.z == world_index and _reach.can_reach(place) and _can_go(place, armies):
			draw_rect(Rect2(Vector2(place.x, place.y) * TILE, Vector2(TILE, TILE)), REACH_COLOR)
	for place: Vector3i in _reach.last_from:
		if place.z == world_index and _can_go(place, armies):
			draw_rect(Rect2(Vector2(place.x, place.y) * TILE, Vector2(TILE, TILE)), REACH_COLOR)
	for place: Vector3i in _reach.attack_from:
		if place.z == world_index and _can_go(place, armies) and _known(place):
			draw_rect(Rect2(Vector2(place.x, place.y) * TILE, Vector2(TILE, TILE)).grow(-2), ATTACK_COLOR, false, 3.0)


## The ways planned for the selected armies: a mark in the middle of every tile and between two, filled for what is
## walked this month and hollow for later ones, and a frame around the target with what the longest of them costs.
func _draw_routes() -> void:
	var ends: Dictionary[Vector3i, Route] = {}
	for army_id: int in _reaches:
		var route: Route = route_of(army_id)
		if route == null:
			continue
		if not ends.has(route.target) or [ends[route.target].length(), ends[route.target].cost] < [route.length(), route.cost]:
			ends[route.target] = route
		_draw_steps(route)
	for target: Vector3i in ends:
		if target.z == world_index:
			_draw_route_end(ends[target])


## The colour of [param route] in its month [param month]: red when it ends in an attack the player knows of.
func _route_color(route: Route, month: int) -> Color:
	if route.attacking and _known(route.target):
		return ATTACK_COLOR
	return NOW_COLOR if month == 1 else LATER_COLOR


func _draw_steps(route: Route) -> void:
	var before: Vector3i = route.start
	for index: int in route.steps.size():
		var step: Vector3i = route.steps[index]
		var color: Color = _route_color(route, route.months[index])
		var at: Vector2 = cell_center(Vector2i(step.x, step.y))
		if step.z == world_index:
			if before.z == step.z:
				_draw_mark((at + cell_center(Vector2i(before.x, before.y))) * 0.5, 4.5, color, route.months[index] == 1)
			else:
				# It comes out of a gate here.
				_overlay.draw_arc(at, 18.0, 0, TAU, 28, GATE_COLOR, 3.5, true)
			_draw_mark(at, 7.0, color, route.months[index] == 1)
		before = step


## How much larger the marks of a way are drawn when the map is zoomed out, at most [param most] times.
func _zoomed_out(most: float) -> float:
	var camera: Camera2D = get_viewport().get_camera_2d()
	return clampf(1.0 / camera.zoom.x, 1.0, most) if camera != null else 1.0


func _draw_mark(at: Vector2, radius: float, color: Color, filled: bool) -> void:
	radius *= _zoomed_out(1.8)
	var points: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		points.append(at + corner * (radius + 2.0))
	_overlay.draw_colored_polygon(points, Color(0, 0, 0, 0.75))
	for index: int in points.size():
		points[index] = at + (points[index] - at) * radius / (radius + 2.0)
	if filled:
		_overlay.draw_colored_polygon(points, color)
	else:
		points.append(points[0])
		_overlay.draw_polyline(points, color, 2.0, true)


## A thin frame around the target and, above it, the boot of the status bar with the movement the way costs, on a
## see-through label that leaves the map visible.
func _draw_route_end(route: Route) -> void:
	var color: Color = _route_color(route, route.length())
	var tile: Rect2 = Rect2(Vector2(route.target.x, route.target.y) * TILE, Vector2(TILE, TILE)).grow(-1.0)
	_overlay.draw_rect(tile, Color(color, 0.55), false, 2.0)
	if route.attacking and _known(route.target):
		MiniIcon.draw_icon(_overlay, MiniIcon.Kind.SWORDS, _inner(Vector2i(route.target.x, route.target.y)).grow(-10), color)
	var text: String = str(route.cost)
	# Zoomed out it keeps its size on the screen.
	var scaled: float = _zoomed_out(4.0)
	var font: Font = ThemeDB.fallback_font
	var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 34.0
	_overlay.draw_set_transform(Vector2(tile.get_center().x, tile.position.y - 3.0), 0.0, Vector2(scaled, scaled))
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.05, 0.05, 0.28)
	box.border_color = Color(color, 0.25)
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	_overlay.draw_style_box(box, Rect2(-wide * 0.5, -24.0, wide, 23.0))
	# A dark edge keeps the symbol and the number readable on any ground.
	var boot: CanvasTexture = PlaceholderArt.smooth_texture("ui", "boot")
	if boot != null:
		var place: Rect2 = Rect2(-wide * 0.5 + 6.0, -20.5, 16.0, 16.0)
		for shift: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			_overlay.draw_texture_rect(boot, Rect2(place.position + shift * 1.5, place.size), false, Color(0, 0, 0, 0.8))
		_overlay.draw_texture_rect(boot, place, false, color)
	var at: Vector2 = Vector2(-wide * 0.5 + 25.0, -6.0)
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.8))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
	_overlay.draw_set_transform(Vector2.ZERO)


func _selected_among(armies: Array[ArmyState]) -> bool:
	var chosen: Array[int] = selected_armies()
	for army: ArmyState in armies:
		if chosen.has(army.id):
			return true
	return false


## Troops without a commander in [param loose] on a tile ([param card] is its inner square): no card, just one
## of them standing there, the most common kind, with a shadow at its feet and a small count when there are
## several; at sea their ship. [param selected] adds the corner brackets.
func _draw_loose(loose: Array[ArmyState], card: Rect2, selected: bool) -> void:
	var counts: Dictionary[String, int] = {}
	var total: int = 0
	for army: ArmyState in loose:
		for squad: ArmyState.Squad in army.squads():
			counts[squad.def_id] = counts.get(squad.def_id, 0) + squad.count
			total += squad.count
	var most: String = ""
	for def_id: String in counts:
		if most.is_empty() or counts[def_id] > counts[most] or (counts[def_id] == counts[most] and def_id < most):
			most = def_id
	for army: ArmyState in loose:
		var ship: String = Ships.first_of(Game.content, army)
		most = ship if not ship.is_empty() else most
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
		_draw_site_face(Leviathan.seen_as(Game.content, Game.core.state, Game.core.state.current().id, site), card, 0.3)
	_canvas.draw_rect(card, Color(color, 0.35))
	var face: String = army.face()
	var def: UnitDef = Game.content.get_unit(face)
	var art: CanvasTexture = PlaceholderArt.smooth_texture("units", face) if not face.is_empty() else null
	var ship: String = Ships.first_of(Game.content, army)
	var sail: CanvasTexture = PlaceholderArt.smooth_texture("units", ship) if not ship.is_empty() else null
	if sail != null and art != null:
		# At sea: the ship, and who leads it in a corner.
		PlaceholderArt.draw_in_card(_canvas, sail, card)
		var corner: Rect2 = Rect2(card.position + Vector2(2, 2), card.size * 0.46)
		_canvas.draw_rect(corner, Color(0.08, 0.09, 0.12, 0.75))
		PlaceholderArt.draw_in_card(_canvas, art, corner)
		_canvas.draw_rect(corner, color, false, 1.0)
	elif art != null:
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
	if site != null and site.owner == army.owner and Builders.work_at(Game.content, site):
		_draw_work_badge(card, Builders.months_left(Game.content, site),
			Builders.missing_at(Game.content, Game.core.state, site) or Population.is_closed(Game.content, Game.core.state, site))
	if army.owner == Game.core.state.current().id and Veil.hides(Game.content, Game.core.state, army):
		# Nobody else sees it.
		_canvas.draw_rect(Rect2(card.position + Vector2(1, card.size.y - 19), Vector2(20, 18)), Color(0.07, 0.06, 0.06, 0.85))
		_canvas.draw_texture_rect(PlaceholderArt.smooth_texture("ui", "unseen"), Rect2(card.position + Vector2(3, card.size.y - 18), Vector2(16, 16)), false)
	# Unit count badge.
	var badge: Vector2 = card.end - Vector2(9, 9)
	_canvas.draw_circle(badge, 9.5, Color(0.1, 0.1, 0.12, 0.9))
	var count: String = str(army.size()) if army.size() < 100 else "99+"
	_canvas.draw_string(ThemeDB.fallback_font, badge + Vector2(-12, 5), count, HORIZONTAL_ALIGNMENT_CENTER, 24, 13, Color.WHITE)


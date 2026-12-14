class_name MapView
extends Node2D
## Draws one world of the running game and turns mouse clicks into commands.
##
## Responsible for: terrain, armies, the selected army's reachable tiles and the path preview; selecting armies
## and sending [MoveCommand]s through the Game autoload.
## Must never: change the game state itself. It reads [member GameCore.state] and submits commands.

## The selected army changed (-1 = none).
signal selection_changed(army_id: int)

const TILE: int = 32
const GRID_COLOR: Color = Color(0, 0, 0, 0.14)
const REACH_COLOR: Color = Color(1, 1, 1, 0.22)
const PATH_COLOR: Color = Color(1, 0.95, 0.6, 0.95)
const SELECT_COLOR: Color = Color(1, 1, 1)

## Index of the world being shown.
var world_index: int = 0
var selected_army: int = -1
var _hover: Vector2i = Vector2i(-1, -1)
var _reach: Pathfinder.Reach


func _ready() -> void:
	Game.game_started.connect(_on_game_started)
	Game.events_happened.connect(_on_events)


## Size of the shown world in pixels.
func world_size() -> Vector2:
	if Game.core == null:
		return Vector2.ZERO
	var map: WorldMap = Game.core.state.worlds[world_index]
	return Vector2(map.width * TILE, map.height * TILE)


func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell * TILE) + Vector2(TILE, TILE) * 0.5


func select_army(army_id: int) -> void:
	selected_army = army_id
	_refresh_reach()
	selection_changed.emit(selected_army)
	queue_redraw()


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
	var own: Array[ArmyState] = Game.core.state.armies_of(Game.core.state.current().id)
	select_army(own[0].id if not own.is_empty() else -1)


func _on_events(_events: Array[GameEvent]) -> void:
	var army: ArmyState = Game.core.state.get_army(selected_army)
	if army == null or army.owner != Game.core.state.current().id:
		var own: Array[ArmyState] = Game.core.state.armies_of(Game.core.state.current().id)
		select_army(own[0].id if not own.is_empty() else -1)
	else:
		select_army(selected_army)


func _refresh_reach() -> void:
	_reach = null
	if Game.core == null:
		return
	var army: ArmyState = Game.core.state.get_army(selected_army)
	if army != null and army.pos.world == world_index:
		_reach = Game.core.reach_of(selected_army)


func _unhandled_input(event: InputEvent) -> void:
	if Game.core == null:
		return
	if event is InputEventMouseMotion:
		var cell: Vector2i = _mouse_cell()
		if cell != _hover:
			_hover = cell
			queue_redraw()
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if not button.pressed:
			return
		if button.button_index == MOUSE_BUTTON_LEFT:
			_click(_mouse_cell())
			get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_RIGHT:
			select_army(-1)
			get_viewport().set_input_as_handled()


func _click(cell: Vector2i) -> void:
	var state: GameState = Game.core.state
	var map: WorldMap = state.worlds[world_index]
	if not map.in_bounds(cell):
		return
	var here: WorldPos = WorldPos.at(world_index, cell)
	for army: ArmyState in state.armies_at(here):
		if army.owner == state.current().id and army.id != selected_army:
			select_army(army.id)
			return
	if selected_army != -1 and _reach != null and _reach.can_reach(cell):
		Game.submit(MoveCommand.create(state.current().id, selected_army, here))


func _mouse_cell() -> Vector2i:
	var local: Vector2 = get_local_mouse_position()
	return Vector2i(floori(local.x / TILE), floori(local.y / TILE))


func _draw() -> void:
	if Game.core == null:
		return
	var state: GameState = Game.core.state
	var map: WorldMap = state.worlds[world_index]
	_draw_terrain(map)
	_draw_reach()
	_draw_path()
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		if army.pos.world == world_index:
			_draw_army(army)


func _draw_terrain(map: WorldMap) -> void:
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var rect: Rect2 = Rect2(Vector2(cell * TILE), Vector2(TILE, TILE))
			var terrain_id: String = map.terrain_at(cell)
			var art: Texture2D = PlaceholderArt.texture("terrain", terrain_id)
			if art != null:
				draw_texture_rect(art, rect, false)
			else:
				var terrain: TerrainDef = Game.content.get_terrain(terrain_id)
				draw_rect(rect, terrain.color if terrain != null else Color.MAGENTA)
				_draw_terrain_mark(terrain_id, rect)
			draw_rect(rect, GRID_COLOR, false, 1.0)


## Small marks so terrain reads at a glance even in placeholder colours.
func _draw_terrain_mark(terrain_id: String, rect: Rect2) -> void:
	var center: Vector2 = rect.get_center()
	var shade: Color = Color(0, 0, 0, 0.22)
	match terrain_id:
		"forest":
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -9), center + Vector2(7, 6), center + Vector2(-7, 6)]), shade)
		"hills":
			draw_arc(center + Vector2(0, 6), 9, PI, TAU, 10, shade, 2.0)
		"mountains":
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -11), center + Vector2(11, 9), center + Vector2(-11, 9)]), shade)
		"swamp":
			draw_line(center + Vector2(-8, 2), center + Vector2(8, 2), shade, 2.0)
			draw_line(center + Vector2(-5, 7), center + Vector2(5, 7), shade, 2.0)
		"sea":
			draw_arc(center + Vector2(-4, 0), 4, PI, TAU, 6, Color(1, 1, 1, 0.15), 1.5)
			draw_arc(center + Vector2(4, 0), 4, PI, TAU, 6, Color(1, 1, 1, 0.15), 1.5)


func _draw_reach() -> void:
	if _reach == null:
		return
	for cell: Vector2i in _reach.costs:
		if cell != _reach.start:
			draw_rect(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)), REACH_COLOR)


func _draw_path() -> void:
	if _reach == null or not _reach.can_reach(_hover):
		return
	var points: PackedVector2Array = PackedVector2Array([cell_center(_reach.start)])
	for cell: Vector2i in _reach.path_to(_hover):
		points.append(cell_center(cell))
	draw_polyline(points, PATH_COLOR, 3.0, true)
	var end: Vector2 = cell_center(_hover)
	draw_circle(end, 9.0, Color(0, 0, 0, 0.6))
	draw_string(ThemeDB.fallback_font, end + Vector2(-9, 5), str(_reach.cost_to(_hover)), HORIZONTAL_ALIGNMENT_CENTER, 18, 13, PATH_COLOR)


func _draw_army(army: ArmyState) -> void:
	var center: Vector2 = cell_center(army.pos.cell)
	var player: PlayerState = Game.core.state.players[army.owner]
	var faction: FactionDef = Game.content.get_faction(player.faction_id)
	var color: Color = faction.color if faction != null else Color.WHITE
	var leader: UnitState = army.commander()
	var art: Texture2D = PlaceholderArt.texture("units", leader.def_id) if leader != null else null
	if army.id == selected_army:
		draw_circle(center, 15.0, SELECT_COLOR, false, 2.5)
	if art != null:
		draw_texture_rect(art, Rect2(center - Vector2(13, 13), Vector2(26, 26)), false)
	else:
		draw_circle(center, 12.0, color)
		draw_circle(center, 12.0, color.darkened(0.6), false, 2.0)
		var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
		var symbol: String = def.symbol if def != null else "?"
		draw_string(ThemeDB.fallback_font, center + Vector2(-12, 6), symbol, HORIZONTAL_ALIGNMENT_CENTER, 24, 16, color.darkened(0.75))
	# Troop count badge.
	var badge: Vector2 = center + Vector2(10, 10)
	draw_circle(badge, 7.0, Color(0.1, 0.1, 0.12))
	draw_string(ThemeDB.fallback_font, badge + Vector2(-8, 4), str(army.units.size()), HORIZONTAL_ALIGNMENT_CENTER, 16, 10, Color.WHITE)

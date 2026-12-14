class_name MapView
extends Node2D
## Draws one world of the running game and turns mouse clicks into commands.
##
## Responsible for: terrain, sites, armies (players' and neutral), the selected army's reachable tiles and the
## path or attack preview; selecting armies and sites and sending [MoveCommand]s through the Game autoload.
## Must never: change the game state itself. It reads [member GameCore.state] and submits commands.

## The selected army changed (-1 = none).
signal selection_changed(army_id: int)
## The selected site changed (-1 = none). Set when clicking a tile with one of the player's sites.
signal site_selected(site_id: int)
## The mouse moved to another tile (may be outside the map).
signal hover_changed(cell: Vector2i)

const TILE: int = 32
const GRID_COLOR: Color = Color(0, 0, 0, 0.14)
const REACH_COLOR: Color = Color(1, 1, 1, 0.22)
const PATH_COLOR: Color = Color(1, 0.95, 0.6, 0.95)
const ATTACK_COLOR: Color = Color(1, 0.35, 0.3, 0.95)
const SELECT_COLOR: Color = Color(1, 1, 1)
const NEUTRAL_COLOR: Color = Color(0.55, 0.55, 0.55)

## Index of the world being shown.
var world_index: int = 0
var selected_army: int = -1
var selected_site: int = -1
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


## Colour of an owner: their faction colour, grey for neutrals and nobody.
static func owner_color(owner_id: int) -> Color:
	if owner_id < 0 or Game.core == null or owner_id >= Game.core.state.players.size():
		return NEUTRAL_COLOR
	var faction: FactionDef = Game.content.get_faction(Game.core.state.players[owner_id].faction_id)
	return faction.color if faction != null else Color.WHITE


func select_army(army_id: int) -> void:
	selected_army = army_id
	_refresh_reach()
	selection_changed.emit(selected_army)
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	var site: SiteState = Game.core.state.site_at(army.pos) if army != null else null
	select_site(site.id if site != null and site.owner == army.owner else -1)
	queue_redraw()


func select_site(site_id: int) -> void:
	if site_id != selected_site:
		selected_site = site_id
		site_selected.emit(selected_site)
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
			hover_changed.emit(cell)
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
			select_site(-1)
			get_viewport().set_input_as_handled()


func _click(cell: Vector2i) -> void:
	var state: GameState = Game.core.state
	var map: WorldMap = state.worlds[world_index]
	if not map.in_bounds(cell):
		return
	var here: WorldPos = WorldPos.at(world_index, cell)
	if selected_army != -1 and _reach != null and (_reach.can_reach(cell) or _reach.can_attack(cell)):
		var own_here: bool = false
		for army: ArmyState in state.armies_at(here):
			own_here = own_here or army.owner == state.current().id
		if not own_here:
			Game.submit(MoveCommand.create(state.current().id, selected_army, here))
			return
	for army: ArmyState in state.armies_at(here):
		if army.owner == state.current().id and army.id != selected_army:
			select_army(army.id)
			return
	if selected_army != -1 and _reach != null and _reach.can_reach(cell):
		Game.submit(MoveCommand.create(state.current().id, selected_army, here))
		return
	var site: SiteState = state.site_at(here)
	if site != null and site.owner == state.current().id:
		select_site(site.id)


func _mouse_cell() -> Vector2i:
	var local: Vector2 = get_local_mouse_position()
	return Vector2i(floori(local.x / TILE), floori(local.y / TILE))


func _draw() -> void:
	if Game.core == null:
		return
	var state: GameState = Game.core.state
	var map: WorldMap = state.worlds[world_index]
	_draw_terrain(map)
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		if site.pos.world == world_index:
			_draw_site(site)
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


## A site fills its tile with a plaque in its colour, its letter, and a border in its owner's colour.
func _draw_site(site: SiteState) -> void:
	var rect: Rect2 = Rect2(Vector2(site.pos.cell * TILE), Vector2(TILE, TILE)).grow(-2)
	var def: SiteDef = Game.content.get_site(site.def_id)
	var art: Texture2D = PlaceholderArt.texture("sites", site.def_id)
	if art != null:
		draw_texture_rect(art, rect, false)
	else:
		draw_rect(rect, (def.color if def != null else Color.WHITE).darkened(0.1))
		var symbol: String = def.symbol if def != null else "?"
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(2, 12), symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0, 0, 0, 0.8))
	var border: Color = owner_color(site.owner) if site.owner >= 0 else Color(0, 0, 0, 0.45)
	draw_rect(rect, border, false, 3.0 if site.owner >= 0 else 1.5)
	if site.id == selected_site:
		draw_rect(rect.grow(2), SELECT_COLOR, false, 1.5)


func _draw_reach() -> void:
	if _reach == null:
		return
	for cell: Vector2i in _reach.costs:
		if cell != _reach.start:
			draw_rect(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)), REACH_COLOR)
	for cell: Vector2i in _reach.attack_from:
		draw_rect(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)).grow(-1), ATTACK_COLOR, false, 2.0)


func _draw_path() -> void:
	if _reach == null or not (_reach.can_reach(_hover) or _reach.can_attack(_hover)):
		return
	var attacking: bool = _reach.can_attack(_hover)
	var color: Color = ATTACK_COLOR if attacking else PATH_COLOR
	var points: PackedVector2Array = PackedVector2Array([cell_center(_reach.start)])
	for cell: Vector2i in _reach.path_to(_hover):
		points.append(cell_center(cell))
	draw_polyline(points, color, 3.0, true)
	var end: Vector2 = cell_center(_hover)
	if attacking:
		# Crossed swords: the move ends in a battle.
		draw_line(end + Vector2(-8, -8), end + Vector2(8, 8), color, 3.0)
		draw_line(end + Vector2(8, -8), end + Vector2(-8, 8), color, 3.0)
	draw_circle(end + Vector2(0, -14), 8.0, Color(0, 0, 0, 0.7))
	draw_string(ThemeDB.fallback_font, end + Vector2(-8, -10), str(_reach.cost_to(_hover)), HORIZONTAL_ALIGNMENT_CENTER, 16, 12, color)


func _draw_army(army: ArmyState) -> void:
	var center: Vector2 = cell_center(army.pos.cell)
	var color: Color = owner_color(army.owner)
	var leader: UnitState = army.commander()
	var art: Texture2D = PlaceholderArt.texture("units", leader.def_id) if leader != null else null
	var radius: float = 12.0 if army.owner >= 0 else 10.0
	if army.id == selected_army:
		draw_circle(center, 15.0, SELECT_COLOR, false, 2.5)
	if art != null:
		draw_texture_rect(art, Rect2(center - Vector2(13, 13), Vector2(26, 26)), false)
	else:
		draw_circle(center, radius, color)
		draw_circle(center, radius, color.darkened(0.6), false, 2.0)
		var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
		var symbol: String = def.symbol if def != null else "?"
		draw_string(ThemeDB.fallback_font, center + Vector2(-12, 6), symbol, HORIZONTAL_ALIGNMENT_CENTER, 24, 15, color.darkened(0.75))
	# Unit count badge.
	var badge: Vector2 = center + Vector2(10, 10)
	draw_circle(badge, 7.5, Color(0.1, 0.1, 0.12))
	var count: String = str(army.units.size()) if army.units.size() < 100 else "99+"
	draw_string(ThemeDB.fallback_font, badge + Vector2(-9, 4), count, HORIZONTAL_ALIGNMENT_CENTER, 18, 9, Color.WHITE)

class_name WayPointers
extends Control
## Small cards near the edge of the map that point to what the player has beyond it, with how many tiles away it is. A click goes there. The selected
## army has one whenever it is out of sight; the nearest other army and the nearest site only when nothing of the player is on the screen at all.

const SIDE: float = 44.0
## Kept free at the edges of the screen, where the lists and bars are: left, top, right, bottom.
const FREE: PackedFloat32Array = [320.0, 150.0, 260.0, 130.0]
## How often they look anew, in seconds.
const EACH: float = 0.1

var map_view: MapView
var _wait: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not is_visible_in_tree():
		return
	_wait = EACH
	refresh()


## Shows the cards for where the camera stands now.
func refresh() -> void:
	var camera: Camera2D = get_viewport().get_camera_2d() if size.x > 0.0 else null
	var aims: Array[Aim] = aims_of(map_view, camera.global_position, size / camera.zoom) if camera != null and Game.core != null else ([] as Array[Aim])
	while get_child_count() < aims.size():
		add_child(Pointer.new(map_view))
	for index: int in get_child_count():
		var pointer: Pointer = get_child(index)
		pointer.visible = index < aims.size()
		if pointer.visible:
			pointer.show_aim(aims[index], camera, size)


## What is pointed to when the camera stands at [param middle] and sees [param seen] of the map (in its pixels).
static func aims_of(view: MapView, middle: Vector2, seen: Vector2) -> Array[Aim]:
	var state: GameState = Game.core.state
	var found: Array[Aim] = []
	if state.is_over() or state.current().is_ai:
		return found
	var screen: Rect2 = Rect2(middle - seen * 0.5, seen)
	var here: Vector2i = Vector2i((middle / MapView.TILE).floor())
	var chosen: ArmyState = state.get_army(view.selected_army)
	if chosen != null and chosen.pos.world == view.world_index and not screen.has_point(view.cell_center(chosen.pos.cell)):
		found.append(Aim.of_army(chosen, here))
	var army: ArmyState = null
	for other: ArmyState in state.armies_of(state.current().id):
		if other.pos.world != view.world_index:
			continue
		if screen.has_point(view.cell_center(other.pos.cell)):
			return found
		if other != chosen and (army == null or Bearings.gap(other.pos.cell, here) < Bearings.gap(army.pos.cell, here)):
			army = other
	var site: SiteState = null
	for other: SiteState in state.sites_of(state.current().id):
		if other.pos.world != view.world_index:
			continue
		if screen.has_point(view.cell_center(other.pos.cell)):
			return found
		if site == null or Bearings.gap(other.pos.cell, here) < Bearings.gap(site.pos.cell, here):
			site = other
	if army != null and chosen == null:
		found.append(Aim.of_army(army, here))
	if site != null and not found.any(func(aim: Aim) -> bool: return aim.pos.equals(site.pos)):
		found.append(Aim.of_site(site, here))
	return found


## Something of the player's beyond the edge.
class Aim:
	var pos: WorldPos
	var name: String = ""
	var picture: Texture2D
	var tiles: int = 0

	static func of_army(army: ArmyState, from: Vector2i) -> Aim:
		var aim: Aim = Aim.new()
		var def: UnitDef = Game.content.get_unit(army.face())
		aim.pos = army.pos
		aim.name = def.name if def != null else ""
		aim.picture = PlaceholderArt.smooth_texture("units", army.face())
		aim.tiles = Bearings.gap(army.pos.cell, from)
		return aim

	static func of_site(site: SiteState, from: Vector2i) -> Aim:
		var aim: Aim = Aim.new()
		aim.pos = site.pos
		aim.name = TownNames.of(Game.content, site)
		aim.picture = PlaceholderArt.smooth_texture("sites", site.def_id)
		aim.tiles = Bearings.gap(site.pos.cell, from)
		return aim


## One card, with an arrow on the side where the thing lies.
class Pointer:
	extends Control

	var _view: MapView
	var _aim: Aim
	var _way: Vector2 = Vector2.RIGHT
	var _hovered: bool = false

	func _init(view: MapView) -> void:
		_view = view
		size = Vector2(SIDE, SIDE)
		custom_minimum_size = size
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void:
			_hovered = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			_hovered = false
			queue_redraw())

	func show_aim(aim: Aim, camera: Camera2D, screen: Vector2) -> void:
		_aim = aim
		_way = (_view.to_global(_view.cell_center(aim.pos.cell)) - camera.global_position).normalized()
		var free: Rect2 = Rect2(FREE[0], FREE[1], maxf(screen.x - FREE[0] - FREE[2], SIDE), maxf(screen.y - FREE[1] - FREE[3], SIDE))
		# From the middle of the screen toward it, as far as the free part goes.
		var middle: Vector2 = free.get_center()
		var far: float = minf(free.size.x * 0.5 / maxf(absf(_way.x), 0.001), free.size.y * 0.5 / maxf(absf(_way.y), 0.001))
		position = (middle + _way * far - size * 0.5).round()
		tooltip_text = Lang.n("%s, %d tile away. Click to go there.", "%s, %d tiles away. Click to go there.", aim.tiles) % [aim.name, aim.tiles]
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and _aim != null:
			accept_event()
			_view.go_to(_aim.pos)

	func _draw() -> void:
		if _aim == null:
			return
		var middle: Vector2 = size * 0.5
		var gold: Color = Color(1.0, 0.85, 0.45)
		var side: Vector2 = _way.orthogonal()
		var tip: Vector2 = middle + _way * (SIDE * 0.5 + 14.0)
		draw_colored_polygon(PackedVector2Array([tip, middle + _way * (SIDE * 0.5 + 2.0) + side * 9.0, middle + _way * (SIDE * 0.5 + 2.0) - side * 9.0]), gold)
		draw_circle(middle, SIDE * 0.5, Color(0.1, 0.09, 0.08, 0.92 if _hovered else 0.8))
		if _aim.picture != null:
			draw_texture_rect(_aim.picture, Rect2(Vector2(6, 6), size - Vector2(12, 12)), false)
		draw_arc(middle, SIDE * 0.5, 0.0, TAU, 32, gold if _hovered else Color(gold, 0.7), 2.0, true)
		var font: Font = get_theme_default_font()
		var text: String = str(_aim.tiles)
		var at: Vector2 = Vector2(0.0, SIDE + 11.0) if _way.y < 0.5 else Vector2(0.0, -4.0)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, SIDE, 13, 4, Color.BLACK)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, SIDE, 13, Color.WHITE)

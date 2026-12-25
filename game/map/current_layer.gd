class_name CurrentLayer
extends Node2D
## The currents of the world shown, when it lies beneath a sea ([member WorldMap.currents]): water flowing the way it carries armies, as
## broad as each current is there. For every current a small picture tells the shader how far along it and how far from its middle each
## spot lies ([method _picture]); the flowing runs on the graphics card. The pictures are made one a frame, once for each world shown.

const SHADER: Shader = preload("res://game/map/current.gdshader")
## Points on a current's way for each tile, and how often its corners are rounded off.
const DETAIL: int = 3
const ROUNDING: int = 14
## Pixels of the picture for each tile, and how far (tiles) it goes on past a current's edge.
const PIXELS: int = 4
const MARGIN: float = 0.7
## Half the breadth of a current one tile broad, in tiles; its ends fade over this many tiles.
const HALF: float = 0.56
const FADE: float = 1.8

var _world: int = -1
var _of: WorldMap
## Currents whose picture is still to be made.
var _waiting: Array[WorldMap.Current] = []


func _ready() -> void:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("noise", BlendLayer.noise_texture())
	material = look
	set_process(false)


## Shows the currents of world [param world] of [param state].
func show_world(state: GameState, world: int) -> void:
	if _world == world and _of == state.worlds[world]:
		return
	_world = world
	_of = state.worlds[world]
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_waiting = _of.currents.duplicate()
	set_process(not _waiting.is_empty())


func _process(_delta: float) -> void:
	add_child(_drawn(_waiting[0]))
	_waiting.remove_at(0)
	set_process(not _waiting.is_empty())


func _drawn(lane: WorldMap.Current) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	var from: Vector2i = lane.cells[0]
	var to: Vector2i = lane.cells[0]
	for cell: Vector2i in lane.cells:
		from = from.min(cell)
		to = to.max(cell)
	var area: Rect2i = Rect2i(from, to - from + Vector2i.ONE).grow(2)
	sprite.texture = ImageTexture.create_from_image(_picture(lane, area))
	sprite.centered = false
	sprite.position = Vector2(area.position) * PlaceholderArt.MAP_TILE
	sprite.scale = Vector2.ONE * PlaceholderArt.MAP_TILE / PIXELS
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.use_parent_material = true
	return sprite


## A picture of the tiles in [param area]. Red: how far along [param lane] the nearest point of its middle is, in tiles; green: how far
## from it, 1 at the current's edge, less than 0 left of it; blue: half its breadth there, in tiles; alpha: 0 at its ends to 1.
static func _picture(lane: WorldMap.Current, area: Rect2i) -> Image:
	var size: Vector2i = area.size * PIXELS
	var nearest: PackedFloat32Array = PackedFloat32Array()
	nearest.resize(size.x * size.y)
	nearest.fill(INF)
	var values: PackedFloat32Array = PackedFloat32Array()
	values.resize(size.x * size.y * 4)
	for pixel: int in size.x * size.y:
		values[pixel * 4 + 1] = 9.0
	var way: Way = smooth(lane)
	var length: float = 0.0
	for index: int in range(1, way.points.size()):
		length += way.points[index].distance_to(way.points[index - 1])
	var along: float = 0.0
	for index: int in range(1, way.points.size()):
		var a: Vector2 = way.points[index - 1] - Vector2(area.position)
		var b: Vector2 = way.points[index] - Vector2(area.position)
		var step: Vector2 = b - a
		var long: float = maxf(step.length(), 0.0001)
		var reach: float = maxf(way.halves[index - 1], way.halves[index]) + MARGIN
		var low: Vector2i = Vector2i(((a.min(b) - Vector2.ONE * reach) * PIXELS).floor()).max(Vector2i.ZERO)
		var high: Vector2i = Vector2i(((a.max(b) + Vector2.ONE * reach) * PIXELS).ceil()).min(size - Vector2i.ONE)
		for y: int in range(low.y, high.y + 1):
			for x: int in range(low.x, high.x + 1):
				var off: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / PIXELS - a
				var part: float = clampf(off.dot(step) / (long * long), 0.0, 1.0)
				var away: Vector2 = off - step * part
				var distance: float = away.length()
				var pixel: int = y * size.x + x
				if distance > reach or distance >= nearest[pixel]:
					continue
				nearest[pixel] = distance
				var half: float = lerpf(way.halves[index - 1], way.halves[index], part)
				var here: float = along + long * part
				values[pixel * 4] = here
				values[pixel * 4 + 1] = distance / half * (-1.0 if step.cross(away) < 0.0 else 1.0)
				values[pixel * 4 + 2] = half
				values[pixel * 4 + 3] = clampf(minf(here, length - here) / FADE, 0.0, 1.0)
		along += long
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBAF, values.to_byte_array())


## The middle of a current with its corners rounded off, in tiles, and half its breadth at every point.
class Way:
	var points: PackedVector2Array = PackedVector2Array()
	var halves: PackedFloat32Array = PackedFloat32Array()


## [constant DETAIL] points a tile along [param lane], from the middle of its first tile to the middle of its last. Where it is broader on
## one side, its middle moves over to that side.
static func smooth(lane: WorldMap.Current) -> Way:
	var left: PackedFloat32Array = PackedFloat32Array()
	var right: PackedFloat32Array = PackedFloat32Array()
	left.resize(lane.cells.size())
	right.resize(lane.cells.size())
	for cell: Vector2i in lane.beside:
		var at: int = lane.beside[cell]
		var ahead: Vector2i = lane.cells[mini(at + 1, lane.cells.size() - 1)] - lane.cells[maxi(at - 1, 0)]
		if Vector2(ahead).cross(Vector2(cell - lane.cells[at])) < 0.0:
			left[at] = 1.0
		else:
			right[at] = 1.0
	var way: Way = Way.new()
	for index: int in lane.cells.size() - 1:
		var step: Vector2 = Vector2(lane.cells[index + 1] - lane.cells[index])
		for part: int in DETAIL:
			var here: Vector2 = Vector2(lane.cells[index]) + Vector2(0.5, 0.5) + step * part / DETAIL
			way.points.append(here + Vector2(-step.y, step.x) * (right[index] - left[index]) * 0.5)
			way.halves.append(HALF + (left[index] + right[index]) * 0.5)
	if lane.cells.is_empty():
		return way
	way.points.append(Vector2(lane.cells[-1]) + Vector2(0.5, 0.5))
	way.halves.append(HALF)
	for _round: int in ROUNDING:
		var points: PackedVector2Array = way.points.duplicate()
		var halves: PackedFloat32Array = way.halves.duplicate()
		for index: int in range(1, points.size() - 1):
			way.points[index] = points[index - 1] * 0.25 + points[index] * 0.5 + points[index + 1] * 0.25
			way.halves[index] = halves[index - 1] * 0.25 + halves[index] * 0.5 + halves[index + 1] * 0.25
	return way

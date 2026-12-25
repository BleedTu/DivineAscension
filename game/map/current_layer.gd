class_name CurrentLayer
extends Node2D
## The currents of the world shown, when it lies beneath a sea ([member WorldMap.currents]): each a winding band flowing the way it carries
## armies. Made once for each world shown; the flowing runs on the graphics card.

const SHADER: Shader = preload("res://game/map/current.gdshader")
const HALF_WIDTH: float = 25.0
## Points on the band for each tile, and over how many of them its ends fade.
const DETAIL: int = 6
const FADE: float = 9.0

var _world: int = -1
var _of: WorldMap


func _ready() -> void:
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("noise", BlendLayer.noise_texture())
	material = look


## Shows the currents of world [param world] of [param state].
func show_world(state: GameState, world: int) -> void:
	if _world == world and _of == state.worlds[world]:
		return
	_world = world
	_of = state.worlds[world]
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for lane: WorldMap.Current in _of.currents:
		var band: MeshInstance2D = MeshInstance2D.new()
		band.mesh = _band(lane.cells)
		band.use_parent_material = true
		add_child(band)


static func _band(cells: Array[Vector2i]) -> ArrayMesh:
	var points: PackedVector2Array = smooth(cells)
	var corners: PackedVector3Array = PackedVector3Array()
	var where: PackedVector2Array = PackedVector2Array()
	var fade: PackedColorArray = PackedColorArray()
	var along: float = 0.0
	for index: int in points.size():
		var way: Vector2 = (points[mini(index + 1, points.size() - 1)] - points[maxi(index - 1, 0)]).normalized()
		var side: Vector2 = way.orthogonal() * HALF_WIDTH
		along += points[index].distance_to(points[index - 1]) if index > 0 else 0.0
		var alpha: float = clampf(minf(index, points.size() - 1 - index) / FADE, 0.0, 1.0)
		for edge: float in [-1.0, 1.0] as Array[float]:
			var corner: Vector2 = points[index] + side * edge
			corners.append(Vector3(corner.x, corner.y, 0.0))
			where.append(Vector2(along, edge))
			fade.append(Color(1, 1, 1, alpha))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_TEX_UV] = where
	arrays[Mesh.ARRAY_COLOR] = fade
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


## The middle of the way over [param cells], its corners rounded: [constant DETAIL] points a tile.
static func smooth(cells: Array[Vector2i]) -> PackedVector2Array:
	var middles: PackedVector2Array = PackedVector2Array()
	for cell: Vector2i in cells:
		middles.append((Vector2(cell) + Vector2(0.5, 0.5)) * PlaceholderArt.MAP_TILE)
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in middles.size() - 1:
		var before: Vector2 = middles[maxi(index - 1, 0)]
		var after: Vector2 = middles[mini(index + 2, middles.size() - 1)]
		for part: int in DETAIL:
			points.append(middles[index].cubic_interpolate(middles[index + 1], before, after, part / float(DETAIL)))
	if not middles.is_empty():
		points.append(middles[-1])
	return points

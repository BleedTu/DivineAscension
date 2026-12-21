class_name CloudLayer
extends Node2D
## The clouds of a cloud world (terrain with "cloud" in data/terrain.json): soft, billowing and lit from above,
## over the world seen far below ([member WorldDef.below]), which the sky's haze veils between them and the
## clouds' shadows darken. When the clouds drift at the end of a month the old clouds fade into the new.
## Hidden on worlds without clouds.

const SHADER: Shader = preload("res://game/map/cloud_layer.gdshader")
## Mask pixels per tile, and how long drifting clouds take to fade into their new places, in seconds.
const DETAIL: int = 4
const CHANGE_SECONDS: float = 1.2

var _size: Vector2 = Vector2.ZERO
var _mask: Texture2D
var _change: float = 1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("noise", BlendLayer.noise_texture())
	look.set_shader_parameter("tile", float(MapView.TILE))
	material = look
	set_process(false)


## Shows the clouds of world [param def] ([param cloud]: [method mask], null for none), [param tiles] big, at once
## or (after they drifted) fading from where they were.
func show_clouds(def: WorldDef, cloud: Texture2D, tiles: Vector2i, fade: bool = false) -> void:
	var look: ShaderMaterial = material
	visible = cloud != null
	if cloud == null:
		_mask = null
		return
	look.set_shader_parameter("mask_before", _mask if fade and _mask != null else cloud)
	look.set_shader_parameter("mask", cloud)
	_mask = cloud
	_change = 0.0 if fade else 1.0
	look.set_shader_parameter("change", _change)
	set_process(fade)
	var size: Vector2 = Vector2(tiles) * MapView.TILE
	if size != _size:
		_size = size
		queue_redraw()
	look.set_shader_parameter("map_size", _size)
	var haze: Color = def.look.sky_bottom if def != null else Color.LIGHT_BLUE
	haze.a = def.look.haze if def != null else 0.0
	look.set_shader_parameter("haze_color", haze)


func _process(delta: float) -> void:
	_change = minf(_change + delta / CHANGE_SECONDS, 1.0)
	var look: ShaderMaterial = material
	look.set_shader_parameter("change", smoothstep(0.0, 1.0, _change))
	if _change >= 1.0:
		set_process(false)


func _draw() -> void:
	if _size != Vector2.ZERO:
		draw_rect(Rect2(Vector2.ZERO, _size), Color.WHITE)


## The cloud on every tile of [param map] ([method mask_of]).
static func mask(content: ContentDB, map: WorldMap) -> Image:
	var clouds: PackedFloat32Array = PackedFloat32Array()
	var lasting: PackedByteArray = PackedByteArray()
	var solid: PackedStringArray = _lasting(content, map)
	for terrain_id: String in map.palette:
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		clouds.append(terrain.cloud if terrain != null else 0.0)
		lasting.append(1 if terrain_id in solid else 0)
	var drifting: Array[Vector2i] = []
	for cloud: WorldMap.Drift in map.drifts:
		drifting.append_array(cloud.cells)
	return mask_of(map.tiles, map.width, map.height, clouds, lasting, drifting)


## The cloud on every tile of a map of [param tiles] (palette indexes, row by row, [param width] x [param height])
## at [constant DETAIL] pixels a tile, smoothed: red is lasting cloud, green drifting cloud ([param drifting] tiles
## whose terrain is not lasting), by the palette entry's cloud ([param clouds]; [param lasting]: 1 for lasting
## cloud); null when the map has no cloud. Touches nothing else, so it can be made on another thread.
static func mask_of(tiles: PackedByteArray, width: int, height: int, clouds: PackedFloat32Array, lasting: PackedByteArray,
		drifting: Array[Vector2i]) -> Image:
	var any: bool = false
	for value: float in clouds:
		any = any or value > 0.0
	if not any:
		return null
	var moving: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in drifting:
		moving[cell] = true
	var image: Image = Image.create(width, height, false, Image.FORMAT_RG8)
	any = false
	for index: int in width * height:
		var palette_index: int = tiles[index]
		var cloud: float = clouds[palette_index]
		if cloud <= 0.0:
			continue
		any = true
		var cell: Vector2i = Vector2i(index % width, floori(float(index) / width))
		if moving.has(cell) and lasting[palette_index] == 0:
			image.set_pixel(cell.x, cell.y, Color(0.0, cloud, 0.0))
		else:
			image.set_pixel(cell.x, cell.y, Color(cloud, 0.0, 0.0))
	if not any:
		return null
	image.resize(width * DETAIL, height * DETAIL, Image.INTERPOLATE_BILINEAR)
	return image


## The terrain of [param map]'s lasting cloud (its world's clouds generator), in a list for "in".
static func _lasting(content: ContentDB, map: WorldMap) -> PackedStringArray:
	var def: WorldDef = content.get_world(map.def_id)
	return PackedStringArray([def.clouds.solid]) if def != null and def.clouds != null else PackedStringArray()

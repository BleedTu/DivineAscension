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

var map_view: MapView
var _size: Vector2 = Vector2.ZERO
var _mask: ImageTexture
var _change: float = 1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("noise", BlendLayer.noise_texture())
	look.set_shader_parameter("tile", float(MapView.TILE))
	material = look
	set_process(false)


## Shows the clouds of the world shown, at once or (after they drifted) fading from where they were.
func refresh(fade: bool = false) -> void:
	var look: ShaderMaterial = material
	var state: GameState = Game.core.state if Game.core != null else null
	if state == null or map_view.world_index >= state.worlds.size():
		visible = false
		return
	var map: WorldMap = state.worlds[map_view.world_index]
	var def: WorldDef = Game.content.get_world(map.def_id)
	var image: Image = mask(Game.content, map)
	visible = image != null
	if image == null:
		return
	var fresh: ImageTexture = ImageTexture.create_from_image(image)
	look.set_shader_parameter("mask_before", _mask if fade and _mask != null else fresh)
	look.set_shader_parameter("mask", fresh)
	_mask = fresh
	_change = 0.0 if fade else 1.0
	look.set_shader_parameter("change", _change)
	set_process(fade)
	_size = Vector2(map.width, map.height) * MapView.TILE
	look.set_shader_parameter("map_size", _size)
	var haze: Color = def.look.sky_bottom if def != null else Color.LIGHT_BLUE
	haze.a = def.look.haze if def != null else 0.0
	look.set_shader_parameter("haze_color", haze)
	queue_redraw()


func _process(delta: float) -> void:
	_change = minf(_change + delta / CHANGE_SECONDS, 1.0)
	var look: ShaderMaterial = material
	look.set_shader_parameter("change", smoothstep(0.0, 1.0, _change))
	if _change >= 1.0:
		set_process(false)


func _draw() -> void:
	if _size != Vector2.ZERO:
		draw_rect(Rect2(Vector2.ZERO, _size), Color.WHITE)


## The cloud on every tile of [param map] at [constant DETAIL] pixels a tile, smoothed (red: lasting cloud,
## green: drifting cloud, by the terrain's "cloud"); null when the map has no cloud.
static func mask(content: ContentDB, map: WorldMap) -> Image:
	var image: Image = Image.create(map.width, map.height, false, Image.FORMAT_RG8)
	var drifting: Dictionary[Vector2i, bool] = {}
	for cloud: WorldMap.Drift in map.drifts:
		for cell: Vector2i in cloud.cells:
			drifting[cell] = true
	var lasting: PackedStringArray = _lasting(content, map)
	var any: bool = false
	for y: int in map.height:
		for x: int in map.width:
			var terrain: TerrainDef = content.get_terrain(map.terrain_at(Vector2i(x, y)))
			if terrain == null or terrain.cloud <= 0.0:
				continue
			any = true
			if drifting.has(Vector2i(x, y)) and not terrain.id in lasting:
				image.set_pixel(x, y, Color(0.0, terrain.cloud, 0.0))
			else:
				image.set_pixel(x, y, Color(terrain.cloud, 0.0, 0.0))
	if not any:
		return null
	image.resize(map.width * DETAIL, map.height * DETAIL, Image.INTERPOLATE_BILINEAR)
	return image


## The terrain of [param map]'s lasting cloud (its world's clouds generator), in a list for "in".
static func _lasting(content: ContentDB, map: WorldMap) -> PackedStringArray:
	var def: WorldDef = content.get_world(map.def_id)
	return PackedStringArray([def.clouds.solid]) if def != null and def.clouds != null else PackedStringArray()

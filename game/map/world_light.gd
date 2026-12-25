class_name WorldLight
extends Node
## The sky behind the shown world's map and the light on it, from the world's look in data/worlds.json
## ([WorldLook]): two full-screen passes, the sky ([constant SKY_LAYER], behind the map) and the light
## ([constant LIGHT_LAYER], over the map and under the interface). The default is always day; [method set_night]
## lets night fall (for rituals later, and the debug panel's preview).
##
## Glows come from a light map kept for each world ([LightMap], [method MapView.light_map]): each glowing terrain
## tile and lit site paints its colour into a small picture the light pass reads smoothly scaled.

const SKY_LAYER: int = -10
const LIGHT_LAYER: int = 1
## Seconds night takes to fall or lift.
const DUSK_SECONDS: float = 1.5
const SKY_SHADER: Shader = preload("res://game/map/sky.gdshader")
const LIGHT_SHADER: Shader = preload("res://game/map/world_light.gdshader")
## The light beneath a sea, with the look of its biomes' water ([DepthsLook]).
const DEPTHS_SHADER: Shader = preload("res://game/map/underwater.gdshader")

var map_view: MapView
var _sky: CanvasLayer
var _light: CanvasLayer
var _sky_material: ShaderMaterial
var _light_material: ShaderMaterial
var _night: float = 0.0
var _night_goal: float = 0.0
var _dark: ImageTexture
## The water of the world shown, kept while it is the same world ([method _show_depths]).
var _depths: DepthsLook
var _depths_of: WorldMap


func _ready() -> void:
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	_sky = _layer(SKY_LAYER, _sky_material)
	_light_material = ShaderMaterial.new()
	_light_material.shader = LIGHT_SHADER
	_light = _layer(LIGHT_LAYER, _light_material)
	var noise: ImageTexture = BlendLayer.noise_texture()
	_sky_material.set_shader_parameter("noise", noise)
	_light_material.set_shader_parameter("noise", noise)
	_sky_material.set_shader_parameter("tile", float(MapView.TILE))
	Game.game_started.connect(show_world)
	map_view.world_changed.connect(func(_world: int) -> void: show_world())
	map_view.light_changed.connect(_show_light)
	map_view.fog.changed.connect(_show_fog)


## Sets the sky and light of the world the map shows, and makes its light map.
func show_world() -> void:
	if Game.core == null or map_view.world_index >= Game.core.state.worlds.size():
		return
	var map: WorldMap = Game.core.state.worlds[map_view.world_index]
	var def: WorldDef = Game.content.get_world(map.def_id)
	var look: WorldLook = def.look if def != null else WorldLook.new()
	_sky_material.set_shader_parameter("top_color", look.sky_top)
	_sky_material.set_shader_parameter("bottom_color", look.sky_bottom)
	_sky_material.set_shader_parameter("cloud_color", look.clouds)
	_sky_material.set_shader_parameter("cloud_amount", look.cloud_amount)
	_sky_material.set_shader_parameter("sparks", look.sparks)
	_sky_material.set_shader_parameter("spark_color", look.spark_color)
	_set_light("", look.light)
	_set_light("night_", look.night_light())
	_show_depths(map, def)
	_show_light()


## Beneath a sea the light is that of its water.
func _show_depths(map: WorldMap, def: WorldDef) -> void:
	var sea: SeaDef = def.sea if def != null else null
	_light_material.shader = DEPTHS_SHADER if sea != null else LIGHT_SHADER
	if sea == null:
		return
	if _depths_of != map:
		_depths_of = map
		_depths = DepthsLook.of(sea, map)
	_light_material.set_shader_parameter("water_tint", _depths.tint)
	_light_material.set_shader_parameter("water_murk", _depths.murk)
	_light_material.set_shader_parameter("water_life", _depths.life)
	_light_material.set_shader_parameter("water_glimmer", _depths.glimmer)
	_light_material.set_shader_parameter("water_miasma", _depths.miasma)


## Gives the light pass the light map of the world shown (made on another thread: dark until it arrives).
func _show_light() -> void:
	var light_map: Texture2D = map_view.light_map()
	if light_map == null:
		if _dark == null:
			var black: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBAH)
			black.fill(Color(0, 0, 0, 1))
			_dark = ImageTexture.create_from_image(black)
		light_map = _dark
	_light_material.set_shader_parameter("light_map", light_map)


## Tells the light pass where the fog of war lies: the stars in it keep their own light.
func _show_fog() -> void:
	var explored: Texture2D = map_view.fog.explored_texture()
	_light_material.set_shader_parameter("explored", explored)
	_light_material.set_shader_parameter("fogged", 0.0 if explored == null else 1.0)


## Night falls ([param on]) or lifts, over [constant DUSK_SECONDS]; [param at_once] skips the fading.
func set_night(on: bool, at_once: bool = false) -> void:
	_night_goal = 1.0 if on else 0.0
	if at_once:
		_night = _night_goal


func is_night() -> bool:
	return _night_goal > 0.5


## Shows or hides the sky and the light (debug panel, benchmark).
func set_shown(on: bool) -> void:
	_sky.visible = on
	_light.visible = on


func is_shown() -> bool:
	return _light.visible


func _process(delta: float) -> void:
	if Game.core == null or not _light.visible:
		return
	_night = move_toward(_night, _night_goal, delta / DUSK_SECONDS)
	_light_material.set_shader_parameter("night", _night)
	_light_material.set_shader_parameter("shadows_shown", 1.0 if map_view.regions.vision == MapVision.LAND or not map_view.regions.visible else 0.0)
	var view: Transform2D = get_viewport().get_canvas_transform()
	var size: Vector2 = get_viewport().get_visible_rect().size
	var origin: Vector2 = view.affine_inverse() * Vector2.ZERO
	var map_size: Vector2 = map_view.world_size()
	var map_rect: Vector4 = Vector4(map_view.global_position.x, map_view.global_position.y, map_size.x, map_size.y)
	for material: ShaderMaterial in [_sky_material, _light_material]:
		material.set_shader_parameter("rect_size", size)
		material.set_shader_parameter("view_origin", origin)
		material.set_shader_parameter("view_scale", view.get_scale().x)
		material.set_shader_parameter("map_rect", map_rect)


func _set_light(prefix: String, light: WorldLook.Light) -> void:
	_light_material.set_shader_parameter(prefix + "tint", light.tint)
	_light_material.set_shader_parameter(prefix + "brightness", light.brightness)
	_light_material.set_shader_parameter(prefix + "saturation", light.saturation)
	_light_material.set_shader_parameter(prefix + "contrast", light.contrast)
	_light_material.set_shader_parameter(prefix + "shadows", light.shadows)
	_light_material.set_shader_parameter(prefix + "glow", light.glow)


func _layer(layer: int, material: ShaderMaterial) -> CanvasLayer:
	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.layer = layer
	add_child(canvas)
	var rect: ColorRect = ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = material
	canvas.add_child(rect)
	return canvas

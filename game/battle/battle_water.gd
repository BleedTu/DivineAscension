class_name BattleWater
extends RefCounted
## The water over a battlefield beneath the sea: that of the biome its ground belongs to ([member SeaDef.Biome.water]), as on the map
## ([DepthsLook]). Two sheets of it, one under the units and a much thinner one over them (battle_water.gdshader).

const SHADER: Shader = preload("res://game/battle/battle_water.gdshader")

## Under the units, and over them.
var below: ColorRect
var above: ColorRect


func _init() -> void:
	below = _sheet(0.0)
	below.show_behind_parent = true
	above = _sheet(1.0)


static func _sheet(over: float) -> ColorRect:
	var sheet: ColorRect = ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.visible = false
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("noise", BlendLayer.noise_texture())
	material.set_shader_parameter("over", over)
	sheet.material = material
	return sheet


## Shows the water that lies over ground of kind [param terrain_id]; none for ground that is not beneath the sea.
func show_over(content: ContentDB, terrain_id: String) -> void:
	var water: SeaDef.Water = water_over(content, terrain_id)
	for sheet: ColorRect in [below, above]:
		sheet.visible = water != null
		if water == null:
			continue
		var material: ShaderMaterial = sheet.material
		material.set_shader_parameter("murk", water.murk)
		material.set_shader_parameter("glimmer", water.glimmer)
		material.set_shader_parameter("haze", water.haze)
		material.set_shader_parameter("ripple", water.ripples)
		material.set_shader_parameter("shafts", water.shafts)
		material.set_shader_parameter("speck", water.specks)
		material.set_shader_parameter("pulse", water.pulse)
		material.set_shader_parameter("miasma", water.miasma)


## The field begins at [param origin] on a screen of [param size], with squares [param cell] wide, [param squares] of them.
func lay(size: Vector2, origin: Vector2, cell: float, squares: Vector2i) -> void:
	for sheet: ColorRect in [below, above]:
		var material: ShaderMaterial = sheet.material
		material.set_shader_parameter("rect_size", size)
		material.set_shader_parameter("origin", origin)
		material.set_shader_parameter("cell", cell)
		material.set_shader_parameter("squares", Vector2(squares))


static func water_over(content: ContentDB, terrain_id: String) -> SeaDef.Water:
	for world: WorldDef in content.worlds.values():
		var biome: SeaDef.Biome = world.sea.biome_of(terrain_id) if world.sea != null else null
		if biome != null:
			return biome.water
	return null

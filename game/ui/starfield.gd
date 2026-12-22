class_name Starfield
extends ColorRect
## A black universe of twinkling stars and drifting nebulae covering the screen ([code]starfield.gdshader[/code]): behind the
## windows ([ModalPanel]), hiding the game world while one is open.

const SHADER: Shader = preload("res://game/ui/starfield.gdshader")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.BLACK
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("noise", BlendLayer.noise_texture())
	material = look

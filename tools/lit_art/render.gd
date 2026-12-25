extends SceneTree
## Renders the lit map art: every picture tools/lit_art/pictures.py lays out, modelled and lit by lit_art.gdshader, three times as large as
## it is used, as raw pixels for finish.py. tools/lit_art.sh runs all of it. Needs a graphics card (not --headless).
##   "$GODOT" --path . -s res://tools/lit_art/render.gd --resolution 200x200 -- <pictures.json> <out folder> [names beginning with ...]

const LARGE: int = 1056
## Most things one picture may hold (the shader's arrays).
const MOST: int = 14


func _initialize() -> void:
	await _render()


func _render() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(arguments[0]))
	if not parsed is Dictionary:
		print("cannot read %s" % arguments[0])
		quit(1)
		return
	var pictures: Dictionary = parsed
	var port: SubViewport = SubViewport.new()
	port.size = Vector2i(LARGE, LARGE)
	port.transparent_bg = true
	port.disable_3d = true
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(port)
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = load("res://tools/lit_art/lit_art.gdshader")
	var canvas: ColorRect = ColorRect.new()
	canvas.size = Vector2(LARGE, LARGE)
	canvas.material = look
	port.add_child(canvas)
	var made: int = 0
	for key: Variant in pictures:
		var picture_name: String = str(key)
		if not _wanted(picture_name, arguments.slice(2)):
			continue
		var picture: Dictionary = DictRead.get_dict(pictures, picture_name)
		var where: PackedVector4Array = PackedVector4Array()
		var what: PackedVector4Array = PackedVector4Array()
		for entry: Variant in DictRead.get_array(picture, "items"):
			var item: Array = entry if entry is Array else []
			var numbers: PackedFloat32Array = PackedFloat32Array()
			for value: Variant in item:
				numbers.append(DictRead.to_float(value))
			where.append(Vector4(numbers[0], numbers[1], numbers[2], numbers[3]))
			what.append(Vector4(numbers[4], numbers[5], numbers[6], numbers[7]))
		var count: int = where.size()
		if count > MOST:
			print("%s: more than %d things" % [picture_name, MOST])
			quit(1)
			return
		where.resize(MOST)
		what.resize(MOST)
		look.set_shader_parameter("kind", DictRead.get_int(picture, "kind"))
		look.set_shader_parameter("count", count)
		look.set_shader_parameter("item_a", where)
		look.set_shader_parameter("item_b", what)
		look.set_shader_parameter("seed", DictRead.get_float(picture, "seed", 1.0))
		look.set_shader_parameter("wide", DictRead.get_float(picture, "wide", 4.0))
		for _frame: int in 3:
			await process_frame
		var image: Image = port.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		var file: FileAccess = FileAccess.open(arguments[1].path_join(picture_name + ".raw"), FileAccess.WRITE)
		file.store_buffer(image.get_data())
		file.close()
		made += 1
	print("rendered %d pictures" % made)
	quit()


## Whether [param picture_name] begins with one of [param beginnings] (none: every picture is wanted).
static func _wanted(picture_name: String, beginnings: PackedStringArray) -> bool:
	for beginning: String in beginnings:
		if picture_name.begins_with(beginning):
			return true
	return beginnings.is_empty()

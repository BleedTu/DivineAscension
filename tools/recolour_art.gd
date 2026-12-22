extends SceneTree
## Makes placeholder map art for a new terrain out of another terrain's pictures: every pixel keeps its light and
## shade and takes its colour from a blend between two colours. Real art saved under the same names replaces it.
##   "$GODOT" --headless --path . -s res://tools/recolour_art.gd -- --ground=desert:badlands --dark=4a1c10 --light=b8603a
##   --ground=<from>:<to>   assets/terrain/<from>.png becomes <to>.png
##   --decor=<from>:<to>    assets/decor/<from>_1.png ... (and _dense) become <to>_1.png ...; --count=<n> limits them (6)
##
## Responsible for: writing those files. Import them afterwards ("$GODOT" --headless --path . --import).

func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var dark: Color = Color.from_string("#" + (options["dark"] if options.has("dark") else "000000"), Color.BLACK)
	var light: Color = Color.from_string("#" + (options["light"] if options.has("light") else "ffffff"), Color.WHITE)
	var made: int = 0
	if options.has("ground"):
		var names: PackedStringArray = options["ground"].split(":")
		made += _recolour("res://assets/terrain/%s.png" % names[0], "res://assets/terrain/%s.png" % names[1], dark, light)
	if options.has("decor"):
		var names: PackedStringArray = options["decor"].split(":")
		for number: int in (options["count"].to_int() if options.has("count") else 6):
			made += _recolour("res://assets/decor/%s_%d.png" % [names[0], number + 1], "res://assets/decor/%s_%d.png" % [names[1], number + 1], dark, light)
		made += _recolour("res://assets/decor/%s_dense.png" % names[0], "res://assets/decor/%s_dense.png" % names[1], dark, light)
	print("%d pictures made" % made)
	quit(0 if made > 0 else 1)


## 1 when [param from] exists and was written to [param to] in the new colours.
func _recolour(from: String, to: String, dark: Color, light: Color) -> int:
	if not FileAccess.file_exists(from):
		return 0
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(from))
	image.convert(Image.FORMAT_RGBA8)
	# The picture's own range of light, without its darkest and brightest specks.
	var shades: PackedFloat32Array = PackedFloat32Array()
	for y: int in range(0, image.get_height(), 3):
		for x: int in range(0, image.get_width(), 3):
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.5:
				shades.append(pixel.get_luminance())
	shades.sort()
	if shades.is_empty():
		return 0
	var low: float = shades[floori(shades.size() * 0.02)]
	var high: float = maxf(shades[floori(shades.size() * 0.98)], low + 0.01)
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.0:
				var shade: Color = dark.lerp(light, clampf((pixel.get_luminance() - low) / (high - low), 0.0, 1.0))
				image.set_pixel(x, y, Color(shade, pixel.a))
	if from.contains("/terrain/"):
		image.convert(Image.FORMAT_RGB8)
	return 1 if image.save_png(ProjectSettings.globalize_path(to)) == OK else 0

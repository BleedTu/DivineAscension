extends SceneTree
## Writes guide images for artists to assets/templates/: transparent canvases of the right size with faint
## guide lines. Draw on a copy, delete the guides, save it under the content id. Run:
##   "$GODOT" --headless --path . -s res://tools/make_art_templates.gd
##
## unit_64.png     normal unit: feet line 2 px above the bottom, head line for a human (34 px), centre line
## unit_128.png    huge being: the same feet line and centre line, a human's height for scale
## unit_256.png    huge or enormous being (size 3 or 4) drawn in finer detail: the same lines
## item_64.png     item: the 40x40 area the drawing should stay inside, centred
## terrain_32.png  one map tile; site_28.png one site; battle_24.png one battlefield square

const OUT: String = "res://assets/templates"
const EDGE: Color = Color(1, 1, 1, 0.35)
const FEET: Color = Color(0.2, 1, 0.3, 0.8)
const HEAD: Color = Color(1, 0.3, 0.3, 0.8)
const GUIDE: Color = Color(0.4, 0.7, 1, 0.5)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_unit(64, "unit_64")
	_unit(128, "unit_128")
	_unit(256, "unit_256")
	var item: Image = _canvas(64)
	_box(item, Rect2i(12, 12, 40, 40), GUIDE)
	_save(item, "item_64")
	_save(_canvas(32), "terrain_32")
	_save(_canvas(28), "site_28")
	_save(_canvas(24), "battle_24")
	print("Templates written to %s" % OUT)
	quit()


func _unit(size: int, file_name: String) -> void:
	var image: Image = _canvas(size)
	var feet: int = size - 1 - int(PlaceholderArt.FOOT_SPACE)
	for x: int in size:
		image.set_pixel(x, feet, FEET)
		image.set_pixel(x, feet - 34, HEAD)
	for y: int in size:
		image.set_pixel(floori(size * 0.5), y, GUIDE)
	_save(image, file_name)


func _canvas(size: int) -> Image:
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	_box(image, Rect2i(0, 0, size, size), EDGE)
	return image


func _box(image: Image, box: Rect2i, color: Color) -> void:
	for x: int in range(box.position.x, box.end.x):
		image.set_pixel(x, box.position.y, color)
		image.set_pixel(x, box.end.y - 1, color)
	for y: int in range(box.position.y, box.end.y):
		image.set_pixel(box.position.x, y, color)
		image.set_pixel(box.end.x - 1, y, color)


func _save(image: Image, file_name: String) -> void:
	image.save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, file_name]))

extends SceneTree
## Cuts a sheet of map decorations into the files the map draws (assets/decor, see assets/README.md).
##
## The sheet is a grid of tile-sized cells (256 x 256 by default). Every cell with something in it becomes a
## grove: <terrain>_1.png, <terrain>_2.png, ... in reading order, then the same groves mirrored, numbered on.
## Each grove gets a margin of free space around its cell (--pad), so its trees may reach over the tiles around
## it, and is made to sit on the ground: a soft shadow on the ground where the trees meet it, falling to the
## lower right (the light comes from the upper left, mirrored groves included), and the trees darker towards
## their feet. The row given with --dense is kept whole as <terrain>_dense.png, the strip drawn inside big
## forests (left as drawn). Afterwards set mipmaps on in the new files' .import and import:
## "$G" --headless --path . --import
##
##   "$G" --headless --path . -s res://tools/cut_decor.gd -- --sheet=trees.png --terrain=forest --dense=3
##
## Options: --cell=256, --pad=48 (free space around each grove, in sheet pixels), --dense=<row, from 1>,
## --feet=<row> (move each piece up or down in its cell so its lowest solid pixel is on that row, for sheets
## whose pieces float in the middle of their cells), --no-mirror (keep the light on one side), --no-shadow (no
## ground shadow and no darker feet: for art that is shaded already), --out=res://assets/decor.
##
##   Hills: --sheet=hills.png --terrain=hills --feet=236 --no-mirror --no-shadow
##
## Instead of a sheet, --files=a.png,b.png,... takes one picture per piece (each one cell). --names=crater,ring,...
## names the pieces <terrain>_crater.png, ... instead of numbering them (for landmarks, data/terrain.json; no
## mirrored copies then).
##
##   Mountain peaks: --files=<9 pictures> --terrain=mountains --feet=236 --no-mirror --no-shadow
##   Landmarks:      --files=<7 pictures> --names=mesa,ring,... --terrain=mountains --feet=236 --no-shadow

const ALPHA_MIN: float = 0.1
## A pixel is part of a tree from this opacity on (for finding where trees meet the ground).
const SOLID: float = 0.5
## The shadow: how far it falls from where a tree meets the ground (sheet pixels), which way (right and a
## little down), how dark at most, and how soft (its map is shrunk this many times and grown back).
const SHADOW_LENGTH: int = 44
const SHADOW_SLOPE: float = 0.45
const SHADOW_ALPHA: float = 0.75
const SHADOW_SOFT: int = 6
## Trees are darker towards their feet: by this share at the very bottom, fading out over this many pixels up.
const FOOT_SHADE: float = 0.38
## Free pixels below a tree pixel that make ground (fewer are a gap between branches).
const GROUND_GAP: int = 16
const FOOT_RANGE: float = 56.0


func _init() -> void:
	var options: Dictionary[String, String] = {}
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var sheet_path: String = options["sheet"] if options.has("sheet") else ""
	var terrain_id: String = options["terrain"] if options.has("terrain") else ""
	var cell: int = int(options["cell"]) if options.has("cell") else 256
	var pad: int = int(options["pad"]) if options.has("pad") else 48
	var dense_row: int = int(options["dense"]) - 1 if options.has("dense") else -1
	var feet: int = int(options["feet"]) if options.has("feet") else -1
	var out_dir: String = options["out"] if options.has("out") else "res://assets/decor"
	var files: PackedStringArray = options["files"].split(",", false) if options.has("files") else PackedStringArray()
	var names: PackedStringArray = options["names"].split(",", false) if options.has("names") else PackedStringArray()
	var sheet: Image = _sheet_of(files, cell) if not files.is_empty() \
		else (Image.load_from_file(sheet_path) if not sheet_path.is_empty() else null)
	if sheet == null or terrain_id.is_empty() or cell < 8 or pad < 0:
		print("Usage: --sheet=<png or webp> | --files=<png>,<png>,... --terrain=<terrain id> [--names=<name>,...] [--cell=256] [--pad=48] [--dense=<row>] [--feet=<row>] [--no-mirror] [--no-shadow] [--out=res://assets/decor]")
		quit(1)
		return
	sheet.convert(Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	@warning_ignore("integer_division")
	var columns: int = sheet.get_width() / cell
	@warning_ignore("integer_division")
	var rows: int = sheet.get_height() / cell
	var written: PackedStringArray = PackedStringArray()
	var groves: Array[Image] = []
	for row: int in rows:
		if row == dense_row:
			var strip_name: String = "%s_dense.png" % terrain_id
			sheet.get_region(Rect2i(0, row * cell, columns * cell, cell)).save_png(out_dir.path_join(strip_name))
			written.append("%s (%d tiles wide)" % [strip_name, columns])
			continue
		for column: int in columns:
			var piece: Image = sheet.get_region(Rect2i(column * cell, row * cell, cell, cell))
			if _has_pixels(piece):
				groves.append(_on_feet(piece, feet) if feet >= 0 else piece)
	if not names.is_empty() and names.size() != groves.size():
		print("--names gives %d name(s) for %d piece(s)" % [names.size(), groves.size()])
		quit(1)
		return
	if not options.has("no-mirror") and names.is_empty():
		for index: int in groves.size():
			var mirrored: Image = groves[index].duplicate()
			mirrored.flip_x()
			groves.append(mirrored)
	for index: int in groves.size():
		var grove: Image = Image.create_empty(cell + pad * 2, cell + pad * 2, false, Image.FORMAT_RGBA8)
		grove.blit_rect(groves[index], Rect2i(Vector2i.ZERO, Vector2i(cell, cell)), Vector2i(pad, pad))
		if not options.has("no-shadow"):
			grove = _grounded(grove)
		var grove_name: String = "%s_%s.png" % [terrain_id, names[index] if not names.is_empty() else str(index + 1)]
		grove.save_png(out_dir.path_join(grove_name))
		written.append(grove_name)
	print("Cut %d picture(s) into %s: %s" % [written.size(), out_dir, ", ".join(written)])
	quit()


## The pictures [param files] side by side, one cell each (scaled to the cell if they are another size).
static func _sheet_of(files: PackedStringArray, cell: int) -> Image:
	var sheet: Image = Image.create_empty(cell * files.size(), cell, false, Image.FORMAT_RGBA8)
	for index: int in files.size():
		var picture: Image = Image.load_from_file(files[index])
		if picture == null:
			print("Cannot read %s" % files[index])
			return null
		picture.convert(Image.FORMAT_RGBA8)
		if picture.get_size() != Vector2i(cell, cell):
			picture.resize(cell, cell, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), Vector2i(index * cell, 0))
	return sheet


## [param piece] moved up or down so its lowest solid pixel is on row [param feet] (as far as it fits).
static func _on_feet(piece: Image, feet: int) -> Image:
	var lowest: int = -1
	var top: int = piece.get_height()
	for y: int in piece.get_height():
		for x: int in piece.get_width():
			if piece.get_pixel(x, y).a > SOLID:
				lowest = y
				top = mini(top, y)
				break
	if lowest < 0:
		return piece
	var shift: int = clampi(feet - lowest, -top, piece.get_height() - 1 - lowest)
	var moved: Image = Image.create_empty(piece.get_width(), piece.get_height(), false, Image.FORMAT_RGBA8)
	moved.blit_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), Vector2i(0, shift))
	return moved


static func _has_pixels(piece: Image) -> bool:
	for y: int in range(0, piece.get_height(), 2):
		for x: int in range(0, piece.get_width(), 2):
			if piece.get_pixel(x, y).a > ALPHA_MIN:
				return true
	return false


## [param grove] with its trees darker towards their feet and a soft shadow on the ground below them.
static func _grounded(grove: Image) -> Image:
	var width: int = grove.get_width()
	var height: int = grove.get_height()
	var shadow: PackedFloat32Array = PackedFloat32Array()
	shadow.resize(width * height)
	var shaded: Image = grove.duplicate()
	for x: int in width:
		# Up each column: how far each tree pixel is above the ground. A tree meets the ground where at least
		# GROUND_GAP free pixels lie below it; a smaller gap (between branch tips) belongs to the tree.
		var above_ground: float = 0.0
		var free_below: int = GROUND_GAP
		for y: int in range(height - 1, -1, -1):
			var colour: Color = grove.get_pixel(x, y)
			if colour.a < SOLID:
				free_below += 1
				continue
			if free_below >= GROUND_GAP:
				above_ground = 0.0
				_cast(shadow, width, height, x, y)
			else:
				above_ground += free_below + 1.0
			free_below = 0
			var shade: float = 1.0 - FOOT_SHADE * clampf(1.0 - above_ground / FOOT_RANGE, 0.0, 1.0)
			shaded.set_pixel(x, y, Color(colour.r * shade, colour.g * shade, colour.b * shade, colour.a))
	# Soften the shadow: shrink its map and grow it back smoothly.
	var map: Image = Image.create_empty(width, height, false, Image.FORMAT_RF)
	for y: int in height:
		for x: int in width:
			map.set_pixel(x, y, Color(minf(shadow[y * width + x], 1.0), 0, 0))
	@warning_ignore("integer_division")
	map.resize(width / SHADOW_SOFT, height / SHADOW_SOFT, Image.INTERPOLATE_LANCZOS)
	map.resize(width, height, Image.INTERPOLATE_CUBIC)
	# The trees over their shadow.
	var out: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for y: int in height:
		for x: int in width:
			var tree: Color = shaded.get_pixel(x, y)
			var dark: float = clampf(map.get_pixel(x, y).r, 0.0, 1.0) * SHADOW_ALPHA
			var alpha: float = tree.a + dark * (1.0 - tree.a)
			if alpha <= 0.0:
				continue
			var keep: float = tree.a / alpha
			out.set_pixel(x, y, Color(tree.r * keep, tree.g * keep, tree.b * keep, alpha))
	return out


## Lays a shadow streak on the ground from where a tree meets it at ([param x], [param y]), towards the lower
## right, fading with distance.
static func _cast(shadow: PackedFloat32Array, width: int, height: int, x: int, y: int) -> void:
	for step: int in SHADOW_LENGTH:
		var sx: int = x + step
		var sy: int = y + 1 + roundi(step * SHADOW_SLOPE)
		if sx >= width or sy >= height:
			return
		var index: int = sy * width + sx
		shadow[index] += 0.5 * (1.0 - float(step) / SHADOW_LENGTH)

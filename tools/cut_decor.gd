extends SceneTree
## Cuts a sheet of map decorations into the files the map draws (assets/decor, see assets/README.md).
##
## The sheet is a grid of tile-sized cells (256 x 256 by default): every cell with something in it becomes
## <terrain>_1.png, <terrain>_2.png, ... in reading order; the row given with --dense is kept whole, as
## <terrain>_dense.png, the strip drawn inside big forests. Empty cells are skipped. Afterwards import:
## "$G" --headless --path . --import
##
##   "$G" --headless --path . -s res://tools/cut_decor.gd -- --sheet=trees.png --terrain=forest --dense=3
##
## Options: --cell=256 (cell size in pixels), --dense=<row, counted from 1> (none by default),
## --out=res://assets/decor.

const ALPHA_MIN: float = 0.1


func _init() -> void:
	var options: Dictionary[String, String] = {}
	for arg: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var sheet_path: String = options["sheet"] if options.has("sheet") else ""
	var terrain_id: String = options["terrain"] if options.has("terrain") else ""
	var cell: int = int(options["cell"]) if options.has("cell") else 256
	var dense_row: int = int(options["dense"]) - 1 if options.has("dense") else -1
	var out_dir: String = options["out"] if options.has("out") else "res://assets/decor"
	var sheet: Image = Image.load_from_file(sheet_path) if not sheet_path.is_empty() else null
	if sheet == null or terrain_id.is_empty() or cell < 8:
		print("Usage: --sheet=<png or webp> --terrain=<terrain id> [--cell=256] [--dense=<row>] [--out=res://assets/decor]")
		quit(1)
		return
	sheet.convert(Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	@warning_ignore("integer_division")
	var columns: int = sheet.get_width() / cell
	@warning_ignore("integer_division")
	var rows: int = sheet.get_height() / cell
	var written: PackedStringArray = PackedStringArray()
	var number: int = 0
	for row: int in rows:
		if row == dense_row:
			var strip: Image = sheet.get_region(Rect2i(0, row * cell, columns * cell, cell))
			var strip_name: String = "%s_dense.png" % terrain_id
			strip.save_png(out_dir.path_join(strip_name))
			written.append("%s (%d tiles wide)" % [strip_name, columns])
			continue
		for column: int in columns:
			var piece: Image = sheet.get_region(Rect2i(column * cell, row * cell, cell, cell))
			if not _has_pixels(piece):
				continue
			number += 1
			var piece_name: String = "%s_%d.png" % [terrain_id, number]
			piece.save_png(out_dir.path_join(piece_name))
			written.append(piece_name)
	print("Cut %d picture(s) into %s: %s" % [written.size(), out_dir, ", ".join(written)])
	quit()


static func _has_pixels(piece: Image) -> bool:
	for y: int in range(0, piece.get_height(), 2):
		for x: int in range(0, piece.get_width(), 2):
			if piece.get_pixel(x, y).a > ALPHA_MIN:
				return true
	return false

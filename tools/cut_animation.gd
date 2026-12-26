extends SceneTree
## Turns an animated GIF of a unit's attack into the files the battle replay plays (assets/README.md):
##   assets/units/<id>_attack_anim.png   the frames side by side, each as large as the unit's sprite
##   assets/units/<id>_attack_anim.json  how long each frame shows (seconds) and the release frame
##   assets/units/<id>_attack.png        the release frame, the unit's attack pose wherever one still picture
##                                       is shown (and checked by tools/fit_sprite.gd)
## The release frame is when the blow lands or the spell leaves the hand: the hit shows then. By default it is
## the frame held longest after the first (artists pause on it); --release=N (counted from 0) sets it.
## The first frame should be the standing pose: the animation starts from it.
## --idle=<file.png> copies the unit's standing picture too (assets/units/<id>.png). --flip mirrors everything: the game's units
## face right, for art that faces left.
##
##   "$G" --headless --path . -s res://tools/cut_animation.gd -- --gif=cast.gif --unit=chronomancer
##
## --extended=<file.gif> --offset=x,y takes the frames from a GIF with room around the sprite (the same animation, each frame larger), with
## the sprite's own canvas at x,y in it: swings and thrusts are not cut then. The still pose comes from --gif.
## --every=2 keeps only every second frame of any strip: enough for a big, long one, which plays faster in battle than it is drawn.
## --cast writes <id>_cast_anim instead, for a unit that moves differently when it casts a spell (no still pose then).
## --effect=<id> instead of --unit makes a shot or a splash (assets/effects/, see EffectArt) from --gif or a still --png:
## --squares=<n> how many battlefield squares it is wide, --stretch to show all frames in one flight; what flies must point right.
## A part of the picture and only some frames of it: --crop=x,y,width,height and --frames=16-27; --beam for a ray from the one to the other,
## --from=0.45,-0.2 for where on the unit's card it leaves (see EffectArt).
##
##   "$G" --headless --path . -s res://tools/cut_animation.gd -- --gif=glob.gif --effect=acid_glob --squares=0.6 --flip
##
## Then: tools/fit_sprite.gd --unit=<id> --fix (moves every frame with the sprite) and "$G" --headless --path . --import.
## A strip wider than graphics cards take ([constant MOST_WIDTH]) keeps only every second frame (or third, ...), each
## shown for as long as the ones it stands for; always the first and the release frame.
## Reads GIF itself (Godot cannot): global and local colour tables, transparency, the three ways a frame is
## cleared before the next, interlaced frames.

const OUT_DIR: String = "res://assets/units"
## The widest picture every graphics card takes, in pixels.
const MOST_WIDTH: int = 16384


func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var gif_path: String = options["gif"] if options.has("gif") else ""
	var unit_id: String = options["unit"] if options.has("unit") else ""
	if options.has("effect"):
		quit(0 if _cut_effect(options) else 1)
		return
	if gif_path.is_empty() or unit_id.is_empty():
		print("Usage: --gif=<file.gif> --unit=<unit id> [--release=<frame, from 0>] [--idle=<file.png>] [--flip]")
		quit(1)
		return
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(gif_path)
	var animation: Gif = Gif.decode(bytes)
	if animation == null or animation.frames.is_empty():
		print("Cannot read %s as an animated GIF" % gif_path)
		quit(1)
		return
	if options.has("flip"):
		for frame: Image in animation.frames:
			frame.flip_x()
	var release: int = int(options["release"]) if options.has("release") else animation.longest_hold()
	release = clampi(release, 0, animation.frames.size() - 1)
	var size: Vector2i = animation.frames[0].get_size()
	var every: int = maxi(int(options["every"]) if options.has("every") else 1, ceili(size.x * animation.frames.size() / float(MOST_WIDTH)))
	release = animation.thin(every, release)
	var drawn: Array[Image] = animation.frames
	var wide: Vector2i = size
	if options.has("extended"):
		var larger: Gif = Gif.decode(FileAccess.get_file_as_bytes(options["extended"]))
		if larger == null or larger.frames.size() != animation.frames.size():
			print("%s: %s does not have the same frames" % [unit_id, options["extended"]])
			quit(1)
			return
		drawn = larger.frames
		wide = drawn[0].get_size()
	var strip: Image = Image.create_empty(wide.x * drawn.size(), wide.y, false, Image.FORMAT_RGBA8)
	for index: int in drawn.size():
		strip.blit_rect(drawn[index], Rect2i(Vector2i.ZERO, wide), Vector2i(index * wide.x, 0))
	var base: String = ProjectSettings.globalize_path(OUT_DIR.path_join(unit_id))
	if options.has("idle"):
		var standing: Image = Image.load_from_file(options["idle"])
		if standing == null or standing.get_size() != size:
			print("%s: %s must be %dx%d like the animation" % [unit_id, options["idle"], size.x, size.y])
			quit(1)
			return
		standing.convert(Image.FORMAT_RGBA8)
		if options.has("flip"):
			standing.flip_x()
		standing.save_png(base + ".png")
	var suffix: String = AttackAnimation.CAST_SUFFIX if options.has("cast") else AttackAnimation.SUFFIX
	strip.save_png(base + suffix + ".png")
	if not options.has("cast"):
		animation.frames[release].save_png(base + PlaceholderArt.ATTACK_POSE + ".png")
	var timing: FileAccess = FileAccess.open(base + suffix + ".json", FileAccess.WRITE)
	var told: Dictionary = {"delays": animation.delays, "release": release}
	if options.has("extended"):
		told["frame"] = [wide.x, wide.y]
		told["offset"] = [options["offset"].get_slice(",", 0).to_int(), options["offset"].get_slice(",", 1).to_int()]
		told["sprite"] = size.x
	timing.store_string(JSON.stringify(told, "\t") + "\n")
	timing.close()
	var total: float = 0.0
	for delay: float in animation.delays:
		total += delay
	print("%s: %d frames of %dx%d, %.2f s, release on frame %d; wrote %s%s.png/.json%s" % [
		unit_id, animation.frames.size(), size.x, size.y, total, release, unit_id, suffix,
		"" if options.has("cast") else " and %s_attack.png" % unit_id])
	quit()


## Writes the strip and the timing of an effect (assets/effects/).
func _cut_effect(options: Dictionary[String, String]) -> bool:
	var pictures: Gif = null
	if options.has("gif"):
		pictures = Gif.decode(FileAccess.get_file_as_bytes(options["gif"]))
	elif options.has("png"):
		var still: Image = Image.load_from_file(options["png"])
		if still != null:
			still.convert(Image.FORMAT_RGBA8)
			pictures = Gif.new()
			pictures.frames = [still]
			pictures.delays = [1.0]
	if pictures == null or pictures.frames.is_empty():
		print("Cannot read the picture of effect %s" % options["effect"])
		return false
	if options.has("frames"):
		# Only these frames, "16-27", counted from 0.
		var first: int = options["frames"].get_slice("-", 0).to_int()
		var last: int = options["frames"].get_slice("-", 1).to_int()
		pictures.frames = pictures.frames.slice(first, last + 1)
		pictures.delays = pictures.delays.slice(first, last + 1)
	if options.has("crop"):
		# Only this part of them, "x,y,width,height".
		var part: PackedStringArray = options["crop"].split(",")
		for index: int in pictures.frames.size():
			pictures.frames[index] = pictures.frames[index].get_region(Rect2i(part[0].to_int(), part[1].to_int(), part[2].to_int(), part[3].to_int()))
	var size: Vector2i = pictures.frames[0].get_size()
	var side: int = maxi(size.x, size.y)
	var strip: Image = Image.create_empty(side * pictures.frames.size(), side, false, Image.FORMAT_RGBA8)
	for index: int in pictures.frames.size():
		var frame: Image = pictures.frames[index]
		if options.has("flip"):
			frame.flip_x()
		strip.blit_rect(frame, Rect2i(Vector2i.ZERO, size), Vector2i(index * side + roundi((side - size.x) * 0.5), roundi((side - size.y) * 0.5)))
	var base: String = ProjectSettings.globalize_path("res://assets/effects").path_join(options["effect"])
	DirAccess.make_dir_recursive_absolute(base.get_base_dir())
	strip.save_png(base + ".png")
	var data: Dictionary = {"delays": pictures.delays, "squares": options["squares"].to_float() if options.has("squares") else 1.0}
	if options.has("stretch"):
		data["stretch"] = true
	if options.has("beam"):
		data["beam"] = true
	if options.has("from"):
		data["from"] = [options["from"].get_slice(",", 0).to_float(), options["from"].get_slice(",", 1).to_float()]
	var timing: FileAccess = FileAccess.open(base + ".json", FileAccess.WRITE)
	timing.store_string(JSON.stringify(data, "\t") + "\n")
	timing.close()
	print("%s: %d frames of %dx%d" % [options["effect"], pictures.frames.size(), side, side])
	return true


## A decoded GIF: every frame as the whole picture at that moment, and how long it shows (seconds).
class Gif:
	var frames: Array[Image] = []
	var delays: Array[float] = []


	## Keeps every [param step]th frame, counted from [param release] so that one stays, and the first; the kept ones
	## show for the dropped ones too. Returns where the release frame is now.
	func thin(step: int, release: int) -> int:
		if step <= 1:
			return release
		var kept: Array[Image] = []
		var times: Array[float] = []
		var at: int = 0
		for index: int in frames.size():
			if index == 0 or (index - release) % step == 0:
				if index == release:
					at = kept.size()
				kept.append(frames[index])
				times.append(0.0)
			times[-1] += delays[index]
		frames = kept
		delays = times
		return at

	## The frame after the first that shows longest (the first is often held as the standing pose).
	func longest_hold() -> int:
		var best: int = mini(1, frames.size() - 1)
		for index: int in range(1, delays.size()):
			if delays[index] > delays[best]:
				best = index
		return best

	static func decode(data: PackedByteArray) -> Gif:
		if data.size() < 13 or data.slice(0, 3).get_string_from_ascii() != "GIF":
			return null
		var gif: Gif = Gif.new()
		var width: int = data.decode_u16(6)
		var height: int = data.decode_u16(8)
		var packed: int = data[10]
		var at: int = 13
		var global: PackedColorArray = PackedColorArray()
		if packed & 0x80:
			var entries: int = 1 << ((packed & 7) + 1)
			global = _palette(data, at, entries)
			at += entries * 3
		var canvas: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
		var transparent: int = -1
		var delay: float = 0.1
		var disposal: int = 0
		while at < data.size():
			var block: int = data[at]
			at += 1
			if block == 0x3B:
				break
			if block == 0x21:
				var label: int = data[at]
				at += 1
				if label == 0xF9:
					var flags: int = data[at + 1]
					disposal = (flags >> 2) & 7
					var hundredths: int = data.decode_u16(at + 2)
					delay = (hundredths if hundredths > 0 else 10) / 100.0
					transparent = data[at + 4] if flags & 1 else -1
				at = _skip_blocks(data, at)
				continue
			if block != 0x2C:
				return gif if not gif.frames.is_empty() else null
			var left: int = data.decode_u16(at)
			var top: int = data.decode_u16(at + 2)
			var frame_width: int = data.decode_u16(at + 4)
			var frame_height: int = data.decode_u16(at + 6)
			var frame_flags: int = data[at + 8]
			at += 9
			var palette: PackedColorArray = global
			if frame_flags & 0x80:
				var local_entries: int = 1 << ((frame_flags & 7) + 1)
				palette = _palette(data, at, local_entries)
				at += local_entries * 3
			var minimum: int = data[at]
			at += 1
			var compressed: PackedByteArray = PackedByteArray()
			while at < data.size() and data[at] != 0:
				var length: int = data[at]
				compressed.append_array(data.slice(at + 1, at + 1 + length))
				at += length + 1
			at += 1
			var indices: PackedByteArray = _lzw(compressed, minimum, frame_width * frame_height)
			var before: Image = canvas.duplicate() if disposal == 3 else null
			var rows: PackedInt32Array = _row_order(frame_height, frame_flags & 0x40 != 0)
			for row: int in frame_height:
				var y: int = top + rows[row]
				for x: int in frame_width:
					var index: int = indices[row * frame_width + x] if row * frame_width + x < indices.size() else 0
					if index == transparent or index >= palette.size() or left + x >= width or y >= height:
						continue
					canvas.set_pixel(left + x, y, palette[index])
			gif.frames.append(canvas.duplicate())
			gif.delays.append(delay)
			# Clear the frame before the next as the file asks: to transparent (2) or as it was before (3).
			if disposal == 2:
				canvas.fill_rect(Rect2i(left, top, frame_width, frame_height), Color(0, 0, 0, 0))
			elif disposal == 3 and before != null:
				canvas = before
			transparent = -1
			delay = 0.1
			disposal = 0
		return gif

	static func _palette(data: PackedByteArray, at: int, entries: int) -> PackedColorArray:
		var colours: PackedColorArray = PackedColorArray()
		for entry: int in entries:
			colours.append(Color8(data[at + entry * 3], data[at + entry * 3 + 1], data[at + entry * 3 + 2]))
		return colours

	static func _skip_blocks(data: PackedByteArray, at: int) -> int:
		var here: int = at
		while here < data.size() and data[here] != 0:
			here += data[here] + 1
		return here + 1

	## Where each stored row goes: in order, or for an interlaced frame every 8th from 0, every 8th from 4,
	## every 4th from 2, every 2nd from 1.
	static func _row_order(height: int, interlaced: bool) -> PackedInt32Array:
		var order: PackedInt32Array = PackedInt32Array()
		if not interlaced:
			for row: int in height:
				order.append(row)
			return order
		for pass_rule: Vector2i in [Vector2i(0, 8), Vector2i(4, 8), Vector2i(2, 4), Vector2i(1, 2)]:
			var row: int = pass_rule.x
			while row < height:
				order.append(row)
				row += pass_rule.y
		return order

	## GIF's LZW: codes of growing width (up to 12 bits), a clear code and an end code.
	static func _lzw(compressed: PackedByteArray, minimum: int, expected: int) -> PackedByteArray:
		var out: PackedByteArray = PackedByteArray()
		var clear: int = 1 << minimum
		var end: int = clear + 1
		var prefix: PackedInt32Array = PackedInt32Array()
		var suffix: PackedByteArray = PackedByteArray()
		var first: PackedByteArray = PackedByteArray()
		prefix.resize(4096)
		suffix.resize(4096)
		first.resize(4096)
		for code: int in clear:
			prefix[code] = -1
			suffix[code] = code
			first[code] = code
		var next: int = end + 1
		var width: int = minimum + 1
		var previous: int = -1
		var bits: int = 0
		var held: int = 0
		var stack: PackedByteArray = PackedByteArray()
		for byte: int in compressed:
			held |= byte << bits
			bits += 8
			while bits >= width:
				var code: int = held & ((1 << width) - 1)
				held >>= width
				bits -= width
				if code == clear:
					next = end + 1
					width = minimum + 1
					previous = -1
					continue
				if code == end:
					return out
				var current: int = code
				stack.clear()
				if code >= next:
					# The code being defined right now: the previous string plus its own first byte.
					if previous < 0:
						return out
					stack.append(first[previous])
					current = previous
				while current >= 0:
					stack.append(suffix[current])
					current = prefix[current]
				for index: int in range(stack.size() - 1, -1, -1):
					out.append(stack[index])
				if previous >= 0 and next < 4096:
					prefix[next] = previous
					suffix[next] = stack[stack.size() - 1]
					first[next] = first[previous]
					next += 1
					if next == (1 << width) and width < 12:
						width += 1
				previous = code
				if out.size() >= expected:
					return out
		return out

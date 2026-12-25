extends SceneTree
## Checks that unit sprites show whole in every card the game draws them in (world map, army list, battle at
## several zooms; idle and attack pose; facing right and left), with the same maths the game draws with
## ([method PlaceholderArt.shown_in_card]), and can move them into place. Run:
##   "$GODOT" --headless --path . -s res://tools/fit_sprite.gd -- --unit=dawn_swordsman
##   --unit=a,b       these units (default: every unit with art in assets/units)
##   --fix            first move both poses (and every frame of an attack animation) by the same offset: the feet onto the last row above the free space
##                    (row 61 of 64), the standing figure to the middle, then up to 4 px aside if that cuts fewer
##                    pixels of the attack pose. Overwrites the PNGs (they are in git); run Godot's import after. Also
##                    gives a unit whose picture is bigger than its size the size its picture asks for in
##                    data/units.json: 128 px = 2 x 2 squares, 256 px = 4 x 4, one more for a flying unit that fills
##                    its picture (PlaceholderArt.squares_for).
##   --sheet=out.png  also draw a contact sheet: a row per card, columns idle right, idle left, attack right,
##                    attack left; a green frame where all shows, red where something is cut. The attack pose
##                    shows only in battle, where it may reach into the next squares (drawn darker).
##
## Prints "fits" or what is cut (or that the unit's size is too small for its picture), where and by how many art pixels, so the picture only needs a look when flagged.
## Reads the PNG files directly: new art needs no import first.
##
## Responsible for: fitting unit art to the game's cards. Changes files only with --fix or --sheet.

## Cards a sprite is drawn in: name, side of the card in screen pixels, battle (has a health bar, faces
## either way). Battle cards follow the zoom: the opening zoom and the closest one, and a far one.
const BATTLE_CELLS: Array[float] = [20.0, 36.0, 90.0]
## A cut smaller than this, in art pixels, is ignored (smooth scaling blurs the last pixel anyway).
const TOLERANCE: float = 0.75
const SHEET_ZOOM: int = 2
## How far --fix may move the standing figure from the middle to save the attack pose from cuts, in art pixels.
const MAX_ASIDE: int = 4

var content: ContentDB
## The highest drawn row of the unit's attack animation, if it has one (-1 if not): the game draws every pose
## small enough for it too ([method PlaceholderArt.figure_top]).
var strip_top: int = -1


class Card:
	var name: String = ""
	var size: Vector2 = Vector2.ZERO
	## Width of the health bar left of the sprite (battle only).
	var bar: float = 0.0
	var fill: float = 1.0
	## Battle cards show the attack pose (reaching into the next squares) and face either way.
	var battle: bool = false


func _initialize() -> void:
	var options: Dictionary[String, String] = {}
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	content = ContentDB.load_from_dir()
	var units: PackedStringArray = options["unit"].split(",", false) if options.has("unit") else _units_with_art()
	var problems: int = 0
	for unit_id: String in units:
		var def: UnitDef = content.get_unit(unit_id)
		if def == null:
			print("%s: no such unit in data/units.json" % unit_id)
			problems += 1
			continue
		var idle: Image = _load(PlaceholderArt.path_of("units", unit_id))
		if idle == null:
			print("%s: no art (assets/units/%s.png)" % [unit_id, unit_id])
			continue
		var attack: Image = _load(PlaceholderArt.path_of("units", unit_id + PlaceholderArt.ATTACK_POSE))
		if attack != null and attack.get_size() != idle.get_size():
			print("%s: the attack pose is %s, the standing sprite %s: they must be the same size" % [unit_id,
				attack.get_size(), idle.get_size()])
			problems += 1
			continue
		var strips: Dictionary[String, Image] = {}
		for suffix: String in [AttackAnimation.SUFFIX, AttackAnimation.CAST_SUFFIX]:
			var strip: Image = _load(PlaceholderArt.path_of("units", unit_id + suffix))
			if strip != null and strip.get_used_rect().has_area():
				strips[PlaceholderArt.path_of("units", unit_id + suffix)] = strip
		strip_top = _top_of(strips)
		var least: int = PlaceholderArt.squares_for(idle.get_width(), _flies(def), _figure_top(idle, attack))
		if def.size < least:
			if options.has("fix") and _set_size(unit_id, least):
				print("%s: now %d x %d squares, for its %d px picture%s" % [unit_id, least, least, idle.get_width(), " and to fly" if _flies(def) else ""])
				def.size = least
			else:
				print("%s: a %d px picture is for %d x %d squares, not %d x %d (--fix sets it)" % [unit_id, idle.get_width(), least, least,
					def.size, def.size])
				problems += 1
		var cards: Array[Card] = _cards(def)
		if options.has("fix"):
			var offset: Vector2i = _best_offset(idle, attack, cards)
			if offset != Vector2i.ZERO:
				idle = _shifted(idle, offset)
				idle.save_png(ProjectSettings.globalize_path(PlaceholderArt.path_of("units", unit_id)))
				if attack != null:
					attack = _shifted(attack, offset)
					attack.save_png(ProjectSettings.globalize_path(PlaceholderArt.path_of("units", unit_id + PlaceholderArt.ATTACK_POSE)))
				for strip_path: String in strips:
					if strips[strip_path].get_height() != idle.get_height():
						_move_canvas(strip_path, offset)
						continue
					strips[strip_path] = _shifted_frames(strips[strip_path], idle.get_height(), offset)
					strips[strip_path].save_png(ProjectSettings.globalize_path(strip_path))
				strip_top = _top_of(strips)
			print("%s: moved both poses by %d, %d px" % [unit_id, offset.x, offset.y])
		var lines: PackedStringArray = _verdict(idle, attack, cards)
		if lines.is_empty():
			print("%s: fits in every card (%s)" % [unit_id, _bounds_text(idle, attack)])
		else:
			problems += 1
			print("%s: CUT (%s)" % [unit_id, _bounds_text(idle, attack)])
			for line: String in lines:
				print("  " + line)
		if options.has("sheet"):
			var path: String = options["sheet"] if units.size() == 1 else options["sheet"].replace(".png", "_%s.png" % unit_id)
			_sheet(idle, attack, cards).save_png(path)
			print("  sheet: %s" % path)
	quit(1 if problems > 0 else 0)


## Writes "size": [param squares] into the unit's entry in data/units.json, leaving the rest of the file as it is. Whether it could.
func _set_size(unit_id: String, squares: int) -> bool:
	var path: String = "res://data/units.json"
	var text: String = FileAccess.get_file_as_string(path)
	var start: int = text.find("\"id\": \"%s\"" % unit_id)
	if start < 0:
		return false
	var next: int = text.find("\"id\":", start + 5)
	var entry: String = text.substr(start, (next if next > 0 else text.length()) - start)
	var changed: String = entry
	var size_key: RegEx = RegEx.create_from_string("\"size\": *\\d+")
	if size_key.search(entry) != null:
		changed = size_key.sub(entry, "\"size\": %d" % squares)
	else:
		var id_text: String = "\"id\": \"%s\"," % unit_id
		changed = entry.replace(id_text, id_text + " \"size\": %d," % squares)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if changed == entry or file == null:
		return false
	file.store_string(text.substr(0, start) + changed + text.substr(start + entry.length()))
	return true


func _flies(def: UnitDef) -> bool:
	return content.traits_of(def.traits).any(func(held: TraitDef) -> bool: return held.rules.has(TraitDef.FLYING))


func _cards(def: UnitDef) -> Array[Card]:
	var cards: Array[Card] = []
	var map: Card = Card.new()
	map.name = "world map"
	map.size = Vector2.ONE * (PlaceholderArt.MAP_TILE - PlaceholderArt.MAP_INSET * 2.0)
	map.fill = def.draw_size / 100.0
	cards.append(map)
	var portrait: Card = Card.new()
	portrait.name = "army list"
	portrait.size = Vector2.ONE * PlaceholderArt.PORTRAIT_CARD
	cards.append(portrait)
	for cell: float in BATTLE_CELLS:
		var battle: Card = Card.new()
		battle.name = "battle at %d px" % cell
		var side: float = PlaceholderArt.battle_card(cell, def.size)
		battle.bar = PlaceholderArt.hp_bar_width(side)
		# A flying unit is lifted within its card.
		battle.size = Vector2(side - battle.bar, side * (1.0 - PlaceholderArt.HOVER) if _flies(def) else side)
		battle.battle = true
		cards.append(battle)
	return cards


## What is cut, one line per pose, card and facing, and feet off their row; empty when all is well.
func _verdict(idle: Image, attack: Image, cards: Array[Card]) -> PackedStringArray:
	var lines: PackedStringArray = []
	var feet: int = idle.get_height() - int(PlaceholderArt.FOOT_SPACE) - 1
	var lowest: int = idle.get_used_rect().end.y - 1
	if attack != null:
		lowest = maxi(lowest, attack.get_used_rect().end.y - 1)
	if lowest != feet:
		lines.append("feet on row %d, not %d: the figure %s (--fix moves it)" % [lowest, feet,
			"floats above its card's bottom" if lowest < feet else "stands in the free space under the feet"])
	var top: int = _figure_top(idle, attack)
	var reach: float = PlaceholderArt.reach_of(idle.get_used_rect(), idle.get_width())
	for pose: String in ["standing", "attack pose"]:
		var image: Image = idle if pose == "standing" else attack
		if image == null:
			continue
		var used: Rect2i = image.get_used_rect()
		for card: Card in cards:
			var shown: Rect2 = _shown(image, card, top, reach, pose != "standing")
			for face: int in _faces(card, pose != "standing"):
				var cut: PackedStringArray = _cuts(used, shown, image.get_width(), face)
				if not cut.is_empty():
					lines.append("%s, %s%s: %s" % [pose, card.name, ", facing left" if face < 0 else "",
						", ".join(cut)])
	return lines


## The edges where [param used] (the drawn pixels) reaches past [param shown], in art pixels.
func _cuts(used: Rect2i, shown: Rect2, width: int, face: int) -> PackedStringArray:
	var left: float = used.position.x
	var right: float = used.end.x
	if face < 0:
		left = width - used.end.x
		right = width - used.position.x
	var found: PackedStringArray = []
	var amounts: Dictionary[String, float] = {
		"left": shown.position.x - left, "right": right - shown.end.x,
		"top": shown.position.y - used.position.y, "bottom": used.end.y - shown.end.y}
	for edge: String in amounts:
		if amounts[edge] > TOLERANCE:
			found.append("%s edge cut %.0f px" % [edge, ceilf(amounts[edge] - 0.01)])
	return found


## The facings [param card] shows a pose in: battle cards both ways; the map and the army list only the
## standing pose, facing right.
func _faces(card: Card, attack_pose: bool) -> Array[int]:
	if card.battle:
		return [1, -1]
	return [] if attack_pose else [1]


func _shown(image: Image, card: Card, top: int, reach: float, attack_pose: bool) -> Rect2:
	return PlaceholderArt.shown_in_card(Vector2(image.get_size()), top, reach, card.size, card.fill,
		PlaceholderArt.ATTACK_SPILL if attack_pose and card.battle else 0.0)


## How many art pixels are cut in all cards together (both poses, both ways); for choosing an offset.
func _cut_total(idle: Image, attack: Image, cards: Array[Card]) -> float:
	var total: float = 0.0
	var top: int = _figure_top(idle, attack)
	var reach: float = PlaceholderArt.reach_of(idle.get_used_rect(), idle.get_width())
	for image: Image in [idle, attack]:
		if image == null:
			continue
		var used: Rect2i = image.get_used_rect()
		for card: Card in cards:
			var shown: Rect2 = _shown(image, card, top, reach, image == attack)
			for face: int in _faces(card, image == attack):
				var left: float = used.position.x if face > 0 else image.get_width() - used.end.x
				var right: float = used.end.x if face > 0 else image.get_width() - used.position.x
				total += maxf(shown.position.x - left, 0.0) + maxf(right - shown.end.x, 0.0)
				total += maxf(shown.position.y - used.position.y, 0.0) + maxf(used.end.y - shown.end.y, 0.0)
	return total


## The offset that puts the lowest feet on the last row above the free space and cuts the fewest pixels.
func _best_offset(idle: Image, attack: Image, cards: Array[Card]) -> Vector2i:
	var bottom: int = idle.get_used_rect().end.y
	if attack != null:
		bottom = maxi(bottom, attack.get_used_rect().end.y)
	var dy: int = idle.get_height() - int(PlaceholderArt.FOOT_SPACE) - bottom
	var best: Vector2i = Vector2i(0, dy)
	var best_score: float = INF
	var used: Rect2i = idle.get_used_rect()
	if attack != null:
		used = used.merge(attack.get_used_rect())
	# The standing figure in the middle, so it stands in the middle of its card; then a little aside at most.
	var centred: int = roundi(idle.get_width() * 0.5 - idle.get_used_rect().get_center().x)
	# Never so far that a pose would leave the canvas.
	var lowest: int = -used.position.x
	var highest: int = idle.get_width() - used.end.x
	var from: int = clampi(centred - MAX_ASIDE, lowest, highest)
	var to: int = clampi(centred + MAX_ASIDE, lowest, highest)
	for dx: int in range(from, to + 1):
		var offset: Vector2i = Vector2i(dx, dy)
		var moved_attack: Image = _shifted(attack, offset) if attack != null else null
		var score: float = _cut_total(_shifted(idle, offset), moved_attack, cards) + 0.01 * absi(dx - centred)
		if score < best_score:
			best_score = score
			best = offset
	return best


func _shifted(image: Image, offset: Vector2i) -> Image:
	var moved: Image = Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	moved.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), offset)
	return moved


## The highest drawn row of [param strips] (-1 without any).
func _top_of(strips: Dictionary[String, Image]) -> int:
	var top: int = -1
	for strip: Image in strips.values():
		if strip.get_height() not in [64, 128, 256]:
			# Frames larger than the sprite reach beyond the card anyway.
			continue
		var here: int = strip.get_used_rect().position.y
		top = here if top < 0 else mini(top, here)
	return top


## An animation whose frames are larger than the sprite: the sprite's canvas in them moves the other way when its figure moves by
## [param offset] ([member AttackAnimation.canvas]).
func _move_canvas(strip_path: String, offset: Vector2i) -> void:
	var path: String = strip_path.replace(".png", ".json")
	var read: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
	var timing: Dictionary = read if read is Dictionary else {}
	var at: Array = DictRead.get_array(timing, "offset")
	timing["offset"] = [roundi(DictRead.to_float(at[0])) - offset.x, roundi(DictRead.to_float(at[1])) - offset.y]
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
	file.store_string(JSON.stringify(timing, "\t") + "\n")
	file.close()


## Every frame of an animation strip (frames [param side] px wide, side by side) moved by [param offset].
func _shifted_frames(strip: Image, side: int, offset: Vector2i) -> Image:
	var moved: Image = Image.create_empty(strip.get_width(), strip.get_height(), false, Image.FORMAT_RGBA8)
	for left: int in range(0, strip.get_width(), side):
		var frame: Image = strip.get_region(Rect2i(left, 0, side, strip.get_height()))
		moved.blit_rect(_shifted(frame, offset), Rect2i(0, 0, side, strip.get_height()), Vector2i(left, 0))
	return moved


## The top row both poses are drawn to (as [method PlaceholderArt.figure_top], with the attack animation).
func _figure_top(idle: Image, attack: Image) -> int:
	var top: int = idle.get_used_rect().position.y
	if attack != null:
		top = mini(top, attack.get_used_rect().position.y)
	if strip_top >= 0:
		top = mini(top, strip_top)
	return top


func _bounds_text(idle: Image, attack: Image) -> String:
	var text: String = "standing %s" % _rect_text(idle.get_used_rect())
	if attack != null:
		text += ", attack %s" % _rect_text(attack.get_used_rect())
	return text + " of %dx%d" % [idle.get_width(), idle.get_height()]


func _rect_text(rect: Rect2i) -> String:
	return "x %d-%d y %d-%d" % [rect.position.x, rect.end.x - 1, rect.position.y, rect.end.y - 1]


## Every card drawn as the game draws it (smoothly scaled, cut at the card), zoomed for looking at. Battle
## attack poses show the neighbouring squares they may reach into, darker.
func _sheet(idle: Image, attack: Image, cards: Array[Card]) -> Image:
	var poses: Array[Image] = [idle, idle, attack, attack]
	var cell: Vector2i = Vector2i(8, 8)
	for card: Card in cards:
		cell = cell.max(Vector2i(ceili(card.size.x * (1.0 + PlaceholderArt.ATTACK_SPILL * 2.0) + card.bar), ceili(card.size.y)) + Vector2i(8, 8))
	var sheet: Image = Image.create_empty(cell.x * poses.size(), cell.y * cards.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.12, 0.12, 0.14))
	var top: int = _figure_top(idle, attack)
	var reach: float = PlaceholderArt.reach_of(idle.get_used_rect(), idle.get_width())
	for row: int in cards.size():
		var card: Card = cards[row]
		for column: int in poses.size():
			var image: Image = poses[column]
			var face: int = 1 if column % 2 == 0 else -1
			var attack_pose: bool = column >= 2
			if image == null or not _faces(card, attack_pose).has(face):
				continue
			var spill: float = card.size.x * PlaceholderArt.ATTACK_SPILL if attack_pose else 0.0
			var cut: bool = not _cuts(image.get_used_rect(), _shown(image, card, top, reach, attack_pose), image.get_width(), face).is_empty()
			var origin: Vector2i = Vector2i(column * cell.x + 4 + ceili(spill), row * cell.y + 4)
			var whole: Vector2i = Vector2i(ceili(card.size.x + card.bar), ceili(card.size.y))
			if spill > 0.0:
				sheet.fill_rect(Rect2i(origin + Vector2i(ceili(card.bar) - ceili(spill), 0), Vector2i(ceili(card.size.x + spill * 2.0), whole.y)),
					Color(0.2, 0.2, 0.2))
			sheet.fill_rect(Rect2i(origin - Vector2i.ONE, whole + Vector2i(2, 2)), Color(0.9, 0.2, 0.2) if cut else Color(0.3, 0.75, 0.35))
			sheet.fill_rect(Rect2i(origin, whole), Color(0.32, 0.3, 0.28))
			if card.bar > 0.0:
				sheet.fill_rect(Rect2i(origin, Vector2i(ceili(card.bar), whole.y)), Color(0.45, 0.12, 0.12))
			var drawn: Image = _card_image(image, card, top, reach, face, spill)
			sheet.blend_rect(drawn, Rect2i(Vector2i.ZERO, drawn.get_size()), origin + Vector2i(ceili(card.bar) - ceili(spill), 0))
	sheet.resize(sheet.get_width() * SHEET_ZOOM, sheet.get_height() * SHEET_ZOOM, Image.INTERPOLATE_NEAREST)
	return sheet


## [param image] drawn in [param card] as [method PlaceholderArt.draw_in_card] draws it, with [param spill]
## pixels of room on each side.
func _card_image(image: Image, card: Card, top: int, reach: float, face: int, spill: float) -> Image:
	var out: Image = Image.create_empty(maxi(roundi(card.size.x + spill * 2.0), 1), maxi(roundi(card.size.y), 1), false, Image.FORMAT_RGBA8)
	var scale: float = PlaceholderArt.card_scale(Vector2(image.get_size()), top, reach, card.size, card.fill)
	var scaled: Image = image.duplicate() as Image
	scaled.resize(maxi(roundi(image.get_width() * scale), 1), maxi(roundi(image.get_height() * scale), 1), Image.INTERPOLATE_BILINEAR)
	if face < 0:
		scaled.flip_x()
	var feet: Vector2 = Vector2(card.size.x * 0.5 + spill, card.size.y - PlaceholderArt.FOOT_SPACE)
	var at: Vector2 = feet + Vector2(-image.get_width() * 0.5, -image.get_height() + PlaceholderArt.FOOT_SPACE) * scale
	out.blend_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), Vector2i(roundi(at.x), roundi(at.y)))
	return out


func _load(path: String) -> Image:
	var absolute: String = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(absolute):
		return null
	var image: Image = Image.load_from_file(absolute)
	if image == null or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


func _units_with_art() -> PackedStringArray:
	var found: PackedStringArray = []
	for unit_id: String in content.units:
		if FileAccess.file_exists(ProjectSettings.globalize_path(PlaceholderArt.path_of("units", unit_id))):
			found.append(unit_id)
	return found

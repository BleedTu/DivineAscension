extends SceneTree
## Checks that unit sprites show whole in every card the game draws them in (world map, army list, battle at
## several zooms; idle and attack pose; facing right and left), with the same maths the game draws with
## ([method PlaceholderArt.shown_in_card]), and can move them into place. Run:
##   "$GODOT" --headless --path . -s res://tools/fit_sprite.gd -- --unit=dawn_swordsman
##   --unit=a,b       these units (default: every unit with art in assets/units)
##   --fix            first move both poses by the same offset: the feet onto the last row above the free space
##                    (row 61 of 64), and sideways to where the fewest pixels are cut (ties: the standing figure
##                    nearest the middle). Overwrites the PNGs (they are in git); run Godot's import afterwards.
##   --sheet=out.png  also draw a contact sheet: a row per card, columns idle right, idle left, attack right,
##                    attack left; a green frame where all shows, red where something is cut
##
## Prints "fits" or what is cut, where and by how many art pixels, so the picture only needs a look when flagged.
## Reads the PNG files directly: new art needs no import first.
##
## Responsible for: fitting unit art to the game's cards. Changes files only with --fix or --sheet.

## Cards a sprite is drawn in: name, side of the card in screen pixels, battle (has a health bar, faces
## either way). Battle cards follow the zoom: the opening zoom and the closest one, and a far one.
const BATTLE_CELLS: Array[float] = [20.0, 36.0, 90.0]
## A cut smaller than this, in art pixels, is ignored (smooth scaling blurs the last pixel anyway).
const TOLERANCE: float = 0.75
const SHEET_ZOOM: int = 2

var content: ContentDB


class Card:
	var name: String = ""
	var size: Vector2 = Vector2.ZERO
	## Width of the health bar left of the sprite (battle only).
	var bar: float = 0.0
	var fill: float = 1.0
	var both_ways: bool = false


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
		var cards: Array[Card] = _cards(def)
		if options.has("fix"):
			var offset: Vector2i = _best_offset(idle, attack, cards)
			if offset != Vector2i.ZERO:
				idle = _shifted(idle, offset)
				idle.save_png(ProjectSettings.globalize_path(PlaceholderArt.path_of("units", unit_id)))
				if attack != null:
					attack = _shifted(attack, offset)
					attack.save_png(ProjectSettings.globalize_path(PlaceholderArt.path_of("units", unit_id + PlaceholderArt.ATTACK_POSE)))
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
		battle.size = Vector2(side - battle.bar, side)
		battle.both_ways = true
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
			"floats above its card's bottom" if lowest < feet else "is cut at the bottom"])
	var top: int = _figure_top(idle, attack)
	for pose: String in ["standing", "attack pose"]:
		var image: Image = idle if pose == "standing" else attack
		if image == null:
			continue
		var used: Rect2i = image.get_used_rect()
		for card: Card in cards:
			var shown: Rect2 = PlaceholderArt.shown_in_card(Vector2(image.get_size()), top, card.size, card.fill)
			for face: int in ([1, -1] if card.both_ways else [1]):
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


## How many art pixels are cut in all cards together (both poses, both ways); for choosing an offset.
func _cut_total(idle: Image, attack: Image, cards: Array[Card]) -> float:
	var total: float = 0.0
	var top: int = _figure_top(idle, attack)
	for image: Image in [idle, attack]:
		if image == null:
			continue
		var used: Rect2i = image.get_used_rect()
		for card: Card in cards:
			var shown: Rect2 = PlaceholderArt.shown_in_card(Vector2(image.get_size()), top, card.size, card.fill)
			for face: int in ([1, -1] if card.both_ways else [1]):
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
	for dx: int in range(-used.position.x, idle.get_width() - used.end.x + 1):
		var offset: Vector2i = Vector2i(dx, dy)
		var moved_attack: Image = _shifted(attack, offset) if attack != null else null
		var centre: float = idle.get_used_rect().get_center().x + dx
		var score: float = _cut_total(_shifted(idle, offset), moved_attack, cards) + 0.01 * absf(centre - idle.get_width() * 0.5)
		if score < best_score:
			best_score = score
			best = offset
	return best


func _shifted(image: Image, offset: Vector2i) -> Image:
	var moved: Image = Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	moved.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), offset)
	return moved


## The top row both poses are drawn to (as [method PlaceholderArt.figure_top]).
func _figure_top(idle: Image, attack: Image) -> int:
	var top: int = idle.get_used_rect().position.y
	if attack != null:
		top = mini(top, attack.get_used_rect().position.y)
	return top


func _bounds_text(idle: Image, attack: Image) -> String:
	var text: String = "standing %s" % _rect_text(idle.get_used_rect())
	if attack != null:
		text += ", attack %s" % _rect_text(attack.get_used_rect())
	return text + " of %dx%d" % [idle.get_width(), idle.get_height()]


func _rect_text(rect: Rect2i) -> String:
	return "x %d-%d y %d-%d" % [rect.position.x, rect.end.x - 1, rect.position.y, rect.end.y - 1]


## Every card drawn as the game draws it (smoothly scaled, cut at the card), zoomed for looking at.
func _sheet(idle: Image, attack: Image, cards: Array[Card]) -> Image:
	var poses: Array[Image] = [idle, idle, attack, attack]
	var cell: int = 8
	for card: Card in cards:
		cell = maxi(cell, ceili(card.size.y + card.bar) + 8)
	var sheet: Image = Image.create_empty(cell * poses.size(), cell * cards.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.12, 0.12, 0.14))
	var top: int = _figure_top(idle, attack)
	for row: int in cards.size():
		var card: Card = cards[row]
		for column: int in poses.size():
			var image: Image = poses[column]
			var face: int = 1 if column % 2 == 0 else -1
			if image == null or (face < 0 and not card.both_ways):
				continue
			var shown: Rect2 = PlaceholderArt.shown_in_card(Vector2(image.get_size()), top, card.size, card.fill)
			var cut: bool = not _cuts(image.get_used_rect(), shown, image.get_width(), face).is_empty()
			var origin: Vector2i = Vector2i(column * cell + 4, row * cell + 4)
			var whole: Vector2i = Vector2i(ceili(card.size.x + card.bar), ceili(card.size.y))
			sheet.fill_rect(Rect2i(origin - Vector2i.ONE, whole + Vector2i(2, 2)), Color(0.9, 0.2, 0.2) if cut else Color(0.3, 0.75, 0.35))
			sheet.fill_rect(Rect2i(origin, whole), Color(0.32, 0.3, 0.28))
			if card.bar > 0.0:
				sheet.fill_rect(Rect2i(origin, Vector2i(ceili(card.bar), whole.y)), Color(0.45, 0.12, 0.12))
			sheet.blend_rect(_card_image(image, card, top, face), Rect2i(Vector2i.ZERO, Vector2i(card.size)),
				origin + Vector2i(ceili(card.bar), 0))
	sheet.resize(sheet.get_width() * SHEET_ZOOM, sheet.get_height() * SHEET_ZOOM, Image.INTERPOLATE_NEAREST)
	return sheet


## [param image] drawn in [param card] as [method PlaceholderArt.draw_in_card] draws it.
func _card_image(image: Image, card: Card, top: int, face: int) -> Image:
	var out: Image = Image.create_empty(maxi(roundi(card.size.x), 1), maxi(roundi(card.size.y), 1), false, Image.FORMAT_RGBA8)
	var scale: float = PlaceholderArt.card_scale(Vector2(image.get_size()), top, card.size, card.fill)
	var scaled: Image = image.duplicate() as Image
	scaled.resize(maxi(roundi(image.get_width() * scale), 1), maxi(roundi(image.get_height() * scale), 1), Image.INTERPOLATE_BILINEAR)
	if face < 0:
		scaled.flip_x()
	var feet: Vector2 = Vector2(card.size.x * 0.5, card.size.y - PlaceholderArt.FOOT_SPACE)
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

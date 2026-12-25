class_name EffectArt
extends RefCounted
## A small animation of the battle replay: something that flies from one unit to another ("shot" of a weapon or spell in the data) or
## bursts where it lands ("splash"). Made from a GIF or a picture by tools/cut_animation.gd --effect:
##   assets/effects/<id>.png    the frames side by side, each square; what flies points to the right
##   assets/effects/<id>.json   {"delays": seconds each frame shows, "squares": how many squares of the battlefield a frame is wide,
##                               "stretch": true when a flight shows all frames once, however long it takes,
##                               "beam": true for a ray that reaches from the one to the other as long as it lasts (its frames side by side
##                               along the way), "from": where on the unit's card it begins, from the middle, in cards [toward its front, down]}

static var _loaded: Dictionary[String, EffectArt] = {}

var texture: Texture2D
var delays: PackedFloat32Array = PackedFloat32Array()
var squares: float = 1.0
var stretch: bool = false
var beam: bool = false
var from: Vector2 = Vector2.ZERO
## Seconds from the first frame to the end of the last.
var length: float = 0.0


## The effect [param effect_id], or null when it has no picture ("" never has one).
static func of(effect_id: String) -> EffectArt:
	if effect_id.is_empty():
		return null
	if _loaded.has(effect_id):
		return _loaded[effect_id]
	var strip: CanvasTexture = PlaceholderArt.smooth_texture("effects", effect_id)
	var timing_path: String = PlaceholderArt.art_file(PlaceholderArt.path_of("effects", effect_id)).replace(".png", ".json")
	var art: EffectArt = null
	if strip != null and FileAccess.file_exists(timing_path):
		var read: Variant = DictRead.parse_json(FileAccess.get_file_as_string(timing_path))
		var parsed: Dictionary = read if read is Dictionary else {}
		var listed: Array = DictRead.get_array(parsed, "delays")
		if not listed.is_empty() and is_equal_approx(strip.get_size().x, strip.get_size().y * listed.size()):
			art = EffectArt.new()
			art.texture = strip
			art.squares = maxf(DictRead.get_float(parsed, "squares", 1.0), 0.1)
			art.stretch = DictRead.get_bool(parsed, "stretch")
			art.beam = DictRead.get_bool(parsed, "beam")
			var begins: Array = DictRead.get_array(parsed, "from")
			if begins.size() == 2:
				art.from = Vector2(DictRead.to_float(begins[0]), DictRead.to_float(begins[1]))
			for value: Variant in listed:
				art.delays.append(maxf(DictRead.to_float(value, 0.05), 0.01))
				art.length += art.delays[-1]
	_loaded[effect_id] = art
	return art


## The part of [member texture] to show [param seconds] after it began; [param lasting]: how long it flies (0: it plays once and ends,
## then the part is empty).
func region_at(seconds: float, lasting: float = 0.0) -> Rect2:
	var shown: float = maxf(seconds, 0.0)
	if lasting > 0.0:
		shown = minf(shown / lasting, 0.999) * length if stretch else fmod(shown, length)
	elif shown >= length:
		return Rect2()
	var side: float = texture.get_size().y
	for index: int in delays.size():
		if shown < delays[index]:
			return Rect2(side * index, 0.0, side, side)
		shown -= delays[index]
	return Rect2(side * (delays.size() - 1), 0.0, side, side)


## Forgets loaded effects, so files added while the game runs are found.
static func clear_cache() -> void:
	_loaded.clear()

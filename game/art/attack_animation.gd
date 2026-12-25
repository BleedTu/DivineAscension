class_name AttackAnimation
extends RefCounted
## A unit's animated attack (a sword swing, a spell being cast), played in the battle replay instead of the
## still attack pose. Made from a GIF by tools/cut_animation.gd:
##   assets/units/<id>_attack_anim.png   the frames side by side, each as large as the unit's sprite
##   assets/units/<id>_attack_anim.json  {"delays": seconds each frame shows, "release": frame the blow lands}
##
## Frames may be larger than the sprite, so that a long thrust or a swinging tail is not cut: then the .json names their size
## ("frame": [width, height]) and where in them the sprite's own canvas begins ("offset": [x, y]).
## A unit that moves differently when it casts a spell has <id>_cast_anim.png and .json too.
##
## Timing in battle ([method frame_at]): every animation lands its release frame [constant RELEASE_AT] seconds
## into the fight beat, when the hit shows, whatever its length. The first frame is the standing pose, so its
## hold is skipped; a wind-up too long for [constant RELEASE_AT] plays faster, and the frames after the
## release keep that speed, running on into the next beat. A long cast ([method is_long]) can be played slowly
## instead: [constant LONG_RATE] times as fast as drawn, landing when it does ([method lands_after]); the replay
## then waits for it. A unit without an animation shows its still pose.

## Added to a unit id for its animation files.
const SUFFIX: String = "_attack_anim"
## The same for casting a spell.
const CAST_SUFFIX: String = "_cast_anim"
## Seconds of replay time from the start of a fight beat to the release frame.
const RELEASE_AT: float = 0.25
## An animation whose wind-up is drawn longer than this many seconds is a long cast.
const LONG_WINDUP: float = 1.0
## How many times faster than drawn a long cast plays when the replay gives it time.
const LONG_RATE: float = 2.0

static var _loaded: Dictionary[String, AttackAnimation] = {}
static var _missing: Dictionary[String, bool] = {}

## The frames side by side, smoothly scaled like the unit's other sprites.
var texture: Texture2D
var frame_size: Vector2 = Vector2.ZERO
## Where in each frame the sprite's own canvas lies; without an area when the frames are as large as the sprite.
var canvas: Rect2 = Rect2()
## Seconds each frame shows, as drawn.
var delays: PackedFloat32Array = PackedFloat32Array()
## The frame the blow lands or the spell leaves the hand.
var release: int = 0


## The attack animation of [param unit_id], or null when it has none; [param casting]: the one for casting a spell, if it has its own.
static func of(unit_id: String, casting: bool = false) -> AttackAnimation:
	if casting:
		var own: AttackAnimation = _read(unit_id + CAST_SUFFIX)
		if own != null:
			return own
	return _read(unit_id + SUFFIX)


## The animation in the files assets/units/[param unit_id].png and .json.
static func _read(unit_id: String) -> AttackAnimation:
	if _loaded.has(unit_id):
		return _loaded[unit_id]
	if _missing.has(unit_id):
		return null
	var strip: CanvasTexture = PlaceholderArt.smooth_texture("units", unit_id)
	var timing_path: String = PlaceholderArt.art_file(PlaceholderArt.path_of("units", unit_id)).replace(".png", ".json")
	var animation: AttackAnimation = null
	if strip != null and FileAccess.file_exists(timing_path):
		animation = from_timing(FileAccess.get_file_as_string(timing_path), strip.get_size())
		if animation != null:
			animation.texture = strip
	if animation == null:
		_missing[unit_id] = true
		return null
	_loaded[unit_id] = animation
	return animation


## An animation from its timing file's text and its strip's size; null when they do not fit together (the
## strip must hold one square frame per delay).
static func from_timing(json_text: String, strip_size: Vector2) -> AttackAnimation:
	var value_read: Variant = DictRead.parse_json(json_text)
	var parsed: Dictionary = value_read if value_read is Dictionary else {}
	var listed: Array = DictRead.get_array(parsed, "delays")
	var sized: Array = DictRead.get_array(parsed, "frame")
	var frame: Vector2 = Vector2(strip_size.y, strip_size.y)
	if sized.size() == 2:
		frame = Vector2(DictRead.to_float(sized[0]), DictRead.to_float(sized[1]))
	if listed.is_empty() or strip_size.y <= 0.0 or not is_equal_approx(strip_size.y, frame.y) or not is_equal_approx(strip_size.x, frame.x * listed.size()):
		return null
	var animation: AttackAnimation = AttackAnimation.new()
	animation.frame_size = frame
	var offset: Array = DictRead.get_array(parsed, "offset")
	var side: int = DictRead.get_int(parsed, "sprite")
	if offset.size() == 2 and side > 0:
		animation.canvas = Rect2(DictRead.to_float(offset[0]), DictRead.to_float(offset[1]), side, side)
	for value: Variant in listed:
		animation.delays.append(maxf(DictRead.to_float(value, 0.1), 0.01))
	animation.release = clampi(DictRead.get_int(parsed, "release"), 0, listed.size() - 1)
	return animation


## Whether its wind-up is too long to be seen in [constant RELEASE_AT] seconds.
func is_long() -> bool:
	return _windup() > LONG_WINDUP


## Replay seconds from the start of the fight beat to the release frame; [param slowly]: a long cast given time.
func lands_after(slowly: bool = false) -> float:
	return _windup() / LONG_RATE if slowly and is_long() else RELEASE_AT


## The frame to show [param seconds] of replay time after the fight beat began, or -1 once it has ended.
func frame_at(seconds: float, slowly: bool = false) -> int:
	var shown: float = _time_at(seconds, slowly)
	if shown < 0.0:
		return 0
	for index: int in delays.size():
		if shown < delays[index]:
			return index
		shown -= delays[index]
	return -1


## Replay seconds from the start of the fight beat until the animation has ended.
func length(slowly: bool = false) -> float:
	var rest: float = 0.0
	for index: int in range(_first(), delays.size()):
		rest += delays[index]
	return _start(slowly) + rest / _rate(slowly)


## The part of [member texture] holding frame [param frame].
func region(frame: int) -> Rect2:
	return Rect2(Vector2(frame_size.x * frame, 0.0), frame_size)


## Seconds into the animation as drawn at replay time [param seconds]; below 0 while it waits to begin.
func _time_at(seconds: float, slowly: bool) -> float:
	if seconds < _start(slowly):
		return -1.0
	var skipped: float = 0.0
	for index: int in _first():
		skipped += delays[index]
	return skipped + (seconds - _start(slowly)) * _rate(slowly)


## The first frame played: the standing pose's hold is skipped when there is a wind-up after it.
func _first() -> int:
	return 1 if release > 0 else 0


## Seconds of the drawn animation from the first frame played to the release frame.
func _windup() -> float:
	var total: float = 0.0
	for index: int in range(_first(), release):
		total += delays[index]
	return total


## How many times faster than drawn it plays: only as much as the wind-up needs to fit.
func _rate(slowly: bool) -> float:
	return maxf(1.0, _windup() / lands_after(slowly))


## Replay seconds into the beat when the animation begins: later for a short wind-up, so the release still
## lands at [constant RELEASE_AT].
func _start(slowly: bool) -> float:
	return maxf(0.0, lands_after(slowly) - _windup() / _rate(slowly))


## Forgets loaded animations, so files added while the game runs are found.
static func clear_cache() -> void:
	_loaded.clear()
	_missing.clear()

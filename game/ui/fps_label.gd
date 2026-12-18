class_name FpsLabel
extends Label
## The frame rate: frames per second over the last half second and the slowest frame in it, amber below
## [constant LOW] and red below [constant BAD], so a stutter shows even when the average is good. F3 shows or
## hides it on every screen at once (the world map and the battle screen share [member shown]).

const EVERY: float = 0.5
const LOW: float = 50.0
const BAD: float = 30.0
const CALM: Color = Color(1, 1, 1, 0.6)

## Whether the frame rate is shown, on every screen.
static var shown: bool = true

var _time: float = 0.0
var _frames: int = 0
var _slowest: float = 0.0


## A label for the bottom right corner of [param parent], [param above] pixels over its bottom edge.
static func add_to(parent: Control, above: float) -> FpsLabel:
	var label: FpsLabel = FpsLabel.new()
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_color", CALM)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.text = Lang.t("-- fps")
	parent.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 8)
	label.offset_top = -above - 20
	label.offset_bottom = -above
	label.offset_left = -320
	return label


## Shows or hides the frame rate on every screen.
static func toggle() -> void:
	shown = not shown


func _process(delta: float) -> void:
	visible = shown
	_time += delta
	_frames += 1
	_slowest = maxf(_slowest, delta)
	if _time < EVERY:
		return
	var rate: float = _frames / _time
	text = Lang.t("%d fps   slowest frame %d ms") % [roundi(rate), roundi(_slowest * 1000.0)]
	var worst: float = minf(rate, 1.0 / maxf(_slowest, 0.001))
	add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if worst < BAD else (Color(1.0, 0.78, 0.35) if worst < LOW else CALM))
	_time = 0.0
	_frames = 0
	_slowest = 0.0

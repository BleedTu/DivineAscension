class_name LoadingScreen
extends CanvasLayer
## Covers everything while a game is made or loaded on another thread ([signal Game.loading_started]): what is being made and how much is done.
##
## Meanwhile it loads the map's pictures a few at a time, so the map can be drawn at once. It goes when the game is there and [member drawn] says
## the map is too.

## Above every window.
const LAYER: int = 100
## Microseconds of a frame spent on loading pictures.
const BUDGET_USEC: int = 7000
## Seconds after the game is there in which it goes whatever is still missing.
const PATIENCE: float = 10.0
const GOLD: Color = Color(0.93, 0.86, 0.68)

## Whether the map is drawn (a Callable giving a bool); unset: as soon as the game is there.
var drawn: Callable = Callable()
var _progress: Progress
var _title: Label
var _bar: ProgressBar
var _doing: Label
## The terrains whose pictures are not loaded yet.
var _pictures: PackedStringArray = PackedStringArray()
## Seconds since the game is there, -1 before.
var _since: float = -1.0


func _ready() -> void:
	layer = LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	var screen: Control = Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(screen)
	screen.add_child(Starfield.new())
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(center)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)
	_title = _label(28, GOLD)
	column.add_child(_title)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(460, 18)
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", _plate(Color(0.08, 0.075, 0.07, 0.97), Color(0.72, 0.64, 0.5)))
	_bar.add_theme_stylebox_override("fill", _plate(Color("b8963f"), Color(0.72, 0.64, 0.5)))
	column.add_child(_bar)
	_doing = _label(16, Color(0.8, 0.77, 0.7))
	column.add_child(_doing)
	Game.loading_started.connect(_on_started)
	Game.loading_ended.connect(_on_ended)


func _on_started(progress: Progress) -> void:
	_progress = progress
	_since = -1.0
	_bar.value = 0.0
	_title.text = Lang.t("Loading the game") if progress.step == Progress.READING else Lang.t("Creating the worlds")
	_pictures = PackedStringArray(Game.content.terrain_order)
	_show_step()
	visible = true


func _on_ended() -> void:
	_since = 0.0
	if _progress != null:
		_progress.reach(Progress.MAP)


func _process(delta: float) -> void:
	if not visible:
		return
	_show_step()
	_bar.value = maxf(_bar.value, lerpf(_bar.value, _progress.done / 1000.0, 1.0 - exp(-6.0 * delta)))
	if _since < 0.0:
		var began: int = Time.get_ticks_usec()
		while not _pictures.is_empty() and Time.get_ticks_usec() - began < BUDGET_USEC:
			WorldArt.load_pictures(Game.content, _pictures[-1])
			_pictures.remove_at(_pictures.size() - 1)
		return
	_since += delta
	if not drawn.is_valid() or drawn.call() == true or _since > PATIENCE:
		visible = false


func _show_step() -> void:
	_doing.text = step_name(_progress)


## What is being made now.
static func step_name(progress: Progress) -> String:
	match progress.step:
		Progress.WORLD:
			var def: WorldDef = Game.content.get_world(progress.worlds[progress.world]) if progress.world < progress.worlds.size() else null
			return def.name if def != null else ""
		Progress.GATES:
			return Lang.t("Gates and guards")
		Progress.REGIONS:
			return Lang.t("Regions")
		Progress.SEABED:
			return Lang.t("The sea floor")
		Progress.MAP:
			return Lang.t("The map")
	return ""


static func _label(size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


static func _plate(color: Color, border: Color) -> StyleBoxFlat:
	var plate: StyleBoxFlat = StyleBoxFlat.new()
	plate.bg_color = color
	plate.border_color = border
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(4)
	return plate

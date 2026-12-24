class_name FormationButton
extends Button
## A button for one formation ([member ArmyState.shape]) with a small picture of it, drawn from the squares
## [Formations] gives a sample army: front soldiers light, middle ones amber, back ones green, the commander gold.

const SIZE: Vector2 = Vector2(82, 56)
const ROWS: int = 13
const DEPTH: int = 10
const SQUARE: float = 2.75
const FRONT: int = 13
const MID: int = 2
const BACK: int = 3
const COLORS: Array[Color] = [Color(0.84, 0.87, 0.93), Color(0.93, 0.66, 0.3), Color(0.5, 0.8, 0.45), Color(1.0, 0.86, 0.25)]

static var _pictures: Dictionary[String, Dictionary] = {}

var _shape: String = ArmyState.SHAPE_LINE
var _to_the_right: bool = true


## [param to_the_right]: the enemy is on the right (you attack); [param current]: the armies stand in it now.
static func make(shape: String, to_the_right: bool, current: bool, locked: bool, action: Callable) -> FormationButton:
	var button: FormationButton = FormationButton.new()
	button._shape = shape
	button._to_the_right = to_the_right
	button.custom_minimum_size = SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.toggle_mode = true
	button.button_pressed = current
	button.disabled = locked
	button.tooltip_text = "%s\n%s" % [name_of(shape), _about(shape)]
	button.pressed.connect(action)
	var label: Label = Label.new()
	label.text = name_of(shape)
	label.clip_text = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.add_theme_font_size_override("font_size", 11)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	return button


static func name_of(shape: String) -> String:
	match shape:
		ArmyState.SHAPE_LOOSE:
			return Lang.t("Loose order")
		ArmyState.SHAPE_WEDGE:
			return Lang.t("Wedge")
		ArmyState.SHAPE_COLUMN:
			return Lang.t("Column")
		ArmyState.SHAPE_PINCER:
			return Lang.t("Pincer")
		ArmyState.SHAPE_TURTLE:
			return Lang.t("Turtle shell")
		ArmyState.SHAPE_MOON:
			return Lang.t("Half moon")
		ArmyState.SHAPE_TWO_LINES:
			return Lang.t("Two lines")
	return Lang.t("Line")


static func _about(shape: String) -> String:
	var steady: String = "\n" + Lang.t("Defending on Auto, the army keeps this formation until the enemy is weak.")
	match shape:
		ArmyState.SHAPE_LOOSE:
			return Lang.t("Front, middle, back, with a free square between any two: area attacks hit fewer.")
		ArmyState.SHAPE_WEDGE:
			return Lang.t("Front soldiers as a spearhead that breaks into the enemy's line, the others behind it.")
		ArmyState.SHAPE_COLUMN:
			return Lang.t("Narrow and deep: all go for one place.")
		ArmyState.SHAPE_PINCER:
			return Lang.t("Two strong wings of front soldiers, the others behind a thin centre: comes at the enemy from two sides.")
		ArmyState.SHAPE_TURTLE:
			return Lang.t("Front soldiers all around, the others inside, commanders in the centre.") + steady
		ArmyState.SHAPE_MOON:
			return Lang.t("Front soldiers in an arc with its wings drawn back, the others behind it, commanders deepest.") + steady
		ArmyState.SHAPE_TWO_LINES:
			return Lang.t("A third of the front soldiers wait behind the others and catch whoever breaks through.") + steady
	return Lang.t("Front, middle and back soldiers in lines one behind the other.")


## The sample army's squares in [param shape] by unit id: front soldiers first, then the middle and back ones and the commander.
static func _picture(shape: String) -> Dictionary[int, Vector2i]:
	if not _pictures.has(shape):
		var ranks: Dictionary[String, PackedInt32Array] = {UnitDef.FRONT: PackedInt32Array(range(FRONT)),
			UnitDef.MID: PackedInt32Array(range(FRONT, FRONT + MID)), UnitDef.BACK: PackedInt32Array(range(FRONT + MID, FRONT + MID + BACK + 1))}
		_pictures[shape] = Formations.cells(shape, ranks, {FRONT + MID + BACK: true} as Dictionary[int, bool], {} as Dictionary[int, int], ROWS, DEPTH)
	var found: Dictionary[int, Vector2i] = {}
	found.assign(_pictures[shape])
	return found


func _draw() -> void:
	var cells: Dictionary[int, Vector2i] = _picture(_shape)
	var low: Vector2i = Vector2i(DEPTH, ROWS)
	var high: Vector2i = Vector2i.ZERO
	for unit_id: int in cells:
		low = low.min(cells[unit_id])
		high = high.max(cells[unit_id] + Vector2i.ONE)
	var middle: Vector2 = Vector2(size.x * 0.5, 3.0 + ROWS * SQUARE * 0.5 + 1.0)
	for unit_id: int in cells:
		var off: Vector2 = (Vector2(cells[unit_id]) - Vector2(low + high) * 0.5) * SQUARE
		if _to_the_right:
			off.x = -off.x - SQUARE
		var color: Color = COLORS[int(unit_id >= FRONT) + int(unit_id >= FRONT + MID) + int(unit_id >= FRONT + MID + BACK)]
		draw_rect(Rect2(middle + off, Vector2.ONE * (SQUARE - 0.5)), Color(color, 0.4 if disabled else 1.0))

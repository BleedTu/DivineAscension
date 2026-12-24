class_name FormationButton
extends IconButton
## The button for one formation ([member ArmyState.shape]): a small picture of it, drawn from the squares [Formations]
## gives a sample army: front soldiers light, middle ones amber, back ones green, the commander gold.

const SIZE: Vector2 = Vector2(45, 46)
const ROWS: int = 13
const DEPTH: int = 10
const SQUARE: float = 3.0
const FRONT: int = 13
const MID: int = 2
const BACK: int = 3
const COLORS: Array[Color] = [Color(0.84, 0.87, 0.93), Color(0.93, 0.66, 0.3), Color(0.5, 0.8, 0.45), Color(1.0, 0.86, 0.25)]

static var _pictures: Dictionary[String, Dictionary] = {}

var _shape: String = ArmyState.SHAPE_LINE
var _to_the_right: bool = true


## [param to_the_right]: the enemy is on the right (you attack).
static func of(shape: String, to_the_right: bool, action: Callable) -> FormationButton:
	var button: FormationButton = FormationButton.new()
	button._shape = shape
	button._to_the_right = to_the_right
	button.setup(SIZE, action)
	button.explain(name_of(shape), _about(shape))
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
	var steady: String = " " + Lang.t("Defending, they hold their ground.")
	var all: String = "\n" + Lang.t("Shift: all armies here.")
	match shape:
		ArmyState.SHAPE_LOOSE:
			return Lang.t("Gaps between units: area attacks hit fewer.") + all
		ArmyState.SHAPE_WEDGE:
			return Lang.t("A spearhead that breaks into the enemy line.") + all
		ArmyState.SHAPE_COLUMN:
			return Lang.t("Narrow and deep: all strike one place.") + all
		ArmyState.SHAPE_PINCER:
			return Lang.t("Two strong wings, a thin centre: attacks from two sides.") + all
		ArmyState.SHAPE_TURTLE:
			return Lang.t("Front soldiers all around, commander in the centre.") + steady + all
		ArmyState.SHAPE_MOON:
			return Lang.t("A curved front with its wings drawn back.") + steady + all
		ArmyState.SHAPE_TWO_LINES:
			return Lang.t("A third of the front soldiers wait behind as a reserve.") + steady + all
	return Lang.t("Front, middle and back soldiers, one behind the other.") + all


## The sample army's squares in [param shape] by unit id: front soldiers first, then the middle and back ones, then the
## commander, who stands among the middle ones.
static func _picture(shape: String) -> Dictionary[int, Vector2i]:
	if not _pictures.has(shape):
		var ranks: Dictionary[String, PackedInt32Array] = {UnitDef.FRONT: PackedInt32Array(range(FRONT)),
			UnitDef.MID: PackedInt32Array([FRONT, FRONT + MID + BACK, FRONT + 1]), UnitDef.BACK: PackedInt32Array(range(FRONT + MID, FRONT + MID + BACK))}
		_pictures[shape] = Formations.cells(shape, ranks, {FRONT + MID + BACK: true} as Dictionary[int, bool], {} as Dictionary[int, int], ROWS, DEPTH)
	var found: Dictionary[int, Vector2i] = {}
	found.assign(_pictures[shape])
	return found


func _draw_picture(box: Rect2, solid: float) -> void:
	var cells: Dictionary[int, Vector2i] = _picture(_shape)
	var low: Vector2i = Vector2i(DEPTH, ROWS)
	var high: Vector2i = Vector2i.ZERO
	for unit_id: int in cells:
		low = low.min(cells[unit_id])
		high = high.max(cells[unit_id] + Vector2i.ONE)
	var middle: Vector2 = box.get_center()
	for unit_id: int in cells:
		var off: Vector2 = (Vector2(cells[unit_id]) - Vector2(low + high) * 0.5) * SQUARE
		if _to_the_right:
			off.x = -off.x - SQUARE
		var color: Color = COLORS[int(unit_id >= FRONT) + int(unit_id >= FRONT + MID) + int(unit_id >= FRONT + MID + BACK)]
		draw_rect(Rect2(middle + off, Vector2.ONE * (SQUARE - 0.5)), Color(color, solid))

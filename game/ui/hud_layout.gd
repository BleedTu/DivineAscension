class_name HudLayout
extends RefCounted
## Where the inspector ([TileBar]), the bar of a rebellion ([RebellionBar]) and what stands near them are on the map screen.
## Several arrangements to try out, chosen in the debug panel (F12, Display) or with --hud=<id>, and remembered
## ([member UserSettings.hud_layout]).

## The inspector in the middle of the bottom edge, the rebellion under the worlds.
const CENTRE: String = "centre"
## Both on the right: the rebellion on top of the inspector.
const RIGHT: String = "right"
## The inspector in the middle of the bottom edge, the rebellion standing upright on its left.
const UPRIGHT: String = "upright"
## The inspector in the lower left corner, the rebellion as a badge beside the worlds.
const LEFT: String = "left"
const IDS: PackedStringArray = [CENTRE, RIGHT, UPRIGHT, LEFT]

const EDGE: float = 8.0
const GAP: float = 6.0
## Room for the key help along the bottom while it shows.
const HELP: float = 46.0
## Room the commander's panel takes at the right edge.
const COMMANDER: float = 236.0
## The least height of the upright bar.
const LEAST: float = 150.0

var id: String = CENTRE
var root: Control
var worlds: WorldBar
var rebellion: RebellionBar
var inspector: TileBar
## The item panel's column at the right edge.
var items: Control
var fps: Control
var goals: Label
var help: Control
## The buttons in the lower left corner, and what the map view's colours mean.
var buttons: Control
var legend: Control
var message: Label
## While placing: what changes its size now is being placed already.
var placing: bool = false


## What the debug panel calls arrangement [param of_id].
static func name_of(of_id: String) -> String:
	match of_id:
		RIGHT:
			return "1: right side"
		UPRIGHT:
			return "2: upright rebellion bar"
		LEFT:
			return "3: left side, rebellion beside the worlds"
	return "Centre (as before)"


## Puts everything in its place, for the sizes it has now.
func place() -> void:
	placing = true
	var bottom: float = -EDGE - (HELP if help.visible else 0.0)
	match id:
		RIGHT:
			_corner(inspector, Control.PRESET_BOTTOM_RIGHT, Vector2(-EDGE, bottom), Control.GROW_DIRECTION_BEGIN)
		LEFT:
			bottom = buttons.offset_top - GAP
			_corner(inspector, Control.PRESET_BOTTOM_LEFT, Vector2(EDGE, bottom), Control.GROW_DIRECTION_END)
		_:
			_corner(inspector, Control.PRESET_CENTER_BOTTOM, Vector2(0.0, bottom), Control.GROW_DIRECTION_BOTH)
	# How far up from the bottom edge the inspector reaches.
	var over: float = bottom - (inspector.size.y + GAP if inspector.visible else 0.0)
	_place_rebellion(bottom, over)
	var stacked: float = over - (rebellion.size.y + GAP if rebellion.visible else 0.0)
	var under: bool = id == RIGHT
	if id == CENTRE or id == UPRIGHT:
		# On narrow screens the items would reach behind the inspector.
		under = inspector.visible and (root.size.x + inspector.size.x) / 2.0 + GAP > root.size.x - EDGE - items.get_combined_minimum_size().x
		stacked = over
	_corner(items, Control.PRESET_BOTTOM_RIGHT, Vector2(-EDGE, minf(stacked, -64.0) if under else -64.0), Control.GROW_DIRECTION_BEGIN)
	fps.offset_right = -EDGE - (inspector.size.x + 2.0 * GAP if id == RIGHT else 0.0)
	fps.offset_left = fps.offset_right - 320.0
	fps.offset_bottom = bottom if id == RIGHT else -58.0
	fps.offset_top = fps.offset_bottom - 20.0
	var height: float = legend.size.y
	legend.offset_bottom = over if id == LEFT else buttons.offset_top - GAP
	legend.offset_top = legend.offset_bottom - height
	goals.reset_size()
	goals.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 184 if rebellion.visible and _under_worlds() else 124)
	if message.visible:
		place_message()
	placing = false


## Above the inspector, however many lines that has now.
func place_message() -> void:
	message.reset_size()
	var above: int = maxi(210, ceili(inspector.size.y) + 70) if inspector.visible else 210
	message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, above)


func _place_rebellion(bottom: float, over: float) -> void:
	match id:
		RIGHT:
			rebellion.arrange(RebellionBar.WIDE)
			rebellion.custom_minimum_size = Vector2(inspector.size.x, 0.0)
			_corner(rebellion, Control.PRESET_BOTTOM_RIGHT, Vector2(-EDGE, over), Control.GROW_DIRECTION_BEGIN)
		UPRIGHT:
			rebellion.arrange(RebellionBar.UPRIGHT)
			rebellion.custom_minimum_size = Vector2(0.0, maxf(inspector.size.y, LEAST))
			_corner(rebellion, Control.PRESET_CENTER_BOTTOM, Vector2(-inspector.size.x / 2.0 - GAP, bottom), Control.GROW_DIRECTION_BEGIN)
		_:
			rebellion.arrange(RebellionBar.BADGE if id == LEFT else RebellionBar.WIDE)
			rebellion.custom_minimum_size = Vector2.ZERO
			rebellion.grow_vertical = Control.GROW_DIRECTION_END
			rebellion.grow_horizontal = Control.GROW_DIRECTION_BOTH
			rebellion.reset_size()
			rebellion.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 122)
			if not _under_worlds():
				var middle: float = worlds.top + WorldBar.SLOT / 2.0
				rebellion.grow_horizontal = Control.GROW_DIRECTION_END
				rebellion.offset_left = worlds.size.x / 2.0 + 2.0 * GAP
				rebellion.offset_right = rebellion.offset_left
				rebellion.offset_top = middle - rebellion.size.y / 2.0
				rebellion.offset_bottom = rebellion.offset_top


## Whether the bar of a rebellion hangs under the worlds: beside them only where there is room left of the commander's panel.
func _under_worlds() -> bool:
	if id == LEFT:
		return (root.size.x + worlds.size.x) / 2.0 + 2.0 * GAP + rebellion.size.x > root.size.x - COMMANDER
	return id == CENTRE


## [param what] at [param offset] from the anchor of [param preset], growing upward and [param sideways], as small as it can be.
static func _corner(what: Control, preset: Control.LayoutPreset, offset: Vector2, sideways: Control.GrowDirection) -> void:
	what.grow_horizontal = sideways
	what.grow_vertical = Control.GROW_DIRECTION_BEGIN
	what.set_anchors_preset(preset)
	what.offset_left = offset.x
	what.offset_right = offset.x
	what.offset_top = offset.y
	what.offset_bottom = offset.y

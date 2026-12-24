class_name HudLayout
extends RefCounted
## Where things are on the map screen: the inspector ([TileBar]) in the middle of the bottom edge, the bars of rebellions
## ([RebellionBars]) upright on its left, and the items, messages and other lines around them.

const EDGE: float = 8.0
const GAP: float = 6.0
## Room for the key help along the bottom while it shows.
const HELP: float = 46.0
## The least height of the upright bar.
const LEAST: float = 150.0

var root: Control
var rebellion: Control
## The last of the buttons in the lower left corner: the bars stand above it when they reach that far.
var corner: Control
var inspector: TileBar
## The item panel's column at the right edge.
var items: Control
var goals: Label
var help: Control
var message: Label
## While placing: what changes its size now is being placed already.
var placing: bool = false


## Puts everything in its place, for the sizes it has now.
func place() -> void:
	placing = true
	var bottom: float = -EDGE - (HELP if help.visible else 0.0)
	_corner(inspector, Control.PRESET_CENTER_BOTTOM, Vector2(0.0, bottom), Control.GROW_DIRECTION_BOTH)
	rebellion.custom_minimum_size = Vector2(0.0, maxf(inspector.size.y, LEAST))
	var beside: float = -inspector.size.x / 2.0 - GAP
	var reaches: float = root.size.x / 2.0 + beside - rebellion.get_combined_minimum_size().x
	var lifted: float = minf(bottom, corner.position.y - root.size.y - GAP) if reaches < corner.position.x + corner.size.x + GAP else bottom
	_corner(rebellion, Control.PRESET_CENTER_BOTTOM, Vector2(beside, lifted), Control.GROW_DIRECTION_BEGIN)
	# On narrow screens the items would reach behind the inspector: then they stand above it.
	var narrow: bool = inspector.visible and (root.size.x + inspector.size.x) / 2.0 + GAP > root.size.x - EDGE - items.get_combined_minimum_size().x
	var over: float = minf(bottom - inspector.size.y - GAP, -64.0) if narrow else -64.0
	_corner(items, Control.PRESET_BOTTOM_RIGHT, Vector2(-EDGE, over), Control.GROW_DIRECTION_BEGIN)
	goals.reset_size()
	goals.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 124)
	if message.visible:
		place_message()
	placing = false


## Above the inspector, however many lines that has now.
func place_message() -> void:
	message.reset_size()
	var above: int = maxi(210, ceili(inspector.size.y) + 70) if inspector.visible else 210
	message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, above)


## [param what] at [param offset] from the anchor of [param preset], growing upward and [param sideways], as small as it can be.
static func _corner(what: Control, preset: Control.LayoutPreset, offset: Vector2, sideways: Control.GrowDirection) -> void:
	what.grow_horizontal = sideways
	what.grow_vertical = Control.GROW_DIRECTION_BEGIN
	what.set_anchors_preset(preset)
	what.offset_left = offset.x
	what.offset_right = offset.x
	what.offset_top = offset.y
	what.offset_bottom = offset.y

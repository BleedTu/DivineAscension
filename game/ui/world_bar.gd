class_name WorldBar
extends VBoxContainer
## The worlds as a row of planets under the top bar ([WorldPlanet]), the first world in the middle, subworlds
## smaller beside their parent; the world shown is ringed, with its name below the row. Left click a planet: see
## that world. Right click: what it is ([signal info_requested]). It grows and shrinks with the worlds the player
## knows ([method MapView.shown_worlds]).

signal info_requested(world: int)

## Pixels across one planet's place in the row.
const SLOT: float = 54.0

var map_view: MapView
## Pixels from the top of the screen.
var top: int = 44
## Called with a world index for the line of its tooltip under the name (wilds left); "" for none.
var describe: Callable = Callable()
var _row: HBoxContainer
var _name: Label
var _shown: Array[int] = []
## The game the planets were painted for: a new or loaded game paints them anew.
var _for_state: GameState = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 0)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 2)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 14)
	_name.add_theme_color_override("font_color", Color(0.95, 0.9, 0.75))
	_name.add_theme_color_override("font_outline_color", Color.BLACK)
	_name.add_theme_constant_override("outline_size", 5)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)


## Rebuilds the row when the worlds known changed; otherwise only marks the world shown.
func refresh() -> void:
	if Game.core == null or map_view == null:
		return
	var order: Array[int] = WorldPlanet.bar_order(Game.content, Game.core.state, MapView.shown_worlds())
	if order != _shown or _for_state != Game.core.state:
		_shown = order
		_for_state = Game.core.state
		for child: Node in _row.get_children():
			_row.remove_child(child)
			child.queue_free()
		# Empty places on the shorter side keep the middle world in the middle of the screen.
		var middle: int = order.find(_middle_world(order))
		var lean: int = (order.size() - 1 - middle) - middle
		for _place: int in maxi(lean, 0):
			_row.add_child(_gap())
		for index: int in order:
			_row.add_child(_planet(index))
		for _place: int in maxi(-lean, 0):
			_row.add_child(_gap())
	for child: Node in _row.get_children():
		(child as Control).queue_redraw()
	_name.text = MapView.world_name(map_view.world_index)
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, top)


## The world in the middle of the bar: the first world shown, or its parent when it is a subworld of one shown.
func _middle_world(order: Array[int]) -> int:
	var shown: Array[int] = MapView.shown_worlds()
	if shown.is_empty():
		return -1
	var state: GameState = Game.core.state
	var def: WorldDef = Game.content.get_world(state.worlds[shown[0]].def_id)
	var parent: int = state.world_index_of(def.subworld_of) if def != null and not def.subworld_of.is_empty() else -1
	return parent if order.has(parent) else shown[0]


func _gap() -> Control:
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(SLOT, SLOT)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


func _planet(index: int) -> Planet:
	var planet: Planet = Planet.new()
	planet.world = index
	planet.bar = self
	planet.texture = WorldPlanet.of(Game.content, Game.core.state, index)
	planet.custom_minimum_size = Vector2(SLOT, SLOT)
	planet.gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click == null or not click.pressed:
			return
		if click.button_index == MOUSE_BUTTON_LEFT:
			map_view.show_world(index)
			planet.accept_event()
		elif click.button_index == MOUSE_BUTTON_RIGHT:
			info_requested.emit(index)
			planet.accept_event())
	return planet


## The tooltip of world [param index]: its name, where it lies, and [member describe]'s line.
func tooltip_of(index: int) -> String:
	var lines: PackedStringArray = PackedStringArray([MapView.world_name(index)])
	var where: String = WorldBar.place_of(index)
	if not where.is_empty():
		lines.append(where)
	if describe.is_valid():
		var extra: String = describe.call(index)
		if not extra.is_empty():
			lines.append(extra)
	var own: String = own_text(index)
	if not own.is_empty():
		lines.append(own)
	lines.append(Lang.t("Left click: go there.  Right click: about this world."))
	return "\n".join(lines)


## How many armies and sites the player has on world [param index]; "" for none.
static func own_text(index: int) -> String:
	var state: GameState = Game.core.state
	var armies: int = state.armies_of(state.current().id).filter(func(army: ArmyState) -> bool: return army.pos.world == index).size()
	var sites: int = state.sites_of(state.current().id).filter(func(site: SiteState) -> bool: return site.pos.world == index).size()
	var parts: PackedStringArray = PackedStringArray()
	if armies > 0:
		parts.append(Lang.n("%d army of yours", "%d armies of yours", armies) % armies)
	if sites > 0:
		parts.append(Lang.n("%d site of yours", "%d sites of yours", sites) % sites)
	return ", ".join(parts)


## "Above the Mortal Realm" for a subworld, "" for a world of its own.
static func place_of(index: int) -> String:
	var state: GameState = Game.core.state
	var def: WorldDef = Game.content.get_world(state.worlds[index].def_id)
	var parent: int = state.world_index_of(def.subworld_of) if def != null and not def.subworld_of.is_empty() else -1
	if parent < 0:
		return ""
	var where: String = Lang.t("Above %s") if def.layer == WorldDef.ABOVE else Lang.t("Beneath %s")
	return where % MapView.world_name(parent)


## One planet: lit and ringed when its world is shown, a soft glow under the mouse.
class Planet:
	extends Control

	var world: int = -1
	var bar: WorldBar
	var texture: Texture2D
	var _hovered: bool = false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		# Any text, so the tooltip shows; the text itself comes from _get_tooltip.
		tooltip_text = " "
		mouse_entered.connect(func() -> void:
			_hovered = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			_hovered = false
			queue_redraw())

	func _get_tooltip(_at_position: Vector2) -> String:
		return bar.tooltip_of(world)

	func _draw() -> void:
		var shown: bool = bar.map_view != null and bar.map_view.world_index == world
		var middle: Vector2 = size * 0.5
		if shown:
			draw_circle(middle, size.x * 0.5, Color(1.0, 0.85, 0.45, 0.22))
		elif _hovered:
			draw_circle(middle, size.x * 0.5, Color(1, 1, 1, 0.12))
		if texture != null:
			var tint: Color = Color.WHITE if shown or _hovered else Color(0.8, 0.8, 0.8)
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false, tint)
		if not WorldBar.own_text(world).is_empty():
			# Somebody of the player is there.
			draw_circle(Vector2(size.x - 9.0, size.y - 9.0), 6.0, Color(0.1, 0.09, 0.08))
			draw_circle(Vector2(size.x - 9.0, size.y - 9.0), 4.0, Color(0.55, 0.95, 0.5))
		if shown:
			draw_arc(middle, size.x * 0.5 - 1.0, 0.0, TAU, 40, Color(1.0, 0.85, 0.45), 2.0, true)

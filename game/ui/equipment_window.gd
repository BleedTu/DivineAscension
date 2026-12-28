class_name EquipmentWindow
extends ModalPanel
## What one unit wears and what its army carries (U, the bag on the commander's card, or a unit's stats). On the left the unit with its
## slots around it, as its race has them ([method ContentDB.slots_of]); its traits; and its numbers with what its items add. On the right
## the army's baggage and what lies on the ground here. Items are dragged; a double click or a right click puts one on, takes it off or
## picks it up. The five tiers are explained by the icon at the top right.

const LEFT_WIDTH: float = 470.0
const CELL: float = 62.0
const SLOT: float = 60.0
const JEWEL: float = 42.0
const COLUMNS: int = 8
const GAP: int = 5
const ROWS: int = 3
const GROUND_ROWS: int = 2
## The slots left and right of the figure, from the top; those below it.
const LEFT: PackedStringArray = ["head", "body", "hands", "feet"]
const RIGHT: PackedStringArray = ["weapon", "shield", "relic"]
const BELOW: PackedStringArray = ["necklace", "ring"]
const NUMBERS: PackedStringArray = ["attack", "strength", "armor", "defense", "morale", "magic_resistance"]
const MORE: Color = Color(0.18, 0.46, 0.16)
const LESS: Color = Color(0.66, 0.16, 0.1)

var army_id: int = -1
var unit_id: int = 0
var _hint: Label


func _ready() -> void:
	super()
	Game.command_refused.connect(func(reason: String) -> void:
		if visible and _hint != null and is_instance_valid(_hint):
			_hint.text = reason)


## U closes it as well.
func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if visible and key != null and key.pressed and not key.echo and key.physical_keycode == KEY_U:
		close()
		get_viewport().set_input_as_handled()
		return
	super(event)


## Opens for unit [param unit] of the player's army [param army] (its commander when [param unit] is 0).
func open(army: int, unit: int = 0) -> void:
	army_id = army
	unit_id = unit
	refresh()


## For screenshots: gives army [param army] some items, puts some on the ground, and opens (not for [param how] "map"); a kind of unit as
## [param how] joins the army and is shown.
func demo(army: int, how: String) -> void:
	var state: GameState = Game.core.state
	var of: ArmyState = state.get_army(army)
	for id: String in ["sunsteel_blade", "iron_helm", "oak_shield", "jade_amulet", "copper_ring", "silver_ring", "war_banner", "boots_of_striding", "scale_mail",
			"shadow_dagger", "troll_hide", "two_handed_sword", "travellers_bag", "hand_of_the_creator", "eye_of_the_creator"]:
		Items.give(Game.content, state, of, id)
	var lying: Array[ItemState] = []
	for id: String in ["iron_helm", "copper_ring", "gilded_idol"]:
		lying.append(ItemState.create(state.new_id(), id))
	state.drop(of.pos, lying)
	state.drop(WorldPos.at(of.pos.world, of.pos.cell + Vector2i(2, 0)), [ItemState.create(state.new_id(), "iron_helm"), ItemState.create(state.new_id(), "scale_mail")] as Array[ItemState])
	Game.events_happened.emit([] as Array[GameEvent])
	if Game.content.get_unit(how) != null:
		of.units.append(UnitState.create(state.new_id(), Game.content.get_unit(how)))
		open(army, of.units[of.size() - 1].id)
	elif how != "map":
		open(army)


func _army() -> ArmyState:
	var army: ArmyState = Game.core.state.get_army(army_id) if Game.core != null else null
	return army if army != null and army.owner == Game.core.state.current().id else null


func refresh() -> void:
	clear_body()
	var army: ArmyState = _army()
	var unit: UnitState = null
	if army != null:
		unit = Items.unit_in(army, unit_id)
		if unit == null:
			unit = army.commander()
		if unit == null and not army.is_empty():
			unit = army.units[0]
	if unit == null:
		visible = false
		return
	unit_id = unit.id
	visible = true
	set_title(Lang.t("Equipment"))
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	body.add_child(columns)
	columns.add_child(_figure_side(army, unit))
	columns.add_child(_bag_side(army, unit))
	_hint = Parchment.label("", Color(0.95, 0.62, 0.5), 15)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_hint)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_child(ModalPanel.exit_button(close))
	body.add_child(foot)


# --- The unit ---

func _figure_side(army: ArmyState, unit: UnitState) -> VBoxContainer:
	var side: VBoxContainer = VBoxContainer.new()
	side.custom_minimum_size = Vector2(LEFT_WIDTH, 0)
	side.add_theme_constant_override("separation", 8)
	var def: UnitDef = Traits.fighting_def(Game.content, army, unit)
	side.add_child(ModalPanel.header(def.name))
	var doll: HBoxContainer = HBoxContainer.new()
	doll.alignment = BoxContainer.ALIGNMENT_CENTER
	doll.add_theme_constant_override("separation", 18)
	doll.add_child(_slots(army, unit, LEFT))
	doll.add_child(_middle(army, unit))
	doll.add_child(_slots(army, unit, RIGHT))
	side.add_child(Parchment.box(doll))
	side.add_child(_traits(def, Traits.held(Game.content, army, unit)))
	side.add_child(Parchment.box(_numbers(army, unit, def)))
	return side


func _slots(army: ArmyState, unit: UnitState, kinds: PackedStringArray) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	column.custom_minimum_size = Vector2(SLOT + 24.0, 4.0 * (SLOT + 20.0))
	for kind: String in kinds:
		for place: int in Items.places(Game.content, Game.content.get_unit(unit.def_id), kind):
			var cell: ItemCell = _slot(army, unit, kind, place, SLOT)
			cell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			column.add_child(cell)
			var named: Label = Parchment.label(Lang.t(kind.capitalize()), Parchment.FADED_INK, 12)
			named.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			column.add_child(named)
	return column


## The figure, and under it the necklace and the rings.
func _middle(army: ArmyState, unit: UnitState) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stand: PanelContainer = PanelContainer.new()
	var look: StyleBoxFlat = StyleBoxFlat.new()
	look.bg_color = Color("c9b88e")
	look.border_color = Color("a08a5c")
	look.set_border_width_all(1)
	look.set_corner_radius_all(6)
	stand.add_theme_stylebox_override("panel", look)
	stand.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var figure: Figure = Figure.new()
	figure.art = PlaceholderArt.smooth_texture("units", unit.def_id)
	figure.custom_minimum_size = Vector2(200, 200)
	stand.add_child(figure)
	column.add_child(stand)
	var jewels: HBoxContainer = HBoxContainer.new()
	jewels.alignment = BoxContainer.ALIGNMENT_CENTER
	jewels.add_theme_constant_override("separation", 5)
	for kind: String in BELOW:
		for place: int in Items.places(Game.content, Game.content.get_unit(unit.def_id), kind):
			jewels.add_child(_slot(army, unit, kind, place, JEWEL))
	column.add_child(jewels)
	return column


func _slot(army: ArmyState, unit: UnitState, kind: String, place: int, side: float) -> ItemCell:
	var cell: ItemCell = ItemCell.create(ItemCell.Where.WORN, side, Items.worn_in(Game.content, army, unit.id, kind, place), kind, place)
	cell.accepts = func(from: ItemCell) -> bool: return from.def.slot == kind
	cell.sent.connect(func(of: ItemCell) -> void: _submit([EquipItemCommand.create(army.owner, army.id, of.item.id, ItemState.BAGGAGE)]))
	cell.dropped.connect(func(from: ItemCell, onto: ItemCell) -> void: _wear(from, onto.place))
	return cell


func _traits(def: UnitDef, timed: Dictionary[String, int]) -> HFlowContainer:
	var row: HFlowContainer = HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	row.custom_minimum_size = Vector2(LEFT_WIDTH, TraitIcon.SIDE)
	row.add_child(Parchment.label(Lang.t("Traits"), Color(0.75, 0.72, 0.64), 15))
	if def.traits.is_empty():
		row.add_child(Parchment.label(Lang.t("none"), Color(0.6, 0.57, 0.5), 15))
	for trait_id: String in def.traits:
		var trait_def: TraitDef = Game.content.get_trait(trait_id)
		if trait_def != null:
			var icon: TraitIcon = TraitIcon.create(trait_def, timed[trait_id] if timed.has(trait_id) else Traits.FOREVER)
			icon.toggle_mode = false
			icon.tooltip_text = icon.tooltip_text.trim_suffix("\n" + Lang.t("Click for its full effects."))
			row.add_child(icon)
	return row


## The numbers items change, small, with what this unit's items add.
func _numbers(army: ArmyState, unit: UnitState, def: UnitDef) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 1)
	for stat: String in NUMBERS:
		var added: int = 0
		for item: ItemState in Items.all_worn(army, unit.id):
			var item_def: ItemDef = Game.content.get_item(item.def_id)
			added += item_def.bonus[stat] if item_def != null and item_def.bonus.has(stat) else 0
		var words: Label = Parchment.label(Lang.t(stat.capitalize()), Parchment.FADED_INK, 14)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(words)
		var number: HBoxContainer = HBoxContainer.new()
		number.custom_minimum_size = Vector2(46, 0)
		var value: int = def.get(stat)
		number.add_child(Parchment.label(Lang.t("fearless") if stat == "morale" and value >= UnitDef.FEARLESS else str(value), Parchment.INK, 14))
		if added != 0:
			number.add_child(Parchment.label("%+d" % added, MORE if added > 0 else LESS, 14))
		grid.add_child(number)
	return grid


# --- What the army carries, and what lies here ---

func _bag_side(army: ArmyState, unit: UnitState) -> VBoxContainer:
	var side: VBoxContainer = VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	var carried: Array[ItemState] = Items.baggage(army)
	var room: int = Items.room_of(Game.content, army)
	var top: PanelContainer = ModalPanel.header(Lang.t("Baggage   %d / %d") % [carried.size(), room], Color(0.95, 0.5, 0.42) if carried.size() > room else Color(0.93, 0.86, 0.68))
	if carried.size() > room:
		top.tooltip_text = Lang.t("More than the baggage holds. What is too much is left on the ground when the month ends.")
	top.add_child(_tiers_icon())
	side.add_child(top)
	var bag: Callable = func(from: ItemCell) -> bool: return from.where != ItemCell.Where.BAGGAGE
	var cells: Array[Control] = []
	for index: int in maxi(maxi(room, carried.size()), COLUMNS * ROWS):
		var cell: ItemCell = ItemCell.create(ItemCell.Where.BAGGAGE, CELL, carried[index] if index < carried.size() else null)
		if index >= room and cell.item == null:
			cell.modulate = Color(1, 1, 1, 0.35)
		cell.accepts = bag
		cell.rival = _rival(army, unit, cell.def)
		cell.sent.connect(func(of: ItemCell) -> void: _wear(of, -1))
		cell.dropped.connect(func(from: ItemCell, _onto: ItemCell) -> void: _put_away(from))
		cells.append(cell)
	side.add_child(Parchment.box(_grid(cells, ROWS)))
	side.add_child(ModalPanel.header(Lang.t("On the ground here")))
	var lying: Array[ItemState] = Items.on_ground(Game.core.state, army.pos)
	var ground: Callable = func(from: ItemCell) -> bool: return from.where != ItemCell.Where.GROUND
	cells = []
	# The last place is the button that takes everything.
	for index: int in maxi(ceili((lying.size() + 1) / float(COLUMNS)), GROUND_ROWS) * COLUMNS - 1:
		var cell: ItemCell = ItemCell.create(ItemCell.Where.GROUND, CELL, lying[index] if index < lying.size() else null)
		cell.accepts = ground
		cell.rival = _rival(army, unit, cell.def)
		cell.sent.connect(func(of: ItemCell) -> void: _submit([TakeItemsCommand.create(army.owner, army.id, [of.item.id] as Array[int])]))
		cell.dropped.connect(func(from: ItemCell, _onto: ItemCell) -> void:
			_submit([TakeItemsCommand.create(army.owner, army.id, [from.item.id] as Array[int], true)]))
		cells.append(cell)
	cells.append(_take_all(army, lying.is_empty()))
	side.add_child(Parchment.box(_grid(cells, GROUND_ROWS)))
	return side


## [param cells] in rows, [param rows] of them seen at once, more by scrolling.
static func _grid(cells: Array[Control], rows: int) -> Control:
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	for cell: Control in cells:
		grid.add_child(cell)
	if cells.size() <= rows * COLUMNS:
		return grid
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(COLUMNS * (CELL + GAP) + 8.0, rows * (CELL + GAP) - GAP)
	scroll.add_child(grid)
	return scroll


## The small icon at the right of the baggage's header; its tooltip names the five tiers in their colours.
func _tiers_icon() -> TiersIcon:
	var icon: TiersIcon = TiersIcon.new()
	icon.custom_minimum_size = Vector2(24, 24)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_END
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.tooltip_text = Lang.t("How rare items are")
	return icon


func _take_all(army: ArmyState, nothing: bool) -> Button:
	var made: Button = Button.new()
	made.custom_minimum_size = Vector2(CELL, CELL)
	made.focus_mode = Control.FOCUS_NONE
	made.icon = PlaceholderArt.smooth_texture("ui", "take")
	made.expand_icon = true
	made.disabled = nothing
	made.tooltip_text = Lang.t("Nothing lies on the ground here.") if nothing else Lang.t("Take everything")
	ModalPanel.solid(made)
	made.pressed.connect(func() -> void: _submit([TakeItemsCommand.create(army.owner, army.id)]))
	return made


## What would come off [param unit] for an item of kind [param def]: the shield or weapon in the way, else what it wears in the last of its
## places for such items when all are taken.
static func _rival(army: ArmyState, unit: UnitState, def: ItemDef) -> ItemDef:
	if def == null or def.is_loose() or not def.fuses.is_empty() or Items.free_place(Game.content, army, unit, def) >= 0:
		return null
	var worn: Array[ItemState] = Items.worn(Game.content, army, unit.id, def.slot)
	var off: ItemState = worn[0] if not worn.is_empty() else Items.in_the_way(Game.content, army, unit.id, def)
	return Game.content.get_item(off.def_id) if off != null else null


# --- Moving items ---

## Puts the item in [param from] on the unit (what nobody can wear it uses), in place [param place] (-1: where there is one).
func _wear(from: ItemCell, place: int) -> void:
	var army: ArmyState = _army()
	var commands: Array[Command] = []
	if from.where == ItemCell.Where.GROUND:
		commands.append(TakeItemsCommand.create(army.owner, army.id, [from.item.id] as Array[int]))
	if from.def.is_loose():
		commands.append(UseItemCommand.create(army.owner, army.id, from.item.id, unit_id))
	else:
		commands.append(EquipItemCommand.create(army.owner, army.id, from.item.id, unit_id, place))
	var outside: bool = from.def.digs or not from.def.shows.is_empty()
	_submit(commands)
	if outside and _hint.text.is_empty():
		# What comes of it is seen on the map.
		close()


func _put_away(from: ItemCell) -> void:
	var army: ArmyState = _army()
	if from.where == ItemCell.Where.GROUND:
		_submit([TakeItemsCommand.create(army.owner, army.id, [from.item.id] as Array[int])])
	else:
		_submit([EquipItemCommand.create(army.owner, army.id, from.item.id, ItemState.BAGGAGE)])


## Gives the commands one after the other until one is refused (the reason shows below), and shows how things are now.
func _submit(commands: Array[Command]) -> void:
	for command: Command in commands:
		var check: CommandResult = command.validate(Game.content, Game.core.state)
		if not check.ok:
			refresh()
			_hint.text = check.reason
			return
		Game.submit(command)
	refresh()


## The unit's picture in the middle, without the empty edges the sprites have: as large as it fits, but not so large that the pixels of a
## small one stand out.
class Figure:
	extends Control

	const EDGE: float = 14.0
	## Screen pixels for a pixel of the picture at most.
	const LARGEST: float = 4.0
	var art: CanvasTexture

	func _draw() -> void:
		if art == null or art.diffuse_texture == null:
			return
		var full: Rect2 = Rect2(Vector2.ZERO, art.diffuse_texture.get_size())
		var image: Image = art.diffuse_texture.get_image()
		if image != null:
			if image.is_compressed():
				image.decompress()
			full = Rect2(image.get_used_rect())
		var room: Vector2 = size - Vector2.ONE * EDGE * 2.0
		var side: Vector2 = full.size * minf(minf(room.x / full.size.x, room.y / full.size.y), LARGEST)
		draw_texture_rect_region(art, Rect2((size - side) * 0.5, side), full)


## Five little frames in the colours of the tiers.
class TiersIcon:
	extends Control

	func _draw() -> void:
		var step: float = size.x / 3.0
		for index: int in ItemDef.TIERS.size():
			var at: Vector2 = Vector2(index % 3, floori(index / 3.0)) * step + Vector2(step * 0.5 if index >= 3 else 0.0, size.y * 0.16)
			draw_rect(Rect2(at + Vector2.ONE, Vector2.ONE * (step - 2.0)), ItemCell.TIER_COLORS[ItemDef.TIERS[index]])

	func _make_custom_tooltip(_for_text: String) -> Object:
		var column: VBoxContainer = VBoxContainer.new()
		column.add_theme_constant_override("separation", 4)
		for tier: String in ItemDef.TIERS:
			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var mark: ColorRect = ColorRect.new()
			mark.color = ItemCell.TIER_COLORS[tier]
			mark.custom_minimum_size = Vector2(14, 14)
			mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(mark)
			row.add_child(Parchment.label(Lang.t(tier.capitalize()), Color(0.93, 0.89, 0.78), 15))
			column.add_child(row)
		return ItemCell.tooltip_panel(column, Color(0.72, 0.64, 0.5))

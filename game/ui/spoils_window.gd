class_name SpoilsWindow
extends ModalPanel
## What your armies took from those they beat: opens by itself when there is something, with a row for each army that took any. The items
## are the army's already (its commander wears what there was a place for); the bag opens its equipment.

signal equipment_requested(army_id: int)

const CELL: float = 62.0
const COLUMNS: int = 8

## Army id -> the ids of the items' kinds it took.
var _taken: Dictionary[int, PackedStringArray] = {}


## Opens when [param events] tell of items the player in turn took in battle.
func show_for(events: Array[GameEvent]) -> void:
	_taken.clear()
	for event: GameEvent in events:
		if event.type == GameEvent.ITEM_FOUND and DictRead.get_string(event.data, "source") == "loot" \
				and DictRead.get_int(event.data, "player") == Game.core.state.current().id:
			_add(DictRead.get_int(event.data, "army"), DictRead.get_string(event.data, "def"))
	if not _taken.is_empty():
		_build()


## Shows that army [param army_id] took items of the kinds [param defs].
func show_items(army_id: int, defs: PackedStringArray) -> void:
	_taken.clear()
	for def_id: String in defs:
		_add(army_id, def_id)
	_build()


func _add(army_id: int, def_id: String) -> void:
	var so_far: PackedStringArray = _taken[army_id] if _taken.has(army_id) else PackedStringArray()
	so_far.append(def_id)
	_taken[army_id] = so_far


func _build() -> void:
	clear_body()
	set_title(Lang.t("Spoils"))
	for army_id: int in _taken:
		var army: ArmyState = Game.core.state.get_army(army_id)
		if army == null or army.units.is_empty():
			continue
		var leader: UnitState = army.commander()
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		var portrait: TextureRect = Parchment.portrait(leader.def_id if leader != null else army.units[0].def_id, CELL)
		line.add_child(portrait)
		var grid: GridContainer = GridContainer.new()
		grid.columns = mini(COLUMNS, _taken[army_id].size())
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for def_id: String in _taken[army_id]:
			grid.add_child(ItemCell.create(ItemCell.Where.SHOWN, CELL, ItemState.create(0, def_id)))
		line.add_child(grid)
		var open: Button = ModalPanel.button("", func() -> void:
			close()
			equipment_requested.emit(army_id))
		open.custom_minimum_size = Vector2(52, 48)
		open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		open.icon = PlaceholderArt.smooth_texture("ui", "bag")
		open.expand_icon = true
		open.tooltip_text = Lang.t("Equipment (U)")
		ModalPanel.solid(open)
		line.add_child(open)
		var box: PanelContainer = Parchment.box(line)
		box.custom_minimum_size = Vector2(380, 0)
		body.add_child(box)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_child(ModalPanel.exit_button(close))
	body.add_child(foot)
	visible = body.get_child_count() > 2

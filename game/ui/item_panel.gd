class_name ItemPanel
extends PanelContainer
## The items the selected army carries: who wears each, what it does, and buttons to put it on the army's
## commander, take it off into the baggage, or hand it to another of your armies on the same tile. Items
## with art (assets/items/<id>.png, 32x32 or 64x64) show their icon.

const ICON: Vector2 = Vector2(32, 32)

var _list: VBoxContainer


func _ready() -> void:
	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(360, 0)
	add_child(_list)
	visible = false


## Shows the items of [param army_id] (or hides the panel when it carries none or is not yours).
func show_for(army_id: int) -> void:
	for child: Node in _list.get_children():
		child.queue_free()
	var state: GameState = Game.core.state if Game.core != null else null
	var army: ArmyState = state.get_army(army_id) if state != null else null
	if army == null or army.items.is_empty() or army.owner != state.current().id or state.is_over():
		visible = false
		return
	visible = true
	var title: Label = Label.new()
	title.text = Lang.t("Items")
	_list.add_child(title)
	var leader: UnitState = army.commander()
	var leader_def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null else null
	var others: Array[ArmyState] = []
	for other: ArmyState in state.armies_at(army.pos):
		if other.id != army.id and other.owner == army.owner:
			others.append(other)
	for item: ItemState in army.items:
		var def: ItemDef = Game.content.get_item(item.def_id)
		if def == null:
			continue
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_list.add_child(row)
		var art: CanvasTexture = PlaceholderArt.smooth_texture("items", def.id)
		if art != null:
			var icon: TextureRect = TextureRect.new()
			icon.texture = art
			icon.custom_minimum_size = ICON
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.tooltip_text = def.describe()
			row.add_child(icon)
		var label: Label = Label.new()
		label.text = "%s (%s)%s" % [def.name, Lang.t(def.slot), "" if item.bearer != ItemState.BAGGAGE else Lang.t(", baggage")]
		label.tooltip_text = def.describe()
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if item.bearer != ItemState.BAGGAGE:
			row.add_child(_button(Lang.t("Take off"), EquipItemCommand.create(army.owner, army.id, item.id, ItemState.BAGGAGE)))
		elif leader != null and Items.can_wear(leader_def):
			row.add_child(_button(Lang.t("Wear"), EquipItemCommand.create(army.owner, army.id, item.id, leader.id)))
		for other: ArmyState in others:
			var other_leader: UnitState = other.commander()
			var other_def: UnitDef = Game.content.get_unit(other_leader.def_id) if other_leader != null else null
			var give: Button = _button(Lang.t("Give"), GiveItemCommand.create(army.owner, army.id, item.id, other.id))
			give.tooltip_text = Lang.t("Hand it to the army of the %s here.") % (other_def.name if other_def != null else Lang.t("other commander"))
			row.add_child(give)


func _button(text: String, command: Command) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	var check: CommandResult = command.validate(Game.content, Game.core.state)
	button.disabled = not check.ok
	if not check.ok:
		button.tooltip_text = check.reason
	button.pressed.connect(func() -> void: Game.submit(command))
	return button

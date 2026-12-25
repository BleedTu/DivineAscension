extends GutTest
## The equipment window ([EquipmentWindow]): the slots of the unit's race, and moving items between unit, baggage and ground.

var _window: EquipmentWindow
var _army: ArmyState


func before_each() -> void:
	var setup: GameSetup = Game.default_setup(7, "", 64)
	Game.start_new_game(setup)
	for army: ArmyState in Game.core.state.armies_of(0):
		if not army.leaderless() and not Builders.leads(Game.content, army):
			_army = army
	_window = EquipmentWindow.new()
	add_child_autofree(_window)


func after_all() -> void:
	Game.start_new_game(Game.default_setup(1, "", 64))


func _give(def_id: String) -> ItemState:
	return Items.give(Game.content, Game.core.state, _army, def_id)


## The cells of the window in [param where].
func _cells(where: ItemCell.Where) -> Array[ItemCell]:
	var found: Array[ItemCell] = []
	for node: Node in _window.find_children("*", "ItemCell", true, false):
		var cell: ItemCell = node as ItemCell
		if cell.where == where:
			found.append(cell)
	return found


func _with(where: ItemCell.Where, item: ItemState) -> ItemCell:
	for cell: ItemCell in _cells(where):
		if cell.item == item:
			return cell
	return null


func _slot(kind: String, place: int = 0) -> ItemCell:
	for cell: ItemCell in _cells(ItemCell.Where.WORN):
		if cell.slot == kind and cell.place == place:
			return cell
	return null


func test_it_shows_the_slots_of_the_race() -> void:
	_window.open(_army.id)
	assert_true(_window.visible)
	assert_eq(_cells(ItemCell.Where.WORN).size(), 13, "a human")
	assert_eq(_cells(ItemCell.Where.BAGGAGE).size(), Game.content.baggage)
	var bear: UnitState = UnitState.create(Game.core.state.new_id(), Game.content.get_unit("bear"))
	_army.units.append(bear)
	_window.open(_army.id, bear.id)
	assert_eq(_cells(ItemCell.Where.WORN).size(), 2, "an animal")


func test_a_double_click_puts_on_and_takes_off() -> void:
	var helm: ItemState = _give("iron_helm")
	_window.open(_army.id)
	_slot("head").sent.emit(_slot("head"))
	assert_eq(helm.bearer, ItemState.BAGGAGE)
	var cell: ItemCell = _with(ItemCell.Where.BAGGAGE, helm)
	assert_not_null(cell, "shown in the baggage now")
	cell.sent.emit(cell)
	assert_eq(helm.bearer, _army.leader_id)


func test_items_are_dragged_where_they_fit() -> void:
	var ring: ItemState = _give("copper_ring")
	_window.open(_army.id)
	var from: ItemCell = _with(ItemCell.Where.WORN, ring)
	assert_false(_slot("head")._can_drop_data(Vector2.ZERO, from), "no ring on the head")
	assert_true(_slot("ring", 3)._can_drop_data(Vector2.ZERO, from))
	_slot("ring", 3)._drop_data(Vector2.ZERO, from)
	assert_eq(ring.place, 3)
	from = _with(ItemCell.Where.WORN, ring)
	var ground: ItemCell = _cells(ItemCell.Where.GROUND)[0]
	assert_true(ground._can_drop_data(Vector2.ZERO, from))
	ground._drop_data(Vector2.ZERO, from)
	assert_eq(Items.on_ground(Game.core.state, _army.pos), [ring] as Array[ItemState])
	from = _with(ItemCell.Where.GROUND, ring)
	_slot("ring", 1)._drop_data(Vector2.ZERO, from)
	assert_eq([ring.bearer, ring.place], [_army.leader_id, 1], "from the ground onto a finger")


func test_everything_on_the_ground_is_taken_at_once() -> void:
	var state: GameState = Game.core.state
	state.drop(_army.pos, [ItemState.create(state.new_id(), "iron_helm"), ItemState.create(state.new_id(), "copper_ring")] as Array[ItemState])
	_window.open(_army.id)
	for node: Node in _window.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.tooltip_text == Lang.t("Take everything"):
			assert_false(button.disabled)
			button.pressed.emit()
			break
	assert_eq(_army.items.size(), 2)
	assert_true(state.ground.is_empty())


func test_the_tooltip_compares_with_what_would_come_off() -> void:
	_give("iron_helm")
	var circlet: ItemState = _give("circlet_of_focus")
	_window.open(_army.id)
	var cell: ItemCell = _with(ItemCell.Where.BAGGAGE, circlet)
	assert_eq(cell.rival.id, "iron_helm")
	var changes: Array[Label] = ItemCell.differences(cell.def, cell.rival)
	assert_gt(changes.size(), 0)
	for change: Label in changes:
		change.free()
	var tip: Object = cell._make_custom_tooltip("")
	assert_true(tip is Control)
	tip.free()


func test_the_spoils_open_with_what_was_taken() -> void:
	var spoils: SpoilsWindow = SpoilsWindow.new()
	add_child_autofree(spoils)
	spoils.show_for([] as Array[GameEvent])
	assert_false(spoils.visible)
	var item: ItemState = _give("scale_mail")
	spoils.show_for([Items.found_event(_army, item, "site")] as Array[GameEvent])
	assert_false(spoils.visible, "a find is told in the messages")
	spoils.show_for([Items.found_event(_army, item, "loot")] as Array[GameEvent])
	assert_true(spoils.visible)
	assert_eq(spoils.find_children("*", "ItemCell", true, false).size(), 1)

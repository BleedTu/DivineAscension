extends GutTest
## The new game window: the kind of world, with a description of each, and what is picked is played.

var dialog: NewGameDialog


func before_each() -> void:
	dialog = NewGameDialog.new()
	add_child_autofree(dialog)


func test_every_kind_of_world_says_what_it_is() -> void:
	var order: PackedStringArray = Game.content.world_type_order
	assert_eq(dialog._world.item_count, order.size())
	assert_eq(dialog.world_type(), order[0], "the usual world is picked")
	for index: int in order.size():
		var type: WorldTypeDef = Game.content.world_types[order[index]]
		assert_eq(dialog._world.get_item_text(index), type.name)
		assert_eq(dialog._world.get_popup().get_item_tooltip(index), type.description)
	dialog._world.select(1)
	dialog._world.item_selected.emit(1)
	assert_eq(dialog._world.tooltip_text, Game.content.world_types[order[1]].description, "the button tells about the picked one")


func test_the_picked_world_is_played() -> void:
	dialog._world.select(Game.content.world_type_order.find("two_lands"))
	dialog._size.select(0)
	for child: Node in dialog.get_child(0).get_children():
		var button: Button = child as Button
		if button != null and not button is CheckBox and button.text == Game.content.get_faction(Game.content.faction_order[0]).name:
			button.pressed.emit()
			break
	assert_true(Game.loading, "made while a screen shows how far it is")
	await Game.loading_ended
	assert_eq(Game.core.setup.world_type, "two_lands")
	assert_eq(Game.core.setup.map_size, 64)

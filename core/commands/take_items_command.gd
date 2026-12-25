class_name TakeItemsCommand
extends Command
## Picks up what lies on the ground where one of the player's armies stands ([member GameState.ground]), as far as its baggage has room;
## or leaves items from its baggage there. Costs no action points. Putting an item down and taking it up with another army hands it over.

const TYPE: String = "take_items"

var army_id: int = 0
## The items; empty: everything there is (what is worth most first).
var item_ids: Array[int] = []
## Leaves them on the ground instead.
var leave: bool = false


static func create(player_id: int, army: int, items: Array[int] = [], leaving: bool = false) -> TakeItemsCommand:
	var command: TakeItemsCommand = TakeItemsCommand.new()
	command.player = player_id
	command.army_id = army
	command.item_ids = items.duplicate()
	command.leave = leaving
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if leave:
		if item_ids.is_empty():
			return CommandResult.refused(Lang.t("Nothing to change."))
		for item_id: int in item_ids:
			var carried: ItemState = army.get_item(item_id)
			if carried == null:
				return CommandResult.refused(Lang.t("The army does not carry that item."))
			if carried.bound:
				return CommandResult.refused(Lang.t("It cannot be put away or given away."))
		return CommandResult.accepted()
	var lying: Array[ItemState] = Items.on_ground(state, army.pos)
	if lying.is_empty():
		return CommandResult.refused(Lang.t("Nothing lies on the ground here."))
	for item_id: int in item_ids:
		if not lying.any(func(item: ItemState) -> bool: return item.id == item_id):
			return CommandResult.refused(Lang.t("It does not lie here."))
	if Items.baggage(army).size() + maxi(item_ids.size(), 1) > Items.room_of(content, army):
		return CommandResult.refused(Lang.t("The baggage is full."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	if leave:
		var put_down: Array[ItemState] = []
		for item_id: int in item_ids:
			var item: ItemState = army.get_item(item_id)
			army.items.erase(item)
			put_down.append(item)
		state.drop(army.pos, put_down)
	elif item_ids.is_empty():
		Items.take_all(content, state, army)
	else:
		for item: ItemState in Items.on_ground(state, army.pos):
			if item_ids.has(item.id):
				Items.pick_up(state, army.pos, army, item)
	return [GameEvent.make(GameEvent.ITEM_MOVED, {"player": player, "army": army_id, "items": item_ids.duplicate(), "left": leave})]


func _fields() -> Dictionary:
	return {"army": army_id, "items": item_ids.duplicate(), "leave": leave}


static func from_fields(data: Dictionary) -> TakeItemsCommand:
	var items: Array[int] = []
	for value: Variant in DictRead.get_array(data, "items"):
		items.append(roundi(DictRead.to_float(value)))
	return TakeItemsCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), items, DictRead.get_bool(data, "leave", false))

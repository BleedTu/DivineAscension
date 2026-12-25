class_name GiveItemCommand
extends Command
## Hands an item to another of the player's armies on the same tile. Its leader wears it if the slot is free;
## otherwise it goes into that army's baggage. Costs no action points.

const TYPE: String = "give_item"

var army_id: int = 0
var item_id: int = 0
var to_army_id: int = 0


static func create(player_id: int, army: int, item: int, to_army: int) -> GiveItemCommand:
	var command: GiveItemCommand = GiveItemCommand.new()
	command.player = player_id
	command.army_id = army
	command.item_id = item
	command.to_army_id = to_army
	return command


func type_name() -> String:
	return TYPE


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	var to: ArmyState = state.get_army(to_army_id)
	if army == null or army.owner != player or to == null or to.owner != player:
		return CommandResult.refused(Lang.t("Both armies must be yours."))
	if army.id == to.id:
		return CommandResult.refused(Lang.t("The army already carries it."))
	if not army.pos.equals(to.pos):
		return CommandResult.refused(Lang.t("The armies must stand on the same tile."))
	if army.get_item(item_id) == null:
		return CommandResult.refused(Lang.t("The army does not carry that item."))
	if army.get_item(item_id).bound:
		return CommandResult.refused(Lang.t("It cannot be put away or given away."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var to: ArmyState = state.get_army(to_army_id)
	var item: ItemState = army.get_item(item_id)
	army.items.erase(item)
	item.bearer = ItemState.BAGGAGE
	var holder: ArmyState = ArmyState.new()
	holder.items.append(item)
	Items.loot(content, holder, to)
	return [GameEvent.make(GameEvent.ITEM_MOVED, {"player": player, "army": army_id, "item": item_id, "to_army": to_army_id,
		"bearer": item.bearer})]


func _fields() -> Dictionary:
	return {"army": army_id, "item": item_id, "to_army": to_army_id}


static func from_fields(data: Dictionary) -> GiveItemCommand:
	return GiveItemCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_int(data, "item"),
		DictRead.get_int(data, "to_army"))

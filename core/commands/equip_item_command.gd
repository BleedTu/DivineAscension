class_name EquipItemCommand
extends Command
## Puts an item an army carries on one of its units (whatever it wore in that place goes to the baggage),
## or takes it off into the baggage. Costs no action points.

const TYPE: String = "equip_item"

var army_id: int = 0
var item_id: int = 0
## Unit id of the unit to wear it, or [constant ItemState.BAGGAGE] to take it off.
var unit_id: int = ItemState.BAGGAGE
## Which of its places for such items (a human has four for rings); -1: the first free one.
var place: int = -1


static func create(player_id: int, army: int, item: int, unit: int, in_place: int = -1) -> EquipItemCommand:
	var command: EquipItemCommand = EquipItemCommand.new()
	command.player = player_id
	command.army_id = army
	command.item_id = item
	command.unit_id = unit
	command.place = in_place
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	var item: ItemState = army.get_item(item_id)
	if item == null:
		return CommandResult.refused(Lang.t("The army does not carry that item."))
	if item.bearer == unit_id and (place < 0 or place == item.place):
		return CommandResult.refused(Lang.t("Nothing to change."))
	if item.bound and item.bearer != unit_id and item.bearer != ItemState.BAGGAGE:
		return CommandResult.refused(Lang.t("It cannot be put away or given away."))
	if unit_id == ItemState.BAGGAGE:
		return CommandResult.accepted()
	var wearer: UnitState = Items.unit_in(army, unit_id)
	var def: ItemDef = content.get_item(item.def_id)
	if wearer == null or def == null:
		return CommandResult.refused(Lang.t("That unit is not in the army."))
	if def.is_loose():
		return CommandResult.refused(Lang.t("Nobody can wear that."))
	if not def.fuses.is_empty() and wearer.traits.has(def.fuses):
		return CommandResult.refused(Lang.t("It burns in this body already."))
	var places: int = Items.places(content, content.get_unit(wearer.def_id), def.slot)
	if places <= maxi(place, 0):
		return CommandResult.refused(Lang.t("This unit cannot wear that."))
	if not def.fuses.is_empty():
		return CommandResult.accepted()
	var old: ItemState = Items.worn_in(content, army, unit_id, def.slot, maxi(place, 0))
	if old != null and old.bound and (place >= 0 or Items.free_place(content, army, wearer, def) < 0):
		return CommandResult.refused(Lang.t("What it wears there cannot be put away."))
	var blocking: ItemState = Items.in_the_way(content, army, unit_id, def)
	if blocking != null and blocking.bound:
		return CommandResult.refused(Lang.t("What it wears there cannot be put away."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var item: ItemState = army.get_item(item_id)
	Items.wear(content, army, item, unit_id, place)
	return [GameEvent.make(GameEvent.ITEM_MOVED, {"player": player, "army": army_id, "item": item_id, "bearer": unit_id})]


func _fields() -> Dictionary:
	return {"army": army_id, "item": item_id, "unit": unit_id, "place": place}


static func from_fields(data: Dictionary) -> EquipItemCommand:
	return EquipItemCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_int(data, "item"),
		DictRead.get_int(data, "unit"), DictRead.get_int(data, "place", -1))

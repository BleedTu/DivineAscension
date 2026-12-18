class_name EquipItemCommand
extends Command
## Puts an item an army carries on one of its commanders (whatever it wore in that slot goes to the baggage),
## or takes it off into the baggage. Costs no action points.

const TYPE: String = "equip_item"

var army_id: int = 0
var item_id: int = 0
## Unit id of the commander to wear it, or [constant ItemState.BAGGAGE] to take it off.
var unit_id: int = ItemState.BAGGAGE


static func create(player_id: int, army: int, item: int, unit: int) -> EquipItemCommand:
	var command: EquipItemCommand = EquipItemCommand.new()
	command.player = player_id
	command.army_id = army
	command.item_id = item
	command.unit_id = unit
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
	if item.bearer == unit_id:
		return CommandResult.refused(Lang.t("Nothing to change."))
	if unit_id == ItemState.BAGGAGE:
		return CommandResult.accepted()
	var wearer: UnitState = null
	for unit: UnitState in army.units:
		if unit.id == unit_id:
			wearer = unit
	if wearer == null or not Items.can_wear(content.get_unit(wearer.def_id)):
		return CommandResult.refused(Lang.t("Only a commander of this army can wear items."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var item: ItemState = army.get_item(item_id)
	Items.wear(content, army, item, unit_id)
	return [GameEvent.make(GameEvent.ITEM_MOVED, {"player": player, "army": army_id, "item": item_id, "bearer": unit_id})]


func _fields() -> Dictionary:
	return {"army": army_id, "item": item_id, "unit": unit_id}


static func from_fields(data: Dictionary) -> EquipItemCommand:
	return EquipItemCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_int(data, "item"),
		DictRead.get_int(data, "unit"))

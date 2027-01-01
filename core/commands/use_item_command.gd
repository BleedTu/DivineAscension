class_name UseItemCommand
extends Command
## Uses up an item from an army's baggage that nobody can wear ([constant ItemDef.LOOSE]): a unit swallows a consumable, a map shows its
## reader what it knows, a shovel digs where the army stands (it is kept, but digging takes the army's month; nothing else costs action
## points).

const TYPE: String = "use_item"

var army_id: int = 0
var item_id: int = 0
## The unit that swallows it; a map or a shovel needs none.
var unit_id: int = 0


static func create(player_id: int, army: int, item: int, unit: int = 0) -> UseItemCommand:
	var command: UseItemCommand = UseItemCommand.new()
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
	var def: ItemDef = content.get_item(item.def_id) if item != null else null
	if def == null:
		return CommandResult.refused(Lang.t("The army does not carry that item."))
	if not def.shows.is_empty():
		if Treasures.unknown_to(state, player, def.shows).is_empty():
			return CommandResult.refused(Lang.t("It shows no place you do not know already."))
		return CommandResult.accepted()
	if def.digs:
		if army.ap <= 0:
			return CommandResult.refused(Lang.t("The army has no time left to dig this month."))
		return CommandResult.accepted()
	if def.makes_commander:
		var unit: UnitState = Items.unit_in(army, unit_id)
		if unit == null:
			return CommandResult.refused(Lang.t("That unit is not in the army."))
		if content.commander_of(unit.def_id) == null:
			return CommandResult.refused(Lang.t("It is a commander already."))
		return CommandResult.accepted()
	if def.makes_hero:
		if not Cult.can_awaken(content, Items.unit_in(army, unit_id)):
			return CommandResult.refused(Lang.t("Only a commander can use it."))
		return CommandResult.accepted()
	if def.raises_hero:
		return CommandResult.accepted() if Cult.can_rise(content, state, army, Items.unit_in(army, unit_id), def.id) \
			else CommandResult.refused(Lang.t("Only the Herald can use it, once he has thrown back his hood."))
	if def.slot == ItemDef.SCROLL:
		return CommandResult.refused(Lang.t("Spells are learned from scrolls in a library, and there is none yet."))
	return CommandResult.refused(Lang.t("That cannot be used."))


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var item: ItemState = army.get_item(item_id)
	var def: ItemDef = content.get_item(item.def_id)
	var told: Dictionary = {"player": player, "army": army_id, "def": def.id}
	if def.digs:
		army.spend_all()
		var found: Array[GameEvent] = Treasures.dig(content, state, army)
		told["found"] = not found.is_empty()
		found.push_front(GameEvent.make(GameEvent.ITEM_USED, told))
		return found
	army.items.erase(item)
	if def.makes_hero:
		return Cult.awaken(content, state, army, Items.unit_in(army, unit_id))
	if def.raises_hero:
		var herald: UnitState = Items.unit_in(army, unit_id)
		return [Cult.raise_to(content, state, army, herald, Cult.of_army(content, state, army).after(herald.def_id))]
	if not def.shows.is_empty():
		told["pos"] = Treasures.show_one(state, player, def.shows).to_dict()
	elif def.makes_commander:
		var unit: UnitState = Items.unit_in(army, unit_id)
		told["unit"] = unit_id
		told["unit_def"] = unit.def_id
		Training.become(content, unit, content.commander_of(unit.def_id))
		# Among troops that stood without one, it leads them now.
		Leadership.take_lead(content, army)
	return [GameEvent.make(GameEvent.ITEM_USED, told)]


func _fields() -> Dictionary:
	return {"army": army_id, "item": item_id, "unit": unit_id}


static func from_fields(data: Dictionary) -> UseItemCommand:
	return UseItemCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_int(data, "item"),
		DictRead.get_int(data, "unit"))

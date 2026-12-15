class_name Items
extends RefCounted
## Items: who wears what, what it does, where new ones come from and where they go.
##
## - An army carries its items. Commanders wear them, one per slot ([constant ItemDef.SLOTS]); the rest ride
##   in the baggage. A new item is worn by the army's leader when its slot is free.
## - Worn items add their bonus to the wearer's battle stats ([method fighting_def]), their army_move to the
##   army's monthly action points ([method ArmyState.max_ap]) and their income to the owner's.
## - When a wearer dies its items fall into the baggage. When an army is destroyed, the army that beat it
##   takes everything it carried ([method loot]).
## - Unique items appear at most once a game.


## Whether [param unit_def] can wear items: only commanders can.
static func can_wear(unit_def: UnitDef) -> bool:
	return unit_def != null and unit_def.commander


## The item [param unit_id] wears in [param slot], or null.
static func worn_in(content: ContentDB, army: ArmyState, unit_id: int, slot: String) -> ItemState:
	for item: ItemState in army.items:
		var def: ItemDef = content.get_item(item.def_id)
		if item.bearer == unit_id and def != null and def.slot == slot:
			return item
	return null


## What [param unit] fights as: its def plus the bonuses of everything it wears.
static func fighting_def(content: ContentDB, army: ArmyState, unit: UnitState) -> UnitDef:
	var base: UnitDef = content.get_unit(unit.def_id)
	if army == null or army.items.is_empty() or base == null:
		return base
	var bonus: Dictionary[String, int] = {}
	for item: ItemState in army.items:
		if item.bearer != unit.id:
			continue
		var def: ItemDef = content.get_item(item.def_id)
		if def == null:
			continue
		for stat: String in def.bonus:
			bonus[stat] = (bonus[stat] if bonus.has(stat) else 0) + def.bonus[stat]
	return base.boosted(bonus)


## Monthly resources from worn items of [param player_id]'s armies.
static func income_of(content: ContentDB, state: GameState, player_id: int) -> Dictionary[String, int]:
	var total: Dictionary[String, int] = {}
	for army: ArmyState in state.armies_of(player_id):
		for item: ItemState in army.items:
			var def: ItemDef = content.get_item(item.def_id)
			if item.bearer == ItemState.BAGGAGE or def == null:
				continue
			for resource_id: String in def.income:
				total[resource_id] = (total[resource_id] if total.has(resource_id) else 0) + def.income[resource_id]
	return total


## Gives [param army] a new [param def_id] item, worn by its leader if that slot is free. Marks uniques found.
static func give(content: ContentDB, state: GameState, army: ArmyState, def_id: String) -> ItemState:
	var def: ItemDef = content.get_item(def_id)
	if def == null:
		return null
	var item: ItemState = ItemState.create(state.new_id(), def_id)
	army.items.append(item)
	if def.unique and not state.uniques_found.has(def_id):
		state.uniques_found.append(def_id)
	_wear_if_free(content, army, item)
	return item


## A random item from [param table_id], skipping uniques already found; "" when nothing can be had.
static func roll(content: ContentDB, state: GameState, table_id: String) -> String:
	var table: LootTableDef = content.get_loot_table(table_id)
	if table == null:
		return ""
	var choices: PackedStringArray = PackedStringArray()
	var weights: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	for index: int in table.items.size():
		var def: ItemDef = content.get_item(table.items[index])
		if def == null or table.weights[index] <= 0 or (def.unique and state.uniques_found.has(def.id)):
			continue
		choices.append(def.id)
		weights.append(table.weights[index])
		total += table.weights[index]
	if total <= 0:
		return ""
	var pick: int = state.rng.range_int(1, total)
	for index: int in choices.size():
		pick -= weights[index]
		if pick <= 0:
			return choices[index]
	return choices[choices.size() - 1]


## Rolls [param table_id] and gives the result to [param army]. Returns the ITEM_FOUND event, or null.
static func find(content: ContentDB, state: GameState, army: ArmyState, table_id: String, source: String) -> GameEvent:
	var def_id: String = roll(content, state, table_id)
	if def_id.is_empty():
		return null
	var item: ItemState = give(content, state, army, def_id)
	return found_event(army, item, source)


static func found_event(army: ArmyState, item: ItemState, source: String) -> GameEvent:
	return GameEvent.make(GameEvent.ITEM_FOUND, {"player": army.owner, "army": army.id, "item": item.id, "def": item.def_id,
		"source": source})


## Items whose wearer is no longer in [param army] go to its baggage.
static func drop_from_dead(army: ArmyState) -> void:
	for item: ItemState in army.items:
		if item.bearer != ItemState.BAGGAGE and not army.has_unit(item.bearer):
			item.bearer = ItemState.BAGGAGE


## Moves everything [param from] carries to [param to] (worn by its leader where a slot is free). Returns the
## number of items moved.
static func loot(content: ContentDB, from: ArmyState, to: ArmyState) -> int:
	var moved: int = from.items.size()
	for item: ItemState in from.items:
		item.bearer = ItemState.BAGGAGE
		to.items.append(item)
		_wear_if_free(content, to, item)
	from.items.clear()
	return moved


## Puts [param item] on [param unit_id] (moving whatever it wore in that slot to the baggage), or into the
## baggage when [param unit_id] is [constant ItemState.BAGGAGE].
static func wear(content: ContentDB, army: ArmyState, item: ItemState, unit_id: int) -> void:
	if unit_id != ItemState.BAGGAGE:
		var def: ItemDef = content.get_item(item.def_id)
		var old: ItemState = worn_in(content, army, unit_id, def.slot) if def != null else null
		if old != null and old != item:
			old.bearer = ItemState.BAGGAGE
	item.bearer = unit_id


static func _wear_if_free(content: ContentDB, army: ArmyState, item: ItemState) -> void:
	var leader: UnitState = army.commander()
	var def: ItemDef = content.get_item(item.def_id)
	if leader == null or def == null or army.owner < 0 or not can_wear(content.get_unit(leader.def_id)):
		return
	if worn_in(content, army, leader.id, def.slot) == null:
		item.bearer = leader.id

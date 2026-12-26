class_name Items
extends RefCounted
## Items: who wears what, what it does, where new ones come from and where they go.
##
## - An army carries its items. Any unit can wear some: how many of each kind its race says ([method ContentDB.slots_of]); a two-handed
##   weapon also takes the place of a shield. What nobody wears rides in the baggage. A new item is worn by the army's leader when there
##   is a place for it.
## - Worn items add their bonus to the wearer's battle stats ([method fighting_def]), their income to the owner's, and the best of
##   their army_move to the army's monthly action points ([method ArmyState.max_ap]).
## - The baggage holds [method room_of] items. During a turn it may be fuller; when the month ends what is too much is left on the ground
##   ([method month_passed]).
## - When a wearer dies its items fall into the baggage, but bound ones ([member ItemDef.bound]) are gone. When an army is destroyed, the
##   army that beat it takes everything it carried ([method loot]); when nobody did, it stays on the ground.
## - What lies on the ground ([member GameState.ground]) stays there until somebody takes it: players as they like
##   ([TakeItemsCommand]), everyone else but animals when the month ends there. Bandits go and get what they see ([Bands]).
## - What fuses with a body ([member ItemDef.fuses]) is gone when it is put on, and a trait of its wearer for good. What nobody can wear
##   ([constant ItemDef.LOOSE]) is used from the baggage ([UseItemCommand]).
## - Unique items appear at most once a game.


## Whether [param unit_def] can wear anything at all.
static func can_wear(content: ContentDB, unit_def: UnitDef) -> bool:
	if unit_def != null:
		for slot: String in content.slots_of(unit_def):
			if places(content, unit_def, slot) > 0:
				return true
	return false


## How many items of kind [param slot] [param unit_def] can wear.
static func places(content: ContentDB, unit_def: UnitDef, slot: String) -> int:
	var body: Dictionary[String, int] = content.slots_of(unit_def)
	return body[slot] if body.has(slot) else 0


## The items [param unit_id] wears in its places for [param slot], the first place first.
static func worn(content: ContentDB, army: ArmyState, unit_id: int, slot: String) -> Array[ItemState]:
	var found: Array[ItemState] = []
	for item: ItemState in army.items:
		if item.bearer == unit_id:
			var def: ItemDef = content.get_item(item.def_id)
			if def != null and def.slot == slot:
				found.append(item)
	found.sort_custom(func(a: ItemState, b: ItemState) -> bool: return a.place < b.place)
	return found


## The item [param unit_id] wears in place [param place] for [param slot], or null.
static func worn_in(content: ContentDB, army: ArmyState, unit_id: int, slot: String, place: int = 0) -> ItemState:
	for item: ItemState in worn(content, army, unit_id, slot):
		if item.place == place:
			return item
	return null


## Everything [param unit_id] wears.
static func all_worn(army: ArmyState, unit_id: int) -> Array[ItemState]:
	return army.items.filter(func(item: ItemState) -> bool: return item.bearer == unit_id)


static func unit_in(army: ArmyState, unit_id: int) -> UnitState:
	for unit: UnitState in army.units:
		if unit.id == unit_id:
			return unit
	return null


## The first free place of [param unit] for an item of kind [param def], or -1 when all are taken (or it has none). A shield has none
## beside a two-handed weapon, and such a weapon none beside a shield.
static func free_place(content: ContentDB, army: ArmyState, unit: UnitState, def: ItemDef) -> int:
	if in_the_way(content, army, unit.id, def) != null:
		return -1
	var taken: Array[ItemState] = worn(content, army, unit.id, def.slot)
	for place: int in places(content, content.get_unit(unit.def_id), def.slot):
		if not taken.any(func(item: ItemState) -> bool: return item.place == place):
			return place
	return -1


## The shield or two-handed weapon [param unit_id] wears that keeps it from wearing [param def] as well; null for none.
static func in_the_way(content: ContentDB, army: ArmyState, unit_id: int, def: ItemDef) -> ItemState:
	var other: String = ItemDef.SHIELD if def.slot == ItemDef.WEAPON and def.two_handed else ItemDef.WEAPON if def.slot == ItemDef.SHIELD else ""
	if other.is_empty():
		return null
	for item: ItemState in worn(content, army, unit_id, other):
		if other == ItemDef.SHIELD or content.get_item(item.def_id).two_handed:
			return item
	return null


## What [param unit] fights as: its def plus the bonuses and traits of everything it wears, and its traits
## ([method Traits.fighting_def]).
static func fighting_def(content: ContentDB, army: ArmyState, unit: UnitState) -> UnitDef:
	return Traits.fighting_def(content, army, unit)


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


## The action points worn items add to what [param army] gets each month: the best counts, not all of them together.
static func army_move(content: ContentDB, army: ArmyState) -> int:
	var best: int = 0
	for item: ItemState in army.items:
		var def: ItemDef = content.get_item(item.def_id)
		if item.bearer != ItemState.BAGGAGE and def != null:
			best = maxi(best, def.army_move)
	return best


# --- The baggage and the ground ---

## The items in [param army]'s baggage.
static func baggage(army: ArmyState) -> Array[ItemState]:
	return army.items.filter(func(item: ItemState) -> bool: return item.bearer == ItemState.BAGGAGE)


## How many items [param army]'s baggage holds: as many as any, and what bags and the like add.
static func room_of(content: ContentDB, army: ArmyState) -> int:
	var room: int = content.baggage
	for item: ItemState in army.items:
		var def: ItemDef = content.get_item(item.def_id)
		if def != null:
			room += def.room
	return room


## What lies on the ground at [param pos].
static func on_ground(state: GameState, pos: WorldPos) -> Array[ItemState]:
	var node: Vector3i = Pathfinder.node(pos)
	var found: Array[ItemState] = []
	if state.ground.has(node):
		found.assign(state.ground[node])
	return found


## Puts [param item] from the ground at [param pos] into [param army]'s baggage.
static func pick_up(state: GameState, pos: WorldPos, army: ArmyState, item: ItemState) -> void:
	var node: Vector3i = Pathfinder.node(pos)
	state.ground[node].erase(item)
	if state.ground[node].is_empty():
		state.ground.erase(node)
	item.bearer = ItemState.BAGGAGE
	item.place = 0
	army.items.append(item)


## The month ends: each army leaves behind what its baggage does not hold (the least worth first), then whoever stands where something
## lies takes what fits, but players at the screen (they choose) and animals. Returns the events.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		if army.items.size() > content.baggage:
			var left: int = _leave_too_much(content, state, army)
			if left > 0 and army.owner >= 0:
				events.append(GameEvent.make(GameEvent.ITEMS_LEFT, {"player": army.owner, "army": army.id, "count": left, "pos": army.pos.to_dict()}))
	for node: Vector3i in state.ground.keys():
		for army: ArmyState in state.armies_at(WorldPos.at(node.z, Vector2i(node.x, node.y))):
			if state.ground.has(node) and scavenges(content, state, army):
				take_all(content, state, army)
	return events


static func _leave_too_much(content: ContentDB, state: GameState, army: ArmyState) -> int:
	var carried: Array[ItemState] = baggage(army)
	carried.sort_custom(func(a: ItemState, b: ItemState) -> bool:
		var a_worth: float = _worth(content, a)
		var b_worth: float = _worth(content, b)
		return a_worth < b_worth or (a_worth == b_worth and a.id > b.id))
	var left: Array[ItemState] = []
	while not carried.is_empty() and carried.size() > room_of(content, army):
		var item: ItemState = carried.pop_front()
		army.items.erase(item)
		left.append(item)
	state.drop(army.pos, left)
	return left.size()


## What an item is worth to somebody who cannot take them all: bags are kept longest, or more would be lost.
static func _worth(content: ContentDB, item: ItemState) -> float:
	var def: ItemDef = content.get_item(item.def_id)
	return (def.value() + (1000.0 if def.room > 0 else 0.0) + ItemDef.TIERS.find(def.tier) * 10.0) if def != null else -1.0


## Whether [param army] takes what lies where it ends a month by itself.
static func scavenges(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	if army.is_empty() or Bands.is_animals(content, army):
		return false
	return army.owner < 0 or state.players[army.owner].is_ai or state.players[army.owner].npc


## [param army] takes what lies on its tile, the most worth first, as much as its baggage holds. Returns how many items.
static func take_all(content: ContentDB, state: GameState, army: ArmyState) -> int:
	var lying: Array[ItemState] = on_ground(state, army.pos)
	lying.sort_custom(func(a: ItemState, b: ItemState) -> bool:
		var a_worth: float = _worth(content, a)
		var b_worth: float = _worth(content, b)
		return a_worth > b_worth or (a_worth == b_worth and a.id < b.id))
	var taken: int = 0
	for item: ItemState in lying:
		if baggage(army).size() >= room_of(content, army):
			break
		pick_up(state, army.pos, army, item)
		taken += 1
	return taken


# --- Getting and losing them ---

## Gives [param army] a new [param def_id] item, worn by its leader if there is a place for it. Marks uniques found.
static func give(content: ContentDB, state: GameState, army: ArmyState, def_id: String) -> ItemState:
	var def: ItemDef = content.get_item(def_id)
	if def == null:
		return null
	var item: ItemState = ItemState.create(state.new_id(), def_id)
	item.bound = def.bound
	army.items.append(item)
	if def.unique and not state.uniques_found.has(def_id):
		state.uniques_found.append(def_id)
	_wear_if_free(content, army, item)
	return item


## A random item from [param table_id], skipping uniques already found and maps that would show nothing; "" when nothing can be had.
static func roll(content: ContentDB, state: GameState, table_id: String) -> String:
	var table: LootTableDef = content.get_loot_table(table_id)
	if table == null:
		return ""
	var choices: PackedStringArray = PackedStringArray()
	var weights: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	for index: int in table.items.size():
		var def: ItemDef = content.get_item(table.items[index])
		if def == null or table.weights[index] <= 0 or (def.unique and state.uniques_found.has(def.id)) \
				or (not def.shows.is_empty() and Treasures.places_of(state, def.shows).is_empty()):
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


## Items whose wearer is no longer in [param army] go to its baggage; bound ones are gone with it.
static func drop_from_dead(army: ArmyState) -> void:
	if army.items.is_empty():
		return
	var here: Dictionary[int, bool] = {}
	for unit: UnitState in army.units:
		here[unit.id] = true
	var kept: Array[ItemState] = []
	for item: ItemState in army.items:
		if item.bearer != ItemState.BAGGAGE and not here.has(item.bearer):
			if item.bound:
				continue
			item.bearer = ItemState.BAGGAGE
			item.place = 0
		kept.append(item)
	army.items = kept


## What units that went from [param from] to [param to] wear goes with them.
static func follow(from: ArmyState, to: ArmyState) -> void:
	for item: ItemState in from.items.duplicate():
		if item.bearer != ItemState.BAGGAGE and to.has_unit(item.bearer):
			from.items.erase(item)
			to.items.append(item)


## Moves everything [param from] carries to [param to] (worn by its leader where there is a place), but for bound items, which are gone.
## Returns the number of items moved.
static func loot(content: ContentDB, from: ArmyState, to: ArmyState) -> int:
	var moved: int = 0
	for item: ItemState in from.items:
		if item.bound:
			continue
		item.bearer = ItemState.BAGGAGE
		item.place = 0
		to.items.append(item)
		_wear_if_free(content, to, item)
		moved += 1
	from.items.clear()
	return moved


## Puts [param item] on [param unit_id], in place [param place] (-1: the first free one, else the first), or into the baggage when [param
## unit_id] is [constant ItemState.BAGGAGE]. What fuses with a body does. What it wore there, and a shield or two-handed weapon in the way, goes to the baggage.
static func wear(content: ContentDB, army: ArmyState, item: ItemState, unit_id: int, place: int = -1) -> void:
	if unit_id == ItemState.BAGGAGE:
		item.bearer = ItemState.BAGGAGE
		item.place = 0
		return
	var def: ItemDef = content.get_item(item.def_id)
	if not def.fuses.is_empty():
		army.items.erase(item)
		Traits.grant_unit(content, army, unit_in(army, unit_id), def.fuses, Traits.FOREVER)
		return
	var blocking: ItemState = in_the_way(content, army, unit_id, def)
	if blocking != null and blocking != item:
		wear(content, army, blocking, ItemState.BAGGAGE)
	if place < 0:
		place = maxi(free_place(content, army, unit_in(army, unit_id), def), 0)
	var old: ItemState = worn_in(content, army, unit_id, def.slot, place)
	if old != null and old != item:
		if item.bearer == unit_id:
			# Both on the same unit: they change places.
			old.place = item.place
		else:
			old.bearer = ItemState.BAGGAGE
			old.place = 0
	item.bearer = unit_id
	item.place = place


static func _wear_if_free(content: ContentDB, army: ArmyState, item: ItemState) -> void:
	var leader: UnitState = army.commander()
	var def: ItemDef = content.get_item(item.def_id)
	# What fuses with its wearer for good nobody puts on unasked.
	if leader == null or def == null or army.owner < 0 or not def.fuses.is_empty():
		return
	var place: int = free_place(content, army, leader, def)
	if place >= 0:
		item.bearer = leader.id
		item.place = place

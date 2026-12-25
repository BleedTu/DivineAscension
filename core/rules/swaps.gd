class_name Swaps
extends RefCounted
## Remembers how a player's armies on a tile were made up before units changed between them ([TransferUnitsCommand]), so it can be
## taken back ([UndoTransferCommand]): who was in which army, who led it, its movement and who wore what. Only while the armies are
## still as the change left them: once one of them moved, cast, fought or took in recruits, it is too late. Places, formations and
## orders do not matter for that, and stay as they are. Kept while the game runs ([member GameState.swaps]), not saved.

## So many changes are remembered at most.
const MOST: int = 60


## How [param giver]'s owner's armies on its tile are made up now; [param whole]: the giver will be gone afterwards. Nothing for
## the AI, which never takes anything back.
static func before(state: GameState, giver: ArmyState, whole: bool) -> Dictionary:
	if giver.owner < 0 or giver.owner >= state.players.size() or state.players[giver.owner].is_ai:
		return {}
	return {"player": giver.owner, "pos": giver.pos.duplicate_pos(), "armies": _made_up(state, giver.pos, giver.owner),
		"gone": giver.to_dict() if whole else {}}


## Remembers [param step] ([method before]) now that the change is done.
static func remember(state: GameState, step: Dictionary) -> void:
	if step.is_empty():
		return
	step["after"] = _mark(state, step)
	state.swaps.append(step)
	if state.swaps.size() > MOST:
		state.swaps.pop_front()


## Whether [param player]'s last change can still be taken back.
static func can_undo(state: GameState, player: int) -> bool:
	if state.swaps.is_empty():
		return false
	var step: Dictionary = state.swaps.back()
	return step["player"] == player and step["after"] == _mark(state, step)


## Puts everybody back where they were before the last change.
static func undo(state: GameState) -> void:
	var step: Dictionary = state.swaps.pop_back()
	var pos: WorldPos = step["pos"]
	var player: int = step["player"]
	var units: Dictionary[int, UnitState] = {}
	var items: Dictionary[int, ItemState] = {}
	var here: Dictionary[int, ArmyState] = {}
	for army: ArmyState in state.armies_at(pos):
		if army.owner != player:
			continue
		here[army.id] = army
		for unit: UnitState in army.units:
			units[unit.id] = unit
		for item: ItemState in army.items:
			items[item.id] = item
	var entries: Array = step["armies"]
	for entry: Dictionary in entries:
		var id: int = entry["id"]
		var army: ArmyState = here[id] if here.has(id) else ArmyState.from_dict(DictRead.get_dict(step, "gone"))
		here.erase(id)
		state.armies[id] = army
		army.leader_id = entry["leader"]
		army.ap = entry["ap"]
		army.acts = entry["acts"]
		army.units.clear()
		var spots: Array = entry["spots"]
		var ids: Array = entry["units"]
		for index: int in ids.size():
			var unit: UnitState = units[ids[index]]
			unit.spot = spots[index]
			army.units.append(unit)
		army.items.clear()
		var worn: Array = entry["items"]
		for pair: Array in worn:
			var item: ItemState = items[pair[0]]
			item.bearer = pair[1]
			item.place = pair[2]
			army.items.append(item)
	for id: int in here:
		# What it carried is back with the others.
		here[id].items = []
		state.remove_army(id)
	ArmyState.moves += 1


static func _made_up(state: GameState, pos: WorldPos, player: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for army: ArmyState in state.armies_at(pos):
		if army.owner != player:
			continue
		var ids: Array[int] = []
		var spots: Array[Vector2i] = []
		for unit: UnitState in army.units:
			ids.append(unit.id)
			spots.append(unit.spot)
		var worn: Array[Array] = []
		for item: ItemState in army.items:
			worn.append([item.id, item.bearer, item.place])
		found.append({"id": army.id, "leader": army.leader_id, "ap": army.ap, "acts": army.acts, "units": ids, "spots": spots, "items": worn,
			"waits": army.attack_target != null})
	return found


## What must not have changed since [param step].
static func _mark(state: GameState, step: Dictionary) -> int:
	var pos: WorldPos = step["pos"]
	var player: int = step["player"]
	var parts: Array[Dictionary] = _made_up(state, pos, player)
	for part: Dictionary in parts:
		part.erase("spots")
	return hash(parts)

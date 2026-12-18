class_name ArmyState
extends RefCounted
## A commander and the troops travelling with it. Armies are the only things that move on the map.
## Neutral armies (owner [constant GameState.NEUTRAL]) have no commander and stay where they are. A player's
## army whose commander fell in battle stays on its tile as leaderless troops ([method leaderless]): they cannot
## move, but defend themselves, and another commander on the tile can take them in.

var id: int = 0
## Player id of the owner.
var owner: int = 0
var pos: WorldPos = WorldPos.new()
## The leading commander first, then the troops.
var units: Array[UnitState] = []
## Unit id of the commander leading the army; 0 for neutral armies and leaderless troops.
var leader_id: int = 0
## Action points left this month.
var ap: int = 0
## Items it carries, worn or in its baggage (see [Items]).
var items: Array[ItemState] = []
## The tile it will attack at the end of this month, or null. An army with an attack order waits where it is.
var attack_target: WorldPos = null
## When the attack was ordered (a [method GameState.new_id] value): earlier orders are fought first.
var attack_order: int = 0
## Where it stands in battle, set before the battle (by its player, see [SetFormationCommand]): its place
## among its side's bands from the top (-1: the battle picks, the highest-ranked commander in the middle), the
## line it stands in (0 the front line, 1 behind it), and whether it stands merged with its side's other
## merged armies in one band instead of its own.
var band_order: int = -1
var band_line: int = 0
var merged: bool = false
## What it does in battle ([SetBattleOrderCommand]): [constant ORDER_ADVANCE] goes for the enemy at once,
## [constant ORDER_HOLD] keeps its place until an enemy comes near any of its units or one of them is hurt
## ([member ContentDB.hold_range]), then advances.
var battle_order: int = ORDER_ADVANCE
## The enemy army it goes for in battle (-1: the nearest enemy, as when that army is not in the battle or has
## nobody left fighting). Units still fight any enemy that stands next to them.
var battle_target: int = -1

const ORDER_ADVANCE: int = 0
const ORDER_HOLD: int = 1


## The leading commander, or (for neutral armies) the first unit; null when empty.
func commander() -> UnitState:
	for unit: UnitState in units:
		if unit.id == leader_id:
			return unit
	return null if units.is_empty() else units[0]


## A player's troops without a commander: they cannot move or cast rituals until a commander takes them in.
func leaderless() -> bool:
	if owner < 0:
		return false
	for unit: UnitState in units:
		if unit.id == leader_id:
			return false
	return true


## Action points the army gets each month: the slowest unit sets the pace, and worn items can add to it.
## (Leaderless troops keep theirs too, though they cannot move: a commander who takes them in is held to it.)
func max_ap(content: ContentDB) -> int:
	var slowest: int = 0
	for unit: UnitState in units:
		var def: UnitDef = content.get_unit(unit.def_id)
		var move: int = def.move if def != null else 1
		slowest = move if slowest == 0 else mini(slowest, move)
	for item: ItemState in items:
		var item_def: ItemDef = content.get_item(item.def_id)
		if item.bearer != ItemState.BAGGAGE and item_def != null:
			slowest += item_def.army_move
	return maxi(slowest, 1) if not units.is_empty() else 0


func get_item(item_id: int) -> ItemState:
	for item: ItemState in items:
		if item.id == item_id:
			return item
	return null


func has_unit(unit_id: int) -> bool:
	for unit: UnitState in units:
		if unit.id == unit_id:
			return true
	return false


func to_dict() -> Dictionary:
	var unit_list: Array[Dictionary] = []
	for unit: UnitState in units:
		unit_list.append(unit.to_dict())
	var item_list: Array[Dictionary] = []
	for item: ItemState in items:
		item_list.append(item.to_dict())
	var data: Dictionary = {"id": id, "owner": owner, "pos": pos.to_dict(), "ap": ap, "leader": leader_id, "units": unit_list,
		"items": item_list}
	if attack_target != null:
		data["attack"] = attack_target.to_dict()
		data["attack_order"] = attack_order
	if band_order >= 0:
		data["band_order"] = band_order
	if band_line != 0:
		data["band_line"] = band_line
	if merged:
		data["merged"] = true
	if battle_order != ORDER_ADVANCE:
		data["battle_order"] = battle_order
	if battle_target >= 0:
		data["battle_target"] = battle_target
	return data


static func from_dict(data: Dictionary) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = DictRead.get_int(data, "id")
	army.owner = DictRead.get_int(data, "owner")
	army.pos = WorldPos.from_dict(DictRead.get_dict(data, "pos"))
	army.ap = DictRead.get_int(data, "ap")
	army.leader_id = DictRead.get_int(data, "leader")
	for entry: Dictionary in DictRead.get_dict_array(data, "units"):
		army.units.append(UnitState.from_dict(entry))
	for entry: Dictionary in DictRead.get_dict_array(data, "items"):
		army.items.append(ItemState.from_dict(entry))
	if data.has("attack"):
		army.attack_target = WorldPos.from_dict(DictRead.get_dict(data, "attack"))
		army.attack_order = DictRead.get_int(data, "attack_order")
	army.band_order = DictRead.get_int(data, "band_order", -1)
	army.band_line = clampi(DictRead.get_int(data, "band_line", 0), 0, 1)
	army.merged = DictRead.get_bool(data, "merged", false)
	army.battle_order = clampi(DictRead.get_int(data, "battle_order", ORDER_ADVANCE), ORDER_ADVANCE, ORDER_HOLD)
	army.battle_target = DictRead.get_int(data, "battle_target", -1)
	return army

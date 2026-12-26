class_name ArmyState
extends RefCounted
## A commander and the troops travelling with it. Armies are the only things that move on the map.
## Neutral armies (owner [constant GameState.NEUTRAL]) have no commander and stay where they are, unless they have a [member band]. A player's
## army whose commander fell in battle stays on its tile as leaderless troops ([method leaderless]): they cannot
## move, but defend themselves, and another commander on the tile can take them in.

## The formations ([member shape]): the first five for any battle, the last three made for defending.
const SHAPE_LINE: String = "line"
const SHAPE_LOOSE: String = "loose"
const SHAPE_WEDGE: String = "wedge"
const SHAPE_COLUMN: String = "column"
const SHAPE_PINCER: String = "pincer"
const SHAPE_TURTLE: String = "turtle"
const SHAPE_MOON: String = "moon"
const SHAPE_TWO_LINES: String = "two_lines"
const SHAPES: PackedStringArray = [SHAPE_LINE, SHAPE_LOOSE, SHAPE_WEDGE, SHAPE_COLUMN, SHAPE_PINCER, SHAPE_TURTLE, SHAPE_MOON, SHAPE_TWO_LINES]

## Counts every change of any army's tile, so [GameState]'s tile index knows to rebuild.
static var moves: int = 0
## The armies of the last changes, one entry a change, so that index can file those anew instead of all. The first entry is change number
## [member _logged_from] + 1. Whoever raises [member moves] by hand is not in it: then the index is made whole.
static var _log: Array[ArmyState] = []
static var _logged_from: int = 0
## So many changes are remembered at most.
const LOG_MOST: int = 1024

var id: int = 0
## Player id of the owner. Setting it keeps [GameState]'s index of armies by owner right.
var owner: int = 0:
	set(value):
		owner = value
		_changed()
## Set it whole (never change its parts): setting it keeps [GameState]'s tile index right.
var pos: WorldPos = WorldPos.new():
	set(value):
		pos = value
		_changed()
## The leading commander first, then the troops.
var units: Array[UnitState] = []
## Unit id of the commander leading the army; 0 for neutral armies and leaderless troops.
var leader_id: int = 0
## Action points left this month to walk with, at the pace of the whole army ([method max_ap]).
var ap: int = 0
## Points its commander has left this month, walked or not ([method own_ap]): what is more than [member ap] is
## restricted movement ([method restricted]), good for rituals and building only. Changed by [method rest], [method walk],
## [method act] and [method spend_all].
var acts: int = 0
## Items it carries, worn or in its baggage (see [Items]).
var items: Array[ItemState] = []
## The tile it will attack at the end of this month, or null. An army with an attack order waits where it is.
## Set it whole: setting it keeps [GameState]'s index of attacking armies right.
var attack_target: WorldPos = null:
	set(value):
		attack_target = value
		_changed()
## When the attack was ordered (a [method GameState.new_id] value): earlier orders are fought first.
var attack_order: int = 0
## Where it stands in battle, set before the battle (by its player, see [SetFormationCommand]): its place
## among its side's bands from the top (-1: the battle picks, the highest-ranked commander in the middle), the
## line it stands in (0 the front line, 1 behind it), and whether it stands merged with its side's other
## merged armies in one band instead of its own.
var band_order: int = -1
var band_line: int = 0
var merged: bool = false
## The formation its units stand in ([ArrangeArmyCommand], [Formations]); merged armies stand in that of the first of them.
var shape: String = SHAPE_LINE
## What it does in battle ([SetBattleOrderCommand], see [Battle]): [constant ORDER_AUTO] advances, but holds
## when defending a wall; [constant ORDER_ADVANCE] always advances; [constant ORDER_HIT_AND_RUN] falls back
## after a charge and charges again, and its archers keep their distance; [constant ORDER_HOLD] holds when
## defending, until the attackers are weak enough or time runs short (behind a wall its melee units still meet
## the enemy at a breach).
var battle_order: String = ORDER_AUTO
## The kind of enemy its units prefer when they have a choice: [constant UnitDef.FRONT], [constant UnitDef.MID],
## [constant UnitDef.BACK] (by the enemy unit's rank), or "" for none.
var battle_focus: String = ""
## The number key the player gave its commander (1 to 9; 0: none, they get the next free one), and the group that shares it (0:
## none). See [Hotkeys].
var hotkey: int = 0
var group: int = 0
## Where it goes by itself when its player ends the turn ([Orders]); null for nowhere. The enemies (army ids) its player was told of
## meanwhile, who do not stop it.
var goal: WorldPos = null
var told: Array[int] = []
## A builder's plans, the next first, and whether they wait with them because they were sent away by hand.
var works: Array[BuildPlan] = []
var waits: bool = false
## Traits every unit of the army has while in it (data/traits.json id -> months left, 0: for good; [Traits]).
var traits: Dictionary[String, int] = {}
## For independents that move over the map: what they are up to ([Bands]). Null for everyone else.
var band: BandState = null

const ORDER_AUTO: String = "auto"
const ORDER_ADVANCE: String = "advance"
const ORDER_HIT_AND_RUN: String = "hit_and_run"
const ORDER_HOLD: String = "hold"
## Holds behind a wall, but the melee units charge out of the gate when enemies come near ([Sortie]). Without a wall as
## [constant ORDER_AUTO].
const ORDER_SORTIE: String = "sortie"
const ORDERS: PackedStringArray = [ORDER_AUTO, ORDER_ADVANCE, ORDER_HIT_AND_RUN, ORDER_HOLD, ORDER_SORTIE]
const FOCUSES: PackedStringArray = ["", UnitDef.FRONT, UnitDef.MID, UnitDef.BACK]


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


## It left the game ([method GameState.remove_army]).
func gone() -> void:
	_changed()


func _changed() -> void:
	if _logged_from + _log.size() != moves or _log.size() >= LOG_MOST:
		_log.clear()
		_logged_from = moves
	moves += 1
	_log.append(self)


## The armies changed since change number [param since], some maybe more than once; null when that is not known any more.
static func changed_since(since: int) -> Variant:
	if since < _logged_from or _logged_from + _log.size() != moves:
		return null
	return _log.slice(since - _logged_from)


## Action points the army gets each month: the slowest unit sets the pace, and worn items can add to it.
## (Leaderless troops keep theirs too, though they cannot move: a commander who takes them in is held to it.)
func max_ap(content: ContentDB) -> int:
	var slowest: int = 0
	# Ordinary units of the kind just looked at are as fast as it.
	var plain: bool = traits.is_empty()
	var bearers: Dictionary[int, bool] = {}
	for item: ItemState in items:
		bearers[item.bearer] = true
	var unladen: bool = plain and bearers.is_empty()
	var seen: String = ""
	for unit: UnitState in units:
		if unladen and unit.def_id == seen and unit.xp <= 0 and unit.traits.is_empty():
			continue
		if plain and unit.xp <= 0 and unit.traits.is_empty() and not bearers.has(unit.id):
			if unit.def_id == seen:
				continue
			seen = unit.def_id
			var as_it_is: UnitDef = content.get_unit(unit.def_id)
			var its_move: int = as_it_is.move if as_it_is != null else 1
			slowest = its_move if slowest == 0 else mini(slowest, its_move)
			continue
		var def: UnitDef = Traits.fighting_def(content, self, unit)
		var move: int = def.move if def != null else 1
		slowest = move if slowest == 0 else mini(slowest, move)
	slowest += Items.army_move(content, self)
	return maxi(slowest, 1) if not units.is_empty() else 0


## Points the army's commander would have each month alone and in good health: its kind's movement (more with what
## speeds it up), and items that add to the army's. More than [method max_ap] when slower units, wounds or traits hold it
## back.
func own_ap(content: ContentDB) -> int:
	return _own_ap(content, max_ap(content))


func _own_ap(content: ContentDB, pace: int) -> int:
	if owner < 0 or leaderless():
		return pace
	var leader: UnitState = commander()
	var base: UnitDef = content.get_unit(leader.def_id)
	var now: UnitDef = Traits.fighting_def(content, self, leader)
	var own: int = maxi(base.move if base != null else 1, now.move if now != null else 1)
	return maxi(own + Items.army_move(content, self), pace)


## Points left this month for rituals and building: those to walk with and the restricted ones.
func points_left() -> int:
	return maxi(acts, ap)


## Points left that the army cannot walk with.
func restricted() -> int:
	return points_left() - ap


## A new month (or a new army): all its points are there.
func rest(content: ContentDB) -> void:
	ap = max_ap(content)
	acts = _own_ap(content, ap)


## [method rest] for all of [param armies] that belong to independents and are made of ordinary soldiers, without looking up more than their kinds. The
## others, which have not rested yet, go to [param left].
static func rest_ordinary(armies: Array[ArmyState], left: Array[ArmyState], content: ContentDB) -> void:
	for army: ArmyState in armies:
		if army.owner >= 0 or not army.items.is_empty() or not army.traits.is_empty():
			left.append(army)
			continue
		var slowest: int = 0
		var seen: String = ""
		var plain: bool = true
		for unit: UnitState in army.units:
			if unit.xp > 0 or not unit.traits.is_empty():
				plain = false
				break
			if unit.def_id == seen:
				continue
			seen = unit.def_id
			var def: UnitDef = content.get_unit(seen)
			var its_move: int = def.move if def != null else 1
			slowest = its_move if slowest == 0 else mini(slowest, its_move)
		if not plain:
			left.append(army)
			continue
		army.ap = maxi(slowest, 1) if not army.units.is_empty() else 0
		army.acts = army.ap


## Spends [param cost] points walking.
func walk(cost: int) -> void:
	acts = points_left() - cost
	ap -= cost


## Spends [param cost] points without walking (a ritual): the restricted ones first.
func act(cost: int) -> void:
	acts = points_left() - cost
	ap = mini(ap, acts)


## Spends the rest of the month (building, waiting to attack).
func spend_all() -> void:
	ap = 0
	acts = 0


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
	var data: Dictionary = {"id": id, "owner": owner, "pos": pos.to_dict(), "ap": ap, "acts": acts, "leader": leader_id, "units": unit_list,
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
	if shape != SHAPE_LINE:
		data["shape"] = shape
	if battle_order != ORDER_AUTO:
		data["battle_order"] = battle_order
	if not battle_focus.is_empty():
		data["battle_focus"] = battle_focus
	if hotkey != 0:
		data["hotkey"] = hotkey
	if group != 0:
		data["group"] = group
	if goal != null:
		data["goal"] = goal.to_dict()
	if not told.is_empty():
		data["told"] = told.duplicate()
	if not works.is_empty():
		data["works"] = works.map(func(plan: BuildPlan) -> Dictionary: return plan.to_dict())
	if waits:
		data["waits"] = true
	if not traits.is_empty():
		data["traits"] = traits.duplicate()
	if band != null:
		data["band"] = band.to_dict()
	return data


static func from_dict(data: Dictionary) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = DictRead.get_int(data, "id")
	army.owner = DictRead.get_int(data, "owner")
	army.pos = WorldPos.from_dict(DictRead.get_dict(data, "pos"))
	army.ap = DictRead.get_int(data, "ap")
	army.acts = DictRead.get_int(data, "acts", army.ap)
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
	var formation: String = DictRead.get_string(data, "shape", SHAPE_LINE)
	army.shape = formation if SHAPES.has(formation) else SHAPE_LINE
	var order: String = DictRead.get_string(data, "battle_order", ORDER_AUTO)
	army.battle_order = order if ORDERS.has(order) else ORDER_AUTO
	var focus: String = DictRead.get_string(data, "battle_focus")
	army.battle_focus = focus if FOCUSES.has(focus) else ""
	army.hotkey = clampi(DictRead.get_int(data, "hotkey"), 0, 9)
	army.group = maxi(DictRead.get_int(data, "group"), 0)
	if data.has("goal"):
		army.goal = WorldPos.from_dict(DictRead.get_dict(data, "goal"))
	for other: Variant in DictRead.get_array(data, "told"):
		army.told.append(roundi(DictRead.to_float(other)))
	for entry: Dictionary in DictRead.get_dict_array(data, "works"):
		army.works.append(BuildPlan.from_dict(entry))
	army.waits = DictRead.get_bool(data, "waits", false)
	army.traits = UnitState.traits_from(DictRead.get_dict(data, "traits"))
	if data.has("band"):
		army.band = BandState.from_dict(DictRead.get_dict(data, "band"))
	return army

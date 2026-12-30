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
## A damaged save cannot make more units of one entry than this.
const MOST_IN_ROW: int = 100000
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
## The leading commander first, then the troops. As long as nobody has met them, units who came fresh are only counted ([Squad]): asking for this makes
## people of them. Whoever wants to know less asks [method size], [method is_empty], [method has_kind], [method count_of] or [method squads] instead, which
## leave them [method asleep]: on a big map thousands of armies guard something and never see anybody.
var units: Array[UnitState] = []:
	get:
		if not _squads.is_empty():
			_wake()
		return units
	set(value):
		_squads = []
		units = value
## Its units while they are only counted; empty when [member units] holds them.
var _squads: Array[Squad] = []
## How far they walk in a month while they are only counted; 0 for not worked out yet.
var _pace: int = 0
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
## From which side of the enemy's ships its people come when they have no ship themselves ([Decks]): [constant FLANK_LEFT],
## [constant FLANK_RIGHT] or "" for both.
var flank: String = ""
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
## Whoever hunts a cultist: the month they go home ([Infiltration]); 0 for all others. And whether it attacks a town from within, this very moment.
var posse: int = 0
var within: bool = false
## People a cult's army drags along, by race ([Cult]); bands have theirs in [member BandState.captives].
var captives: Dictionary[String, int] = {}
## The long ritual its commander is in the middle of ([Rites]); null for none.
var rite: RiteState = null
## Whether its Deep Ones eat the people around it each month, and whether they drag them off ([Hunger]).
var eats: bool = false
var takes: bool = false
## The last month in which everybody sees it although it is veiled ([Veil]).
var bared: int = -1
## Action points more this month, by the favour of the tide ([method Offering.turn_tides]).
var tide: int = 0
## Traits every unit of the army has while in it (data/traits.json id -> months left, 0: for good; [Traits]).
var traits: Dictionary[String, int] = {}
## For independents that move over the map: what they are up to ([Bands]). Null for everyone else. Setting it keeps [GameState]'s list of them right.
var band: BandState = null:
	set(value):
		band = value
		_changed()


## So many units of a kind in a row, with nothing to tell of any of them: their numbers follow each other from [member first] on.
class Squad:
	var def_id: String = ""
	var first: int = 0
	var count: int = 0
	var hp: int = 1
	## They are known to be in full health.
	var whole: bool = false

	## Whether [param unit] would be the next one in it: if it is as they are.
	func goes_on_with(unit: UnitState) -> bool:
		return unit.id == first + count and unit.def_id == def_id and unit.hp == hp and unit.is_fresh()


	static func of(unit_kind: String, first_id: int, how_many: int, health: int) -> Squad:
		var squad: Squad = Squad.new()
		squad.def_id = unit_kind
		squad.first = first_id
		squad.count = how_many
		squad.hp = health
		return squad


const FLANK_LEFT: String = "left"
const FLANK_RIGHT: String = "right"
const FLANKS: PackedStringArray = ["", FLANK_LEFT, FLANK_RIGHT]
const ORDER_AUTO: String = "auto"
const ORDER_ADVANCE: String = "advance"
const ORDER_HIT_AND_RUN: String = "hit_and_run"
const ORDER_HOLD: String = "hold"
## Holds behind a wall, but the melee units charge out of the gate when enemies come near ([Sortie]). Without a wall as
## [constant ORDER_AUTO].
const ORDER_SORTIE: String = "sortie"
const ORDERS: PackedStringArray = [ORDER_AUTO, ORDER_ADVANCE, ORDER_HIT_AND_RUN, ORDER_HOLD, ORDER_SORTIE]
const FOCUSES: PackedStringArray = ["", UnitDef.FRONT, UnitDef.MID, UnitDef.BACK]


## Whether its units are only counted ([member units]).
func asleep() -> bool:
	return not _squads.is_empty()


## The units as groups of the same kind, health and following numbers, in their order; while it is [method asleep] these are all there is to tell of them.
## Do not change them.
func squads() -> Array[Squad]:
	if not _squads.is_empty():
		return _squads
	var found: Array[Squad] = []
	for unit: UnitState in units:
		if not found.is_empty() and found[-1].goes_on_with(unit):
			found[-1].count += 1
		else:
			found.append(Squad.of(unit.def_id, unit.id, 1, unit.hp))
	return found


func size() -> int:
	if _squads.is_empty():
		return units.size()
	var count: int = 0
	for squad: Squad in _squads:
		count += squad.count
	return count


func is_empty() -> bool:
	return _squads.is_empty() and units.is_empty()


## How many of its units are of the kind [param unit_id].
func count_of(unit_id: String) -> int:
	var count: int = 0
	if _squads.is_empty():
		for unit: UnitState in units:
			if unit.def_id == unit_id:
				count += 1
	for squad: Squad in _squads:
		if squad.def_id == unit_id:
			count += squad.count
	return count


func has_kind(unit_id: String) -> bool:
	if _squads.is_empty():
		for unit: UnitState in units:
			if unit.def_id == unit_id:
				return true
	for squad: Squad in _squads:
		if squad.def_id == unit_id:
			return true
	return false


## [param count] new units of the kind [param def] join it, numbered from [param first] on ([method GameState.new_ids]).
func join(def: UnitDef, first: int, count: int = 1) -> void:
	if count <= 0:
		return
	if not is_empty() and not asleep():
		for index: int in count:
			units.append(UnitState.create(first + index, def))
		return
	_count_in(def.id, first, count, def.hp)
	_squads[-1].whole = true


func _count_in(unit_id: String, first: int, count: int, hp: int) -> void:
	_pace = 0
	if not _squads.is_empty():
		var last: Squad = _squads[-1]
		if last.def_id == unit_id and last.hp == hp and last.first + last.count == first:
			last.count += count
			return
	_squads.append(Squad.of(unit_id, first, count, hp))


## Its units become people, each for itself.
func _wake() -> void:
	var counted: Array[Squad] = _squads
	_squads = []
	for squad: Squad in counted:
		for index: int in squad.count:
			var unit: UnitState = UnitState.new()
			unit.id = squad.first + index
			unit.def_id = squad.def_id
			unit.hp = squad.hp
			units.append(unit)


## The leading commander, or (for neutral armies) the first unit; null when empty.
func commander() -> UnitState:
	for unit: UnitState in units:
		if unit.id == leader_id:
			return unit
	return null if units.is_empty() else units[0]


## The kind of unit its card on the map shows: its [method commander]'s; "" when it is empty. Wakes nobody.
func face() -> String:
	for squad: Squad in _squads:
		if leader_id >= squad.first and leader_id < squad.first + squad.count:
			return squad.def_id
	if asleep():
		return _squads[0].def_id
	var leader: UnitState = commander()
	return leader.def_id if leader != null else ""


## A player's troops without a commander: they cannot move or cast rituals until a commander takes them in.
func leaderless() -> bool:
	return owner >= 0 and not has_unit(leader_id)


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


## Action points the army gets each month: the slowest unit sets the pace, and worn items can add to it. At sea the slowest ship does.
## (Leaderless troops keep theirs too, though they cannot move: a commander who takes them in is held to it.)
func max_ap(content: ContentDB) -> int:
	var slowest: int = 0
	var ship: int = 0
	# Ordinary units of the kind just looked at are as fast as it.
	var plain: bool = traits.is_empty()
	var bearers: Dictionary[int, bool] = {}
	for item: ItemState in items:
		bearers[item.bearer] = true
	var unladen: bool = plain and bearers.is_empty()
	var seen: String = ""
	if unladen and asleep():
		return pace_asleep(content) + tide
	for unit: UnitState in units:
		# Experience makes nobody faster ([method UnitDef.raised]).
		if unladen and unit.def_id == seen and unit.traits.is_empty():
			continue
		if plain and unit.traits.is_empty() and not bearers.has(unit.id):
			if unit.def_id == seen:
				continue
			seen = unit.def_id
			var as_it_is: UnitDef = content.get_unit(unit.def_id)
			var its_move: int = as_it_is.move if as_it_is != null else 1
			slowest = its_move if slowest == 0 else mini(slowest, its_move)
			if as_it_is != null and as_it_is.carries > 0:
				ship = its_move if ship == 0 else mini(ship, its_move)
			continue
		var def: UnitDef = Traits.fighting_def(content, self, unit)
		var move: int = def.move if def != null else 1
		slowest = move if slowest == 0 else mini(slowest, move)
		if def != null and def.carries > 0:
			ship = move if ship == 0 else mini(ship, move)
	if ship > 0:
		slowest = ship
	slowest += Items.army_move(content, self)
	return maxi(slowest, 1) + tide if not is_empty() else 0


## [method max_ap] while its units are only counted and nothing but their kinds decides it.
func pace_asleep(content: ContentDB) -> int:
	if _pace == 0:
		var ship: int = 0
		for squad: Squad in _squads:
			var kind: UnitDef = content.get_unit(squad.def_id)
			var its_pace: int = kind.move if kind != null else 1
			_pace = its_pace if _pace == 0 else mini(_pace, its_pace)
			if kind != null and kind.carries > 0:
				ship = its_pace if ship == 0 else mini(ship, its_pace)
		_pace = maxi(ship if ship > 0 else _pace, 1)
	return _pace


## Points the army's commander would have each month alone and in good health: its kind's movement (more with what
## speeds it up), and items that add to the army's. More than [method max_ap] when slower units, wounds or traits hold it
## back.
func own_ap(content: ContentDB) -> int:
	return _own_ap(content, max_ap(content))


func _own_ap(content: ContentDB, pace: int) -> int:
	if owner < 0 or leaderless():
		return pace
	if asleep() and items.is_empty() and traits.is_empty():
		var kind: UnitDef = content.get_unit(face())
		return maxi(kind.move if kind != null else 1, pace)
	var leader: UnitState = commander()
	var base: UnitDef = content.get_unit(leader.def_id)
	var now: UnitDef = Traits.fighting_def(content, self, leader)
	var own: int = maxi(base.move if base != null else 1, now.move if now != null else 1)
	return maxi(own + Items.army_move(content, self) + tide, pace)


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
		if army.asleep():
			army.ap = army.pace_asleep(content)
			army.acts = army.ap
			continue
		for unit: UnitState in army.units:
			if not unit.traits.is_empty():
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
		army.ap = maxi(slowest, 1) if not army.is_empty() else 0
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
	if asleep():
		for squad: Squad in _squads:
			if unit_id >= squad.first and unit_id < squad.first + squad.count:
				return true
		return false
	for unit: UnitState in units:
		if unit.id == unit_id:
			return true
	return false


## Its units for a save: those of the same kind and health in a row, with nothing else to tell, as one entry with their number ("n"). The same whether it
## is [method asleep] or not.
func _units_to_list() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if asleep():
		for squad: Squad in _squads:
			list.append({"id": squad.first, "def": squad.def_id, "hp": squad.hp})
			if squad.count > 1:
				list[-1]["n"] = squad.count
		return list
	var last: Squad = null
	for unit: UnitState in units:
		if last != null and last.goes_on_with(unit):
			last.count += 1
			list[-1]["n"] = last.count
			continue
		list.append(unit.to_dict())
		last = Squad.of(unit.def_id, unit.id, 1, unit.hp) if unit.is_fresh() else null
	return list


## Reads what [method _units_to_list] wrote.
func _units_from_list(list: Array[Dictionary]) -> void:
	var fresh: bool = list.all(func(entry: Dictionary) -> bool:
		return entry.has("id") and entry.has("def") and entry.has("hp") and entry.size() == (4 if entry.has("n") else 3))
	for entry: Dictionary in list:
		var count: int = clampi(DictRead.get_int(entry, "n", 1), 1, MOST_IN_ROW)
		var unit: UnitState = UnitState.from_dict(entry)
		if fresh:
			_count_in(unit.def_id, unit.id, count, unit.hp)
			continue
		units.append(unit)
		for index: int in range(1, count):
			var next: UnitState = UnitState.from_dict(entry)
			next.id = unit.id + index
			units.append(next)


func to_dict() -> Dictionary:
	var unit_list: Array[Dictionary] = _units_to_list()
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
	if not flank.is_empty():
		data["flank"] = flank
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
	if rite != null:
		data["rite"] = rite.to_dict()
	if not captives.is_empty():
		data["captives"] = captives.duplicate()
	if eats:
		data["eats"] = true
	if takes:
		data["takes"] = true
	if tide > 0:
		data["tide"] = tide
	if bared >= 0:
		data["bared"] = bared
	if posse > 0:
		data["posse"] = posse
	if band != null:
		data["band"] = band.to_dict()
	return data


## What is always written of an army; guards have nothing else to tell.
const ALWAYS: Array = ["id", "owner", "pos", "ap", "acts", "leader", "units", "items"]


static func from_dict(data: Dictionary) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = DictRead.get_int(data, "id")
	army.owner = DictRead.get_int(data, "owner")
	army.pos = WorldPos.from_dict(DictRead.get_dict(data, "pos"))
	army.ap = DictRead.get_int(data, "ap")
	army.acts = DictRead.get_int(data, "acts", army.ap)
	army.leader_id = DictRead.get_int(data, "leader")
	army._units_from_list(DictRead.get_dict_array(data, "units"))
	for entry: Dictionary in DictRead.get_dict_array(data, "items"):
		army.items.append(ItemState.from_dict(entry))
	if data.size() == ALWAYS.size() and data.has_all(ALWAYS):
		return army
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
	var beside: String = DictRead.get_string(data, "flank")
	army.flank = beside if FLANKS.has(beside) else ""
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
	army.eats = DictRead.get_bool(data, "eats")
	army.takes = DictRead.get_bool(data, "takes")
	army.tide = maxi(DictRead.get_int(data, "tide"), 0)
	army.bared = DictRead.get_int(data, "bared", -1)
	army.posse = maxi(DictRead.get_int(data, "posse"), 0)
	if data.has("rite"):
		army.rite = RiteState.from_dict(DictRead.get_dict(data, "rite"))
	army.captives = RegionMap.people_from(DictRead.get_dict(data, "captives"))
	if data.has("band"):
		army.band = BandState.from_dict(DictRead.get_dict(data, "band"))
	return army

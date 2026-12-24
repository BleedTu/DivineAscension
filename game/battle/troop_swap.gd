class_name TroopSwap
extends RefCounted
## What a click does in the troop view's Troop mode: units of your other armies on the tile join the gold army, as many as its
## commanders can lead, and units of the gold army leave it. A soldier who leaves stays on the tile without a commander; a
## commander who served there gets an army of their own again. A commander joins with the whole army, a builder never
## ([TransferUnitsCommand]). A double click does the same with all of that kind in that army ([method more]).

## Changes made since [method begin], each to be taken back by one [UndoTransferCommand].
var done: int = 0
## Why nothing or not all of it was done; "" when it was.
var hint: String = ""

## The last click: from which army, which kind, and whether they left the gold army. "from" 0: nothing to go on with.
var _from: int = 0
var _kind: String = ""
var _leaving: bool = false
## The armies on the tile at the last change.
var _here: Array[ArmyState] = []


func begin() -> void:
	done = 0
	hint = ""


## Nothing to go on with for a double click.
func forget() -> void:
	_from = 0


## Whether [param army] can take units in: a commander leads it, who is no builder.
static func can_lead(army: ArmyState) -> bool:
	return army != null and not army.leaderless() and not Builders.leads(Game.content, army)


## Who of [param army] goes when the units in [param picked] move to another army, or with [param leaving] out of theirs: its
## leader only to another army and with everyone in it, a builder to none.
static func movers(army: ArmyState, picked: Dictionary[int, bool], leaving: bool) -> Array[UnitState]:
	var all: bool = not leaving and army.units.all(func(unit: UnitState) -> bool: return picked.has(unit.id))
	return army.units.filter(func(unit: UnitState) -> bool:
		return picked.has(unit.id) and (all or unit.id != army.leader_id) and (leaving or not Game.content.get_unit(unit.def_id).builder))


## Why nobody can join when the gold army has no commander who can lead: another of [param armies] has to be gold, if one can.
static func no_taker(armies: Array[ArmyState]) -> String:
	if armies.any(func(army: ArmyState) -> bool: return can_lead(army)):
		return Lang.t("Click the card of a commander first: that army takes them in.")
	return Lang.t("Troops without a commander: nobody here can lead them.")


## The units of [param armies] that a click brings into [param gold], by id.
static func joining(armies: Array[ArmyState], gold: ArmyState) -> Dictionary[int, bool]:
	var found: Dictionary[int, bool] = {}
	if not can_lead(gold) or gold.attack_target != null:
		return found
	var room: int = Leadership.of(Game.content, gold) - Leadership.used(Game.content, gold)
	for army: ArmyState in armies:
		if army.id == gold.id or Builders.leads(Game.content, army):
			continue
		for unit: UnitState in army.units:
			var def: UnitDef = Game.content.get_unit(unit.def_id)
			if unit.id == army.leader_id:
				if Leadership.used(Game.content, army) - Leadership.of(Game.content, army) <= maxi(room, 0):
					found[unit.id] = true
			elif not def.builder and Leadership.points_of(def) <= maxi(room, 0):
				found[unit.id] = true
	return found


## A click on [param unit_id], one of the units of [param armies], with [param gold] the army that is changed.
func click(unit_id: int, gold: ArmyState, armies: Array[ArmyState]) -> void:
	forget()
	_here = armies
	var holder: ArmyState = null
	for army: ArmyState in armies:
		holder = army if army.has_unit(unit_id) else holder
	if holder == null or gold == null:
		return
	var picked: Dictionary[int, bool] = {unit_id: true}
	var leaving: bool = holder.id == gold.id
	if unit_id == holder.leader_id and not gold.leaderless():
		if leaving:
			hint = Lang.t("%s leads this army and stays.") % _name(holder)
			return
		for unit: UnitState in holder.units:
			picked[unit.id] = true
	elif leaving and gold.leaderless():
		hint = no_taker(armies)
		return
	var kind: String = ""
	for unit: UnitState in holder.units:
		kind = unit.def_id if unit.id == unit_id else kind
	var whole: bool = picked.size() > 1
	var from: int = holder.id
	if _move(holder, gold, movers(holder, picked, leaving), leaving) and not whole:
		_from = from
		_kind = kind
		_leaving = leaving


## The double click after a click: all others of that kind in that army do the same.
func more(gold: ArmyState) -> void:
	var holder: ArmyState = Game.core.state.get_army(_from) if _from > 0 else null
	forget()
	if holder == null or gold == null:
		return
	var picked: Dictionary[int, bool] = {}
	for unit: UnitState in holder.units:
		if unit.def_id == _kind and unit.id != holder.leader_id:
			picked[unit.id] = true
	if not picked.is_empty():
		_move(holder, gold, movers(holder, picked, _leaving), _leaving)


## Units in a box drawn on the field: those of other armies join; when all of them are the gold army's, they leave it.
func box(picked: Dictionary[int, bool], gold: ArmyState, armies: Array[ArmyState]) -> void:
	forget()
	_here = armies
	if gold == null:
		return
	var others: bool = false
	for army: ArmyState in armies:
		if army.id == gold.id:
			continue
		var going: Array[UnitState] = movers(army, picked, false)
		if picked.has(army.leader_id) and not going.any(func(unit: UnitState) -> bool: return unit.id == army.leader_id) and hint.is_empty():
			hint = Lang.t("%s stays: a commander joins another only with the whole army.") % _name(army) if not Builders.leads(Game.content, army) \
				else Lang.t("A builder joins no army.")
		others = others or army.units.any(func(unit: UnitState) -> bool: return picked.has(unit.id))
		if not going.is_empty():
			_move(army, gold, going, false)
	if not others and not gold.leaderless():
		_move(gold, gold, movers(gold, picked, true), true)


## Moves [param units] of [param from] to [param gold], or with [param leaving] out of it. False when nobody moved.
func _move(from: ArmyState, gold: ArmyState, units: Array[UnitState], leaving: bool) -> bool:
	if units.is_empty():
		if hint.is_empty():
			hint = Lang.t("A builder joins no army.")
		return false
	if not leaving and not can_lead(gold):
		hint = no_taker(_here)
		return false
	var going: Array[int] = []
	var room: int = 0
	if not leaving:
		room = maxi(Leadership.of(Game.content, gold) - Leadership.used(Game.content, gold), 0)
		# Commanders who join bring their leadership, whoever comes first.
		for unit: UnitState in units:
			var def: UnitDef = Game.content.get_unit(unit.def_id)
			room += def.leadership if def.commander else 0
	var whole: bool = units.any(func(unit: UnitState) -> bool: return unit.id == from.leader_id)
	for unit: UnitState in units:
		var points: int = Leadership.points_of(Game.content.get_unit(unit.def_id))
		if leaving or whole or points <= room:
			room -= points
			going.append(unit.id)
	if going.size() < units.size():
		hint = Lang.t("%s cannot lead more.") % _name(gold)
	if going.is_empty():
		return false
	var command: TransferUnitsCommand = TransferUnitsCommand.create(Game.core.state.current().id, from.id,
		TransferUnitsCommand.LEAVE if leaving else gold.id, going)
	var check: CommandResult = command.validate(Game.content, Game.core.state)
	if not check.ok:
		hint = check.reason
		return false
	if not Game.submit(command):
		return false
	done += 1
	return true


static func _name(army: ArmyState) -> String:
	var leader: UnitState = army.commander()
	var def: UnitDef = Game.content.get_unit(leader.def_id) if leader != null and not army.leaderless() else null
	return def.name if def != null else Lang.t("Leaderless troops")

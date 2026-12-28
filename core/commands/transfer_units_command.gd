class_name TransferUnitsCommand
extends Command
## Moves troops from one of a player's armies to another standing on the same tile. An army's leading
## commander moves only with everyone in it: the whole army joins the other, its commander then serves under the other's
## (their leadership counts together, and they take over when the leader falls), and it is gone. Armies waiting to attack cannot swap units: their troops are
## already in the battle. The army that takes the troops has only as much movement left as the slower of the
## two, so troops cannot walk further in a month by changing commanders. Items worn by a moved unit go with it.
## With [constant LEAVE] as the taking army the troops are left on the tile without a commander: they join the
## player's leaderless troops there, or become new ones ([method ArmyState.leaderless]). A commander among them gets an army
## of their own again instead, with as many of the troops as they can lead; builders stay alone. The taking army's
## commanders must have the leadership for the troops ([Leadership]), and moving a commander out must not leave
## its army's troops without enough.

const TYPE: String = "transfer_units"
## [member to_army] for leaving the troops on the tile.
const LEAVE: int = 0

var from_army: int = 0
var to_army: int = 0
var unit_ids: Array[int] = []


static func create(player_id: int, from: int, to: int, units: Array[int]) -> TransferUnitsCommand:
	var command: TransferUnitsCommand = TransferUnitsCommand.new()
	command.player = player_id
	command.from_army = from
	command.to_army = to
	command.unit_ids = units.duplicate()
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var giver: ArmyState = state.get_army(from_army)
	var taker: ArmyState = state.get_army(to_army) if to_army != LEAVE else giver
	if giver == null or taker == null:
		return CommandResult.refused(Lang.t("That army no longer exists."))
	if to_army == LEAVE:
		if giver.leaderless():
			return CommandResult.refused(Lang.t("Those troops already have no commander."))
	if giver.owner != player or taker.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if giver.band != null or taker.band != null:
		return CommandResult.refused(Lang.t("A caravan goes its own way."))
	if giver.id == taker.id and to_army != LEAVE:
		return CommandResult.refused(Lang.t("The units are already in that army."))
	if not giver.pos.equals(taker.pos):
		return CommandResult.refused(Lang.t("Units can only change armies on the same tile."))
	if giver.attack_target != null or taker.attack_target != null:
		return CommandResult.refused(Lang.t("An army waiting to attack cannot swap units."))
	if to_army != LEAVE and Builders.leads(content, taker):
		return CommandResult.refused(Lang.t("A builder cannot lead troops."))
	if taker.leaderless() and to_army != LEAVE:
		return CommandResult.refused(Lang.t("Those troops have no commander to lead more."))
	if unit_ids.is_empty():
		return CommandResult.refused(Lang.t("No units chosen."))
	var moving: Array[UnitState] = []
	for unit_id: int in unit_ids:
		if not giver.has_unit(unit_id):
			return CommandResult.refused(Lang.t("That unit is not in the army."))
		if unit_id == giver.leader_id and to_army == LEAVE:
			return CommandResult.refused(Lang.t("A commander cannot leave the army it leads."))
		if unit_id == giver.leader_id and not giver.units.all(func(unit: UnitState) -> bool: return unit_ids.has(unit.id)):
			return CommandResult.refused(Lang.t("A commander joins another only with the whole army."))
		for unit: UnitState in giver.units:
			if unit.id == unit_id:
				moving.append(unit)
				if to_army != LEAVE and content.get_unit(unit.def_id).builder:
					return CommandResult.refused(Lang.t("A builder joins no army."))
	# Neither army may end further over its leadership than it was ([Leadership]).
	var none: Array[UnitState] = []
	if to_army != LEAVE and Leadership.overload_after(content, taker, moving, none) > Leadership.overload_after(content, taker, none, none):
		return CommandResult.refused(Lang.t("The commanders there cannot lead that many more command points."))
	if Leadership.limited(giver) and \
			Leadership.overload_after(content, giver, none, moving) > Leadership.overload_after(content, giver, none, none):
		return CommandResult.refused(Lang.t("The troops left behind would need more leadership than their commanders have."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var giver: ArmyState = state.get_army(from_army)
	var step: Dictionary = Swaps.before(state, giver, unit_ids.size() >= giver.size())
	var events: Array[GameEvent] = _leave(content, state, giver) if to_army == LEAVE else _move(state, giver, state.get_army(to_army), unit_ids)
	Swaps.remember(state, step)
	return events


## The chosen units leave [param giver]: each commander among them with an army of their own and as many of the troops as they
## can lead, those with the most leadership first; the others stay on the tile without a commander.
func _leave(content: ContentDB, state: GameState, giver: ArmyState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var chiefs: Array[UnitState] = []
	var troops: Array[UnitState] = []
	for unit: UnitState in giver.units:
		if unit_ids.has(unit.id):
			(chiefs if content.get_unit(unit.def_id).commander else troops).append(unit)
	chiefs.sort_custom(func(a: UnitState, b: UnitState) -> bool:
		var more: int = content.get_unit(a.def_id).leadership - content.get_unit(b.def_id).leadership
		return more > 0 or (more == 0 and a.id < b.id))
	for chief: UnitState in chiefs:
		var going: Array[int] = [chief.id]
		var def: UnitDef = content.get_unit(chief.def_id)
		var room: int = def.leadership if not def.builder else 0
		var staying: Array[UnitState] = []
		for unit: UnitState in troops:
			var points: int = Leadership.points_of(content.get_unit(unit.def_id))
			if points <= room:
				room -= points
				going.append(unit.id)
			else:
				staying.append(unit)
		troops = staying
		events.append_array(_move(state, giver, Leadership.own_army(state, giver, chief), going))
	if not troops.is_empty():
		var rest: Array[int] = []
		for unit: UnitState in troops:
			rest.append(unit.id)
		events.append_array(_move(state, giver, left_behind(state, giver), rest))
	return events


## Moves [param going] from [param giver] to [param taker], with the items they wear.
func _move(state: GameState, giver: ArmyState, taker: ArmyState, going: Array[int]) -> Array[GameEvent]:
	var moving: Dictionary[int, bool] = {}
	for unit_id: int in going:
		moving[unit_id] = true
	var staying: Array[UnitState] = []
	for unit: UnitState in giver.units:
		if moving.has(unit.id):
			# In another army it stands with its own kind there, not where it was put in the old one.
			if to_army != LEAVE:
				unit.spot = UnitState.NO_SPOT
			taker.units.append(unit)
		else:
			staying.append(unit)
	giver.units = staying
	var kept_items: Array[ItemState] = []
	for item: ItemState in giver.items:
		if moving.has(item.bearer):
			taker.items.append(item)
		else:
			kept_items.append(item)
	giver.items = kept_items
	# Troops that moved this month slow down the army that takes them, also when they were left on the way.
	# The commander can still use what that takes from it for rituals and building ([method ArmyState.restricted]).
	taker.acts = taker.points_left()
	taker.ap = mini(taker.ap, giver.ap)
	if giver.is_empty():
		# Nobody is left: the baggage goes along and the army is gone.
		taker.items.append_array(giver.items)
		giver.items = []
		for race: String in giver.captives:
			taker.captives[race] = (taker.captives[race] if taker.captives.has(race) else 0) + giver.captives[race]
		giver.captives.clear()
		state.remove_army(giver.id)
	return [GameEvent.make(GameEvent.UNITS_TRANSFERRED, {"player": player, "from": from_army, "to": taker.id,
		"units": going.duplicate()})]


## The player's leaderless troops on [param giver]'s tile, made when there are none.
static func left_behind(state: GameState, giver: ArmyState) -> ArmyState:
	var band: ArmyState = Leadership.guard_on(state, giver.pos, giver.owner)
	if band.is_empty():
		band.ap = giver.ap
		band.acts = giver.ap
	return band


func _fields() -> Dictionary:
	return {"from": from_army, "to": to_army, "units": unit_ids.duplicate()}


static func from_fields(data: Dictionary) -> TransferUnitsCommand:
	var units: Array[int] = []
	for value: Variant in DictRead.get_array(data, "units"):
		units.append(roundi(DictRead.to_float(value, -1.0)))
	return TransferUnitsCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "from"),
		DictRead.get_int(data, "to"), units)

class_name TransferUnitsCommand
extends Command
## Moves troops from one of a player's armies to another standing on the same tile. An army's leading
## commander never moves (it is the army). Armies waiting to attack cannot swap units: their troops are
## already in the battle. The army that takes the troops has only as much movement left as the slower of the
## two, so troops cannot walk further in a month by changing commanders. Items worn by a moved unit go with it.

const TYPE: String = "transfer_units"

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


func validate(_content: ContentDB, state: GameState) -> CommandResult:
	var giver: ArmyState = state.get_army(from_army)
	var taker: ArmyState = state.get_army(to_army)
	if giver == null or taker == null:
		return CommandResult.refused("That army no longer exists.")
	if giver.owner != player or taker.owner != player:
		return CommandResult.refused("That army is not yours.")
	if giver.id == taker.id:
		return CommandResult.refused("The units are already in that army.")
	if not giver.pos.equals(taker.pos):
		return CommandResult.refused("Units can only change armies on the same tile.")
	if giver.attack_target != null or taker.attack_target != null:
		return CommandResult.refused("An army waiting to attack cannot swap units.")
	if taker.leaderless():
		return CommandResult.refused("Those troops have no commander to lead more.")
	if unit_ids.is_empty():
		return CommandResult.refused("No units chosen.")
	for unit_id: int in unit_ids:
		if not giver.has_unit(unit_id):
			return CommandResult.refused("That unit is not in the army.")
		if unit_id == giver.leader_id:
			return CommandResult.refused("A commander cannot leave the army it leads.")
	return CommandResult.accepted()


func apply(_content: ContentDB, state: GameState) -> Array[GameEvent]:
	var giver: ArmyState = state.get_army(from_army)
	var taker: ArmyState = state.get_army(to_army)
	var moving: Dictionary[int, bool] = {}
	for unit_id: int in unit_ids:
		moving[unit_id] = true
	var staying: Array[UnitState] = []
	for unit: UnitState in giver.units:
		if moving.has(unit.id):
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
	# Troops that moved this month slow down the army that takes them (leaderless troops have not moved).
	if not giver.leaderless():
		taker.ap = mini(taker.ap, giver.ap)
	if giver.units.is_empty():
		# The last of the leaderless troops: their baggage goes along and the band is gone.
		taker.items.append_array(giver.items)
		state.remove_army(giver.id)
	return [GameEvent.make(GameEvent.UNITS_TRANSFERRED, {"player": player, "from": from_army, "to": to_army,
		"units": unit_ids.duplicate()})]


func _fields() -> Dictionary:
	return {"from": from_army, "to": to_army, "units": unit_ids.duplicate()}


static func from_fields(data: Dictionary) -> TransferUnitsCommand:
	var units: Array[int] = []
	for value: Variant in DictRead.get_array(data, "units"):
		units.append(roundi(DictRead.to_float(value, -1.0)))
	return TransferUnitsCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "from"),
		DictRead.get_int(data, "to"), units)

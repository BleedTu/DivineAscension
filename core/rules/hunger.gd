class_name Hunger
extends RefCounted
## What Deep Ones do to a land they stand in, month by month ([RegionsDef.Feast]). All of them eat; only a cult ([CultDef]) and a horde ([Horde])
## take people away.
##
## - Eating: an army told to ([member ArmyState.eats]) eats of the people of the region, one for every ten Deep Ones. Its player gets food, the Deep
##   Ones of the army heal and are gorged for the next month ([member RegionsDef.Feast.gorged]). Some people flee to other regions, and those who
##   stay hate whoever did it ([member RegionMap.Region.eaten_by]). A region can be eaten empty.
## - Taking: a cult's army told to ([member ArmyState.takes]) drags people of the region off, more with more control of it, and less control lets some
##   flee. It holds one for each soldier ([method Cult.room_of]).
## - Neither works on the land of somebody its player is not at war with.
## - The dead: a cult's Deep Ones who win a battle eat the fallen enemies nobody dragged off.


## How many Deep Ones there are in [param army].
static func eaters(content: ContentDB, army: ArmyState) -> int:
	var count: int = 0
	for squad: ArmyState.Squad in army.squads():
		var def: UnitDef = content.get_unit(squad.def_id)
		if def != null and content.regions.feast.is_eater(def):
			count += squad.count
	return count


## Whether [param army] can be told to eat the people around it.
static func can_eat(content: ContentDB, army: ArmyState) -> bool:
	return army.owner >= 0 and not Builders.leads(content, army) and eaters(content, army) > 0


## Whether [param army] can be told to take the people around it: only Deep Ones of a cult do.
static func can_take(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	return can_eat(content, army) and Cult.of_army(content, state, army) != null


## Why nobody is eaten or taken where [param army] stands; "" when somebody can be.
static func refusal(content: ContentDB, state: GameState, army: ArmyState) -> String:
	var region: RegionMap.Region = Population.region_at(state, army.pos)
	if region == null or region.free_people() <= 0:
		return Lang.t("Nobody lives here.")
	var lord: int = Population.commander_of(content, state, army.pos.world, Population.on(state, army.pos.world).region_at(army.pos.cell))
	if lord >= 0 and lord != army.owner and not Relations.can_attack(content, state, army.owner, lord):
		return Lang.t("The people here obey %s, who is your friend.") % state.players[lord].name
	return ""


## How many people [param army] eats where it stands in a month.
static func meal(content: ContentDB, state: GameState, army: ArmyState) -> int:
	var region: RegionMap.Region = Population.region_at(state, army.pos)
	return mini(ceili(eaters(content, army) / float(content.regions.feast.each)), region.free[_most(region)]) if region != null and region.free_people() > 0 else 0


## How many people [param army] takes where it stands in a month: (taken, fled).
static func haul(content: ContentDB, state: GameState, army: ArmyState) -> Vector2i:
	var cult: CultDef = Cult.of_army(content, state, army)
	var region: RegionMap.Region = Population.region_at(state, army.pos)
	if cult == null or region == null or region.free_people() <= 0:
		return Vector2i.ZERO
	var control: int = RegionControl.control_of(content, state, army.owner, army.pos.world, Population.on(state, army.pos.world).region_at(army.pos.cell))
	var room: int = Cult.room_of(content, army) - Horde.count(army.captives)
	if control <= 0 or room <= 0:
		return Vector2i.ZERO
	var there: int = region.free[_most(region)]
	var taken: int = mini(mini(maxi(floori(there * cult.takes_percent * control / 10000.0), ceili(army.size() * cult.takes_least / 100.0)), there), room)
	return Vector2i(taken, mini(floori(there * content.regions.feast.flee * (100 - control) / 10000.0), there - taken))


## The race most of the free people of [param region] are of.
static func _most(region: RegionMap.Region) -> String:
	var most: String = ""
	for race: String in region.free:
		if most.is_empty() or region.free[race] > region.free[most]:
			most = race
	return most


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	_forget(content, state)
	for player: PlayerState in state.players:
		if player.npc or player.eliminated:
			continue
		for army: ArmyState in state.armies_of(player.id, true):
			var takes: bool = army.takes or (player.is_ai and Cult.of(content, player) != null)
			var eats: bool = army.eats or (player.is_ai and Cult.of(content, player) != null)
			if (not takes and not eats) or not can_eat(content, army) or not refusal(content, state, army).is_empty():
				continue
			if takes and can_take(content, state, army):
				_take(content, state, army, events)
			if eats:
				eat(content, state, army, events)
	return events


## Hatred of those who ate them fades from the people of all regions.
static func _forget(content: ContentDB, state: GameState) -> void:
	for map: WorldMap in state.worlds:
		if map.regions == null:
			continue
		for region: RegionMap.Region in map.regions.list:
			for player: int in region.eaten_by.keys():
				region.eaten_by[player] -= content.regions.feast.forgets
				if region.eaten_by[player] <= 0:
					region.eaten_by.erase(player)


static func _take(content: ContentDB, state: GameState, army: ArmyState, events: Array[GameEvent]) -> void:
	var region: RegionMap.Region = Population.region_at(state, army.pos)
	var race: String = _most(region)
	var hauled: Vector2i = haul(content, state, army)
	if hauled.x <= 0:
		return
	region.free[race] -= hauled.x
	army.captives[race] = (army.captives[race] if army.captives.has(race) else 0) + hauled.x
	var fled: int = _flee(state, army.pos, region, race, hauled.y)
	events.append(GameEvent.make(GameEvent.PEOPLE_TAKEN, _told(state, army, race, hauled.x, fled)))


## The Deep Ones of [param army] eat of the people around it for a month. A horde does it without being told.
static func eat(content: ContentDB, state: GameState, army: ArmyState, events: Array[GameEvent]) -> void:
	var feast: RegionsDef.Feast = content.regions.feast
	var region: RegionMap.Region = Population.region_at(state, army.pos)
	var eaten: int = meal(content, state, army)
	if eaten <= 0:
		return
	var race: String = _most(region)
	region.free[race] -= eaten
	var fled: int = _flee(state, army.pos, region, race, ceili(region.free[race] * feast.flee / 100.0))
	var told: Dictionary = _told(state, army, race, eaten, fled)
	var player: PlayerState = state.players[army.owner]
	if not player.npc:
		Economy.add(player, {"food": eaten * feast.food})
		told["food"] = eaten * feast.food
		region.eaten_by[army.owner] = feast.hate
	# This month's end takes one off again: they fight gorged until the next one.
	Traits.grant_army(content, army, feast.gorged, 2)
	for unit: UnitState in army.units:
		if not feast.is_eater(content.get_unit(unit.def_id)):
			continue
		var full: int = Traits.fighting_def(content, army, unit).hp
		if unit.hp < full:
			unit.hp = mini(full, unit.hp + ceili(full * feast.heals / 100.0))
	events.append(GameEvent.make(GameEvent.PEOPLE_EATEN, told))


static func _told(state: GameState, army: ArmyState, race: String, count: int, fled: int) -> Dictionary:
	return {"by": army.owner, "race": race, "count": count, "fled": fled, "world": army.pos.world, "region": Population.on(state, army.pos.world).region_at(army.pos.cell), "pos": army.pos.to_dict()}


## Up to [param some] people of [param race] leave [param region] for the nearest other one where their kind lives. Returns how many.
static func _flee(state: GameState, from: WorldPos, region: RegionMap.Region, race: String, some: int) -> int:
	var map: RegionMap = Population.on(state, from.world)
	var to: RegionMap.Region = Horde._nearest_with(map, race, from.cell, map.region_at(from.cell))
	var gone: int = mini(some, region.free[race]) if to != null else 0
	region.free[race] -= gone
	if gone > 0:
		to.free[race] += gone
	return gone


## After a battle: the Deep Ones among [param winners] eat the enemies who [param fell] (unit ids), but [param dragged] of them who were taken alive. Only
## flesh: no spirits, no undead, no ships. Returns the event, or null when there was nothing for them.
static func eat_dead(content: ContentDB, state: GameState, winners: Array[ArmyState], losers: Array[ArmyState], fell: Dictionary[int, bool], dragged: int) -> GameEvent:
	var first: ArmyState = null
	for army: ArmyState in winners:
		if first == null and army.owner >= 0 and army.units.any(func(unit: UnitState) -> bool: return not fell.has(unit.id) and content.regions.feast.is_eater(content.get_unit(unit.def_id))):
			first = army
	if first == null:
		return null
	var food: int = -dragged
	for loser: ArmyState in losers:
		for unit: UnitState in loser.units:
			if fell.has(unit.id) and is_flesh(content, unit.def_id):
				var size: int = content.get_unit(unit.def_id).size
				food += size * size
	food *= content.regions.feast.corpse
	if food <= 0:
		return null
	Economy.add(state.players[first.owner], {"food": food})
	return GameEvent.make(GameEvent.DEAD_EATEN, {"player": first.owner, "army": first.id, "food": food, "pos": first.pos.to_dict()})


## Whether somebody could eat a fallen [param unit_id].
static func is_flesh(content: ContentDB, unit_id: String) -> bool:
	var def: UnitDef = content.get_unit(unit_id)
	return def != null and not Array(content.regions.feast.no_flesh).any(func(tag: String) -> bool: return def.tags.has(tag))

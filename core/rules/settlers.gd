class_name Settlers
extends RefCounted
## What becomes of the people of an NPC faction when one of its places falls ([member RealmDef.refugees]), and how it comes back
## ([member RealmDef.settlers]).
##
## - Most people of the place flee to the nearest of the faction's larger places. They are a band on the map that can be caught.
##   Those who arrive live there from then on. The place they left is empty ([member SiteState.emptied]).
## - An empty place of theirs gets no new guards. When no enemy holds it (or nobody guards it), the city sends settlers: people of its own, a few guards and the
##   goods to build with, all paid when they set out. There they rebuild the place. If they cannot, they bring back what they have. One group at a time.

## At least so many people stay behind for each that leaves with the settlers.
const STAY: int = 2
## How many people one unit of a band stands for, and how many units at most.
const HEADS: int = 10
const MOST_UNITS: int = 12


## The people of [param site] flee from [param army], which is about to take it.
static func flee(content: ContentDB, state: GameState, site: SiteState, army: ArmyState) -> GameEvent:
	var player: PlayerState = state.players[site.owner] if site.owner >= 0 else null
	var realm: RealmDef = Caravans.realm_of(content, player) if player != null else null
	var def: SiteDef = content.get_site(site.def_id)
	site.larder = SiteState.NO_LARDER
	if realm == null or realm.refugees.is_empty() or def == null or def.race.is_empty() or def.people <= 0 or site.emptied:
		return null
	var region: RegionMap.Region = Population.region_at(state, site.pos)
	if region == null:
		return null
	site.emptied = true
	var folk: int = floori(mini(def.people, region.free[def.race] if region.free.has(def.race) else 0) * realm.flee_percent / 100.0)
	var to: SiteState = _refuge(content, state, player, realm, site.pos, site.id)
	var way_out: WorldPos = _way_out(content, state, player, realm, site.pos, to)
	if folk <= 0 or to == null or way_out == null:
		return null
	region.free[def.race] -= folk
	var units: Dictionary[String, int] = {realm.folk_unit: clampi(ceili(folk / float(HEADS)), 1, MOST_UNITS)}
	var fleeing: ArmyState = NpcFactions.raise(content, state, player.id, way_out, units)
	fleeing.band = BandState.create(realm.refugees, to.id, BandState.HOME)
	fleeing.band.folk = folk
	return GameEvent.make(GameEvent.PLACE_FLED, {"faction": player.id, "by": army.owner, "site": site.id, "to": to.id, "folk": folk, "pos": way_out.to_dict()})


## [param army] has no home any more: it goes to the nearest larger place and stays there.
static func become_refugees(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, army: ArmyState) -> void:
	var to: SiteState = _refuge(content, state, player, realm, army.pos, -1)
	army.band = BandState.create(realm.refugees, to.id if to != null else -1, BandState.HOME)
	army.band.folk = army.units.size()


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var realm: RealmDef = Caravans.realm_of(content, player)
		if realm == null or realm.refugees.is_empty():
			continue
		var under_way: bool = false
		for army: ArmyState in state.armies_of(player.id, true).duplicate():
			if army.band == null or army.attack_target != null:
				continue
			if army.band.def_id == realm.refugees:
				events.append_array(_flee_on(content, state, player, realm, army))
			elif army.band.def_id == realm.settlers:
				under_way = true
				events.append_array(_settle(content, state, player, realm, army))
		if not under_way and not realm.settlers.is_empty() and player.alarms.is_empty() and not Dynasty.empty(player):
			_send(content, state, player, realm)
	return events


## Refugees on their way. Where they arrive they are free people again.
static func _flee_on(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	var home: SiteState = state.get_site(band.home)
	if home == null or home.owner != player.id or home.emptied:
		home = _refuge(content, state, player, realm, army.pos, -1)
		band.home = home.id if home != null else -1
		band.lose_way()
		if home == null:
			return []
	if army.pos.equals(home.pos):
		_arrive(content, state, home, band.folk)
		state.remove_army(army.id)
		return []
	band.goal = home.pos.duplicate_pos()
	return Gatherers._walk(content, state, army)


static func _arrive(content: ContentDB, state: GameState, site: SiteState, folk: int) -> void:
	var map: RegionMap = RegionControl.on(state, site.pos.world)
	var race: String = content.get_site(site.def_id).race
	if map == null or not map.peopled or race.is_empty():
		return
	var region: RegionMap.Region = map.list[map.region_at(site.pos.cell)]
	if region.ocean:
		region.ocean = false
		map.beside.clear()
	region.free[race] = (region.free[race] if region.free.has(race) else 0) + folk


## Settlers set out for the nearest place that stands empty, when the treasury has what it takes.
static func _send(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef) -> void:
	var from: SiteState = _refuge(content, state, player, realm, null, -1)
	if from == null or from.emptied or Caravans.starves(from):
		return
	var region: RegionMap.Region = Population.region_at(state, from.pos)
	var race: String = content.get_site(from.def_id).race
	var target: SiteState = null
	for site: SiteState in state.sites_on(from.pos.world):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and def.faction == player.faction_id and def.people > 0 and site.emptied and _open(content, state, player, site) \
				and (target == null or Gatherers._gap(site.pos, from.pos) < Gatherers._gap(target.pos, from.pos)) and _joined(content, state, realm, from.pos, site.pos):
			target = site
	if target == null:
		return
	var folk: int = mini(content.get_site(target.def_id).people, realm.settlers_most)
	if region == null or not region.free.has(race) or region.free[race] < folk * (STAY + 1):
		return
	var goods: Dictionary[String, int] = {}
	for good: String in realm.settler_cost:
		goods[good] = ceili(realm.settler_cost[good] * folk / 100.0)
	var total: Dictionary[String, int] = goods.duplicate()
	var faction: FactionDef = content.get_faction(player.faction_id)
	for unit_id: String in realm.settler_escort:
		Warbands._add(total, faction.price_of(content.get_unit(unit_id)), realm.settler_escort[unit_id])
	if not Economy.can_afford(player, total):
		return
	var army: ArmyState = pay_for(content, state, player, realm.settler_escort, from.pos)
	if army == null:
		return
	Economy.pay(player, goods)
	region.free[race] -= folk
	var settler: UnitDef = content.get_unit(realm.folk_unit)
	for _one: int in clampi(ceili(folk / float(HEADS)), 1, MOST_UNITS):
		NpcFactions._enlist(content, state, army, settler)
	army.band = BandState.create(realm.settlers, from.id, BandState.PATROL)
	army.band.mark = target.id
	army.band.folk = folk
	army.band.goods = goods
	army.band.goal = target.pos.duplicate_pos()


## Whether [param player]'s people can settle at [param site] again: it is theirs, or nobody defends it against them.
static func _open(content: ContentDB, state: GameState, player: PlayerState, site: SiteState) -> bool:
	if not ConquestRules.hostile_armies_at(content, state, site.pos, player.id).is_empty():
		return false
	if site.owner == player.id or site.owner < 0:
		return true
	return Relations.at_war(content, state, player.id, site.owner) and not ConquestRules.garrisoned_against(content, state, site, player.id)


static func _settle(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	var home: SiteState = state.get_site(band.home)
	var target: SiteState = state.get_site(band.mark)
	if band.errand == BandState.PATROL and (target == null or not target.emptied or not _open(content, state, player, target) or Caravans._in_danger(content, state, army)):
		band.errand = BandState.HOME
		band.lose_way()
	if band.errand == BandState.HOME:
		if home == null or home.owner != player.id or home.emptied:
			become_refugees(content, state, player, realm, army)
			return []
		if army.pos.equals(home.pos):
			Economy.add(player, band.goods)
			_arrive(content, state, home, band.folk + realm_soldiers(realm, army))
			state.remove_army(army.id)
			return []
		band.goal = home.pos.duplicate_pos()
		return Gatherers._walk(content, state, army)
	var events: Array[GameEvent] = []
	if not army.pos.equals(target.pos):
		band.goal = target.pos.duplicate_pos()
		events = Gatherers._walk(content, state, army)
	if army.pos.equals(target.pos):
		events.append_array(ConquestRules.enter(content, state, army))
		if target.owner == player.id:
			target.emptied = false
			_arrive(content, state, target, band.folk)
			# The guards stay as the first of the new post.
			army.units = army.units.filter(func(unit: UnitState) -> bool: return unit.def_id != realm.folk_unit)
			army.band = null
			if army.units.is_empty():
				state.remove_army(army.id)
			events.append(GameEvent.make(GameEvent.PLACE_REBUILT, {"faction": player.id, "site": target.id, "pos": target.pos.to_dict()}))
	return events


## Those of [param army] who are no settlers.
static func realm_soldiers(realm: RealmDef, army: ArmyState) -> int:
	return army.units.filter(func(unit: UnitState) -> bool: return unit.def_id != realm.folk_unit).size()


## A new army with [param units] at [param pos], paid whole and taken from the people; null when either is missing.
static func pay_for(content: ContentDB, state: GameState, player: PlayerState, units: Dictionary[String, int], pos: WorldPos) -> ArmyState:
	var faction: FactionDef = content.get_faction(player.faction_id)
	var total: Dictionary[String, int] = {}
	var many: int = 0
	for unit_id: String in units:
		Warbands._add(total, faction.price_of(content.get_unit(unit_id)), units[unit_id])
		many += units[unit_id]
	if not Economy.can_afford(player, total) or not NpcFactions.take_people(content, state, player, faction, many):
		return null
	Economy.pay(player, total)
	return NpcFactions.raise(content, state, player.id, pos, units)



## Those of [param units] who are missing in [param army] are replaced, as far as the treasury has enough.
static func fill_up(content: ContentDB, state: GameState, player: PlayerState, units: Dictionary[String, int], army: ArmyState) -> void:
	Warbands._refill(content, state, player, content.get_faction(player.faction_id), units, army)


## The place refugees near [param from] go to and settlers come from: of the best kind they hold, the nearest; the first when [param from] is null.
static func _refuge(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, from: WorldPos, but: int) -> SiteState:
	for kind: String in realm.refuge:
		var nearest: SiteState = null
		for site: SiteState in state.sites_of(player.id):
			if site.def_id != kind or site.id == but or site.emptied or (from != null and not _joined(content, state, realm, from, site.pos)):
				continue
			if nearest == null or (from != null and Gatherers._gap(site.pos, from) < Gatherers._gap(nearest.pos, from)):
				nearest = site
		if nearest != null:
			return nearest
	return null


static func _joined(content: ContentDB, state: GameState, realm: RealmDef, from: WorldPos, to: WorldPos) -> bool:
	return from.world == to.world and Landmass.joined(content, state.worlds[from.world], _folk_costs(content, realm), from.cell, to.cell)


## Action points a step for those who flee, by terrain id.
static func _folk_costs(content: ContentDB, realm: RealmDef) -> Dictionary[String, int]:
	var one: ArmyState = ArmyState.new()
	one.units.append(UnitState.create(-1, content.get_unit(realm.folk_unit)))
	return Gatherers._costs(content, one)


## The free tile beside [param pos] nearest to [param to]; null when every way out is closed.
static func _way_out(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, pos: WorldPos, to: SiteState) -> WorldPos:
	if to == null:
		return null
	var map: WorldMap = state.worlds[pos.world]
	var costs: Dictionary[String, int] = _folk_costs(content, realm)
	var best: WorldPos = null
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var at: WorldPos = WorldPos.at(pos.world, pos.cell + Vector2i(dx, dy))
			if at.equals(pos) or not map.in_bounds(at.cell) or costs[map.terrain_at(at.cell)] < 0 or state.site_at(at) != null \
					or state.armies_at(at).any(func(other: ArmyState) -> bool: return other.owner != player.id):
				continue
			if best == null or Gatherers._gap(at, to.pos) < Gatherers._gap(best, to.pos):
				best = at
	return best

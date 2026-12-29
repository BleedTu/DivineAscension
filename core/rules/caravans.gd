class_name Caravans
extends RefCounted
## The places of an NPC faction that cannot feed themselves ([member RealmDef.fed]) live on kelp. Each has a caravan of gatherers with a few
## guards: it swims to the nearest kelp farm ([member RealmDef.caravan_farms]) that nobody else holds, but a friend, cuts kelp for some months,
## brings it home and sets out again. Without a farm it can get to it cuts what grows wild, and brings much less.
##
## They go on when a player rules those places ([method served]): their gatherers are taken from the people there and paid from the player's
## store, and nobody can give them orders, but the player can keep them at home ([SetCaravansCommand]). While its larder lasts a place needs
## nothing from the store; then its people eat from the store like everybody else ([method Provision.unfed]).
##
## A place keeps food for so many months ([member SiteState.larder]). When a caravan does not come back in time ([member SiteState.due]) a new one,
## paid and manned like all their bands, sets out. They learn from it: every loss makes the next caravans bigger and better guarded
## ([member RealmDef.caravan_steps]), until none was lost for a long time. Who robs them has to reckon with [Vengeance]. A place without food starves: people die every month, the guards of the place grow weak and die too, and nobody who falls
## there is replaced. What a caravan carries is worth little to whoever robs it.

## How much longer than as the fish swims a way is taken to be.
const WINDING: float = 1.4

## A place is dying when it has had nothing for this many months; then so many percent of its people die each month.
const DYING_AFTER: int = 2
const DYING: int = 4
## With food for no more months than this a place sends its caravan past any danger.
const DESPERATE: int = 3
## With no more than this it waits for a missing caravan no longer.
const HUNGRY: int = 6
## How far from its place a caravan goes to a farm, in action points; how far it looks for wild kelp, in tiles, and how near is too near to be worth a caravan.
const FARM_FAR: int = 45
const FAR: int = 40
const NEAR: int = 3


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var faction: FactionDef = served(content, state, player)
		if faction == null:
			continue
		var realm: RealmDef = faction.realm
		if player.caravan_step > 0 and state.turn - player.caravan_lost >= realm.caravan_calm:
			player.caravan_step -= 1
			player.caravan_lost = state.turn
		var manned: Dictionary[int, bool] = {}
		for army: ArmyState in state.armies_of(player.id, true).duplicate():
			if army.band != null and army.band.def_id == realm.caravan and army.attack_target == null:
				manned[army.band.home] = true
				events.append_array(_month(content, state, player, faction, army))
		for site: SiteState in state.sites_of(player.id):
			if not realm.fed.has(site.def_id) or site.emptied:
				continue
			if site.larder == SiteState.NO_LARDER:
				site.larder = realm.larder_start
			_eat(content, state, site)
			if site.larder == 0:
				events.append(GameEvent.make(GameEvent.PLACE_STARVES, {"faction": player.id, "site": site.id, "pos": site.pos.to_dict()}))
			if manned.has(site.id) or player.no_caravans:
				continue
			if site.due > state.turn and site.larder > HUNGRY:
				# It may still come back.
				continue
			if site.due > 0:
				# It will not come back any more: the next ones are bigger and better guarded.
				site.due = 0
				player.caravan_step = mini(player.caravan_step + 1, maxi(realm.caravan_steps.size() - 1, 0))
				player.caravan_lost = state.turn
				events.append(GameEvent.make(GameEvent.CARAVAN_LOST, {"player": player.id, "site": site.id, "step": player.caravan_step}))
			_raise(content, state, player, faction, site)
	return events


## The faction whose way of living the places of [param player] have that caravans feed: an NPC faction's own, or that of the people of another
## race they rule ([Governance]); null when nothing of theirs is fed so.
static func served(content: ContentDB, state: GameState, player: PlayerState) -> FactionDef:
	if player.npc:
		var own: RealmDef = realm_of(content, player)
		return content.get_faction(player.faction_id) if own != null and not own.fed.is_empty() else null
	if not Provision.active(state, player):
		return null
	for faction_id: String in content.npc_faction_order:
		var realm: RealmDef = content.get_faction(faction_id).realm
		if realm != null and not realm.fed.is_empty() \
				and state.sites_of(player.id).any(func(site: SiteState) -> bool: return realm.fed.has(site.def_id)):
			return content.get_faction(faction_id)
	return null


static func realm_of(content: ContentDB, player: PlayerState) -> RealmDef:
	var faction: FactionDef = content.get_faction(player.faction_id) if player.npc and not player.eliminated and not player.fallen else null
	return faction.realm if faction != null else null


## Whether the people and guards of [param site] have nothing to eat.
static func starves(site: SiteState) -> bool:
	return site.larder != SiteState.NO_LARDER and site.larder <= 0


## How well the people of a region are fed that live on caravans, in percent; -1 when none of them do.
static func fed_percent(content: ContentDB, state: GameState, world: int, region: int) -> int:
	var all: int = 0
	var fed: int = 0
	for site: SiteState in RegionControl.sites_in(content, state, world, region):
		if site.larder == SiteState.NO_LARDER:
			continue
		var people: int = content.get_site(site.def_id).people
		all += people
		fed += 0 if starves(site) else people
	return roundi(fed * 100.0 / all) if all > 0 else -1


## A month's food goes. Below nothing [member SiteState.larder] counts the months of hunger.
static func _eat(content: ContentDB, state: GameState, site: SiteState) -> void:
	site.larder = maxi(site.larder - 1, -DYING_AFTER - 1)
	var hungry: bool = starves(site)
	if not state.players[site.owner].npc:
		# The store of whoever rules them feeds them now, if it can.
		return
	if hungry and site.larder < -DYING_AFTER:
		var map: RegionMap = Population.on(state, site.pos.world)
		if map != null:
			Classes.bury(content, state, Vector2i(site.pos.world, map.region_at(site.pos.cell)), ceili(content.get_site(site.def_id).people * DYING / 100.0))
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == site.owner and army.band == null and not state.players[site.owner].patrols.has(army.id):
			for unit: UnitState in army.units:
				unit.fed = Provision.toward(unit.fed, 0 if hungry else 100, content.regions.food_change)


## A new caravan for [param home], paid whole; none when the treasury does not have enough or nobody is left to go.
static func _raise(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, home: SiteState) -> void:
	var realm: RealmDef = faction.realm
	var army: ArmyState = Settlers.pay_for(content, state, player, faction, realm.caravan_of(player.caravan_step), home.pos)
	if army != null:
		army.band = BandState.create(realm.caravan, home.id, BandState.REST)
		army.band.idle = 1


static func _month(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, army: ArmyState) -> Array[GameEvent]:
	var realm: RealmDef = faction.realm
	var band: BandState = army.band
	var home: SiteState = state.get_site(band.home)
	if home == null or home.owner != player.id or home.emptied:
		# Their home fell while they were out: they are refugees now, or with a player free people of the next place.
		if not player.npc:
			_disband(content, state, player, army)
			return []
		Settlers.become_refugees(content, state, player, realm, army)
		return []
	if player.no_caravans:
		# Called back: home, and to other work.
		if army.pos.equals(home.pos) and band.goods.is_empty():
			Population.settle(content, state, home.pos, army.units)
			state.remove_army(army.id)
			home.due = 0
			return []
		if band.errand != BandState.HOME:
			_go_home(band, home)
	if band.errand == BandState.GATHER and home.larder > DESPERATE and _in_danger(content, state, army):
		_go_home(band, home)
	match band.errand:
		BandState.GATHER:
			if band.goal == null:
				_go_home(band, home)
			elif not army.pos.equals(band.goal):
				return Gatherers._walk(content, state, army)
			else:
				band.idle -= 1
				if band.idle <= 0:
					var farm: SiteState = state.site_at(army.pos)
					band.goods = realm.load_goods.duplicate()
					band.food = realm.load_months if farm != null and realm.caravan_farms.has(farm.def_id) else realm.wild_months
					_go_home(band, home)
			return []
		BandState.HOME:
			if not army.pos.equals(home.pos):
				band.goal = home.pos.duplicate_pos()
				return Gatherers._walk(content, state, army)
			if not band.goods.is_empty():
				home.larder = mini(maxi(home.larder, 0) + (band.food if band.food > 0 else realm.load_months), realm.larder_most)
				band.goods.clear()
				band.food = 0
			band.errand = BandState.REST
			band.goal = null
			band.idle = 1
			home.due = 0
			return []
	Settlers.fill_up(content, state, player, faction, realm.caravan_of(player.caravan_step), army)
	band.idle -= 1
	if band.idle <= 0:
		var farm: SiteState = farm_for(content, state, realm, army)
		var kelp: WorldPos = farm.pos.duplicate_pos() if farm != null else _kelp(content, state, realm, army)
		if kelp != null:
			band.errand = BandState.GATHER
			band.goal = kelp
			band.idle = state.rng.range_int(realm.cutting.x, realm.cutting.y)
			band.lose_way()
			# There and back, with some patience.
			home.due = state.turn + ceili(Gatherers._gap(kelp, army.pos) * WINDING / float(maxi(army.max_ap(content), 1))) * 2 + realm.cutting.y + realm.caravan_late
	return []


## Whether somebody stronger on the move is near who would attack [param army]; they are not afraid of guards at their posts, nor of animals that hunt nobody.
static func _in_danger(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	var own: float = NpcFactions.power_of(content, [army])
	for other: ArmyState in state.armies_within(army.pos.world, Rect2i(army.pos.cell - Vector2i.ONE * Gatherers.DANGER_TILES, Vector2i.ONE * (Gatherers.DANGER_TILES * 2 + 1))):
		var harmless: bool = other.owner < 0 and Bands.is_animals(content, other) and content.bands[other.band.def_id].hunts == null
		if not harmless and Gatherers._is_foe(content, state, army, other) and not Alarm.at_home(state, other) and NpcFactions.power_of(content, [other]) > own:
			return true
	return false


static func _go_home(band: BandState, home: SiteState) -> void:
	band.errand = BandState.HOME
	band.goal = home.pos.duplicate_pos()
	band.lose_way()


## They are common people again where [param player] has a region of their race nearest; without one they are gone.
static func _disband(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> void:
	var nearest: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		if site.pos.world == army.pos.world and Population.region_at(state, site.pos) != null \
				and (nearest == null or Gatherers._gap(site.pos, army.pos) < Gatherers._gap(nearest.pos, army.pos)):
			nearest = site
	if nearest != null:
		Population.settle(content, state, nearest.pos, army.units)
	state.remove_army(army.id)


## The nearest kelp farm [param army] can cut at: of nobody, of its own side or of friends, with nobody else on it and no other caravan on its way there;
## null for none.
static func farm_for(content: ContentDB, state: GameState, realm: RealmDef, army: ArmyState) -> SiteState:
	var costs: Dictionary[String, int] = Gatherers._costs(content, army)
	var taken: Dictionary[Vector3i, bool] = {}
	for other: ArmyState in state.armies_of(army.owner, true):
		if other != army and other.band != null and other.band.goal != null:
			taken[Pathfinder.node(other.band.goal)] = true
	var graph: Pathfinder.Graph = Pathfinder.Graph.new()
	graph.content = content
	graph.worlds = state.worlds
	graph.costs = costs
	var reach: Pathfinder.Reach = Pathfinder.reachable(graph, Pathfinder.node(army.pos), FARM_FAR, {})
	var nearest: SiteState = null
	for site: SiteState in state.sites_of_kinds(realm.caravan_farms):
		var node: Vector3i = Pathfinder.node(site.pos)
		if not reach.can_reach(node) or taken.has(node) \
				or (nearest != null and reach.cost_to(node) >= reach.cost_to(Pathfinder.node(nearest.pos))) \
				or (site.owner >= 0 and site.owner != army.owner and Relations.can_attack(content, state, army.owner, site.owner)) \
				or state.armies_at(site.pos).any(func(there: ArmyState) -> bool: return there.owner != army.owner):
			continue
		nearest = site
	return nearest


## The nearest free tile with kelp that [param army] can get to; null for none.
static func _kelp(content: ContentDB, state: GameState, realm: RealmDef, army: ArmyState) -> WorldPos:
	var map: WorldMap = state.worlds[army.pos.world]
	var costs: Dictionary[String, int] = Gatherers._costs(content, army)
	for ring: int in range(NEAR, FAR + 1):
		var found: Array[WorldPos] = []
		for step: int in range(-ring, ring + 1):
			for cell: Vector2i in [Vector2i(step, -ring), Vector2i(step, ring), Vector2i(-ring, step), Vector2i(ring, step)]:
				var pos: WorldPos = WorldPos.at(army.pos.world, army.pos.cell + cell)
				if map.in_bounds(pos.cell) and realm.caravan_ground.has(map.terrain_at(pos.cell)) and state.site_at(pos) == null and state.armies_at(pos).is_empty() \
						and Landmass.joined(content, map, costs, army.pos.cell, pos.cell):
					found.append(pos)
		if not found.is_empty():
			return found[state.rng.range_int(0, found.size() - 1)]
	return null

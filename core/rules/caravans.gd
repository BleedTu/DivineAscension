class_name Caravans
extends RefCounted
## The places of an NPC faction that cannot feed themselves ([member RealmDef.fed]) live on kelp. Each has a caravan of gatherers with a few
## guards: it swims to the nearest kelp, cuts it for some months, brings it home and sets out again.
##
## A place keeps food for so many months ([member SiteState.larder]). When a caravan is robbed nothing comes until a new one, paid and manned like all
## their bands, has made the way. A place without food starves: people die every month, the guards of the place grow weak and die too, and nobody who falls
## there is replaced. What a caravan carries is worth little to whoever robs it.

## A place is dying when it has had nothing for this many months; then so many percent of its people die each month.
const DYING_AFTER: int = 2
const DYING: int = 4
## With food for no more months than this a place sends its caravan past any danger.
const DESPERATE: int = 3
## How far from its place a caravan looks for kelp, in tiles, and how near is too near to be worth a caravan.
const FAR: int = 40
const NEAR: int = 3


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var realm: RealmDef = realm_of(content, player)
		if realm == null or realm.fed.is_empty():
			continue
		var manned: Dictionary[int, bool] = {}
		for army: ArmyState in state.armies_of(player.id, true).duplicate():
			if army.band != null and army.band.def_id == realm.caravan and army.attack_target == null:
				manned[army.band.home] = true
				events.append_array(_month(content, state, player, realm, army))
		for site: SiteState in state.sites_of(player.id):
			if not realm.fed.has(site.def_id) or site.emptied:
				continue
			if site.larder == SiteState.NO_LARDER:
				site.larder = realm.larder_start
			_eat(content, state, site)
			if site.larder == 0:
				events.append(GameEvent.make(GameEvent.PLACE_STARVES, {"faction": player.id, "site": site.id, "pos": site.pos.to_dict()}))
			if not manned.has(site.id):
				_raise(content, state, player, realm, site)
	return events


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
	if hungry and site.larder < -DYING_AFTER:
		var map: RegionMap = Population.on(state, site.pos.world)
		if map != null:
			Classes.bury(content, state, Vector2i(site.pos.world, map.region_at(site.pos.cell)), ceili(content.get_site(site.def_id).people * DYING / 100.0))
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == site.owner and army.band == null and not state.players[site.owner].patrols.has(army.id):
			for unit: UnitState in army.units:
				unit.fed = Provision.toward(unit.fed, 0 if hungry else 100, content.regions.food_change)


## A new caravan for [param home], paid whole; none when the treasury does not have enough or nobody is left to go.
static func _raise(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, home: SiteState) -> void:
	var army: ArmyState = Settlers.pay_for(content, state, player, realm.caravan_units, home.pos)
	if army != null:
		army.band = BandState.create(realm.caravan, home.id, BandState.REST)
		army.band.idle = 1


static func _month(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	var home: SiteState = state.get_site(band.home)
	if home == null or home.owner != player.id or home.emptied:
		# Their home fell while they were out: they are refugees now.
		Settlers.become_refugees(content, state, player, realm, army)
		return []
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
					band.goods = realm.load_goods.duplicate()
					_go_home(band, home)
			return []
		BandState.HOME:
			if not army.pos.equals(home.pos):
				band.goal = home.pos.duplicate_pos()
				return Gatherers._walk(content, state, army)
			if not band.goods.is_empty():
				home.larder = mini(maxi(home.larder, 0) + realm.load_months, realm.larder_most)
				band.goods.clear()
			band.errand = BandState.REST
			band.goal = null
			band.idle = 1
			return []
	Settlers.fill_up(content, state, player, realm.caravan_units, army)
	band.idle -= 1
	if band.idle <= 0:
		var kelp: WorldPos = _kelp(content, state, realm, army)
		if kelp != null:
			band.errand = BandState.GATHER
			band.goal = kelp
			band.idle = state.rng.range_int(realm.cutting.x, realm.cutting.y)
			band.lose_way()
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

extends GutTest
## How the Naga guard their land and live in it: warnings ([Heartland]), the alarm ([Alarm]), caravans ([Caravans]), refugees and settlers
## ([Settlers]) and the Queen's journey ([RoyalJourney]).

var core: GameCore
var state: GameState
var naga: PlayerState
var realm: RealmDef
var below: int


func before_each() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	core = GameCore.new_game(TestFixtures.content(), setup)
	state = core.state
	naga = NpcFactions.seat_of(state, "naga")
	realm = core.content.get_faction("naga").realm
	below = state.world_index_of("underwater")
	# Nobody else down here: only what the test puts there.
	for army: ArmyState in state.armies_on(below).duplicate():
		if army.owner != naga.id:
			state.remove_army(army.id)


func _site(kind: String) -> SiteState:
	for site: SiteState in state.sites_of(naga.id):
		if site.def_id == kind:
			return site
	return null


## Those who guard [param site].
func _guard(site: SiteState) -> ArmyState:
	for army: ArmyState in state.armies_at(site.pos):
		if army.band == null and not naga.patrols.has(army.id):
			return army
	return null


func _band(kind: String) -> ArmyState:
	for army: ArmyState in state.armies_of(naga.id, true):
		if army.band != null and army.band.def_id == kind:
			return army
	return null


## A free tile of the heart of the land, [param least] tiles or more from its sites and as near to that as there is one.
func _spot(least: int) -> WorldPos:
	var heart: Array[SiteState] = state.sites_of(naga.id).filter(func(site: SiteState) -> bool: return realm.core.has(site.def_id))
	var best: WorldPos = null
	var best_depth: int = 1 << 20
	var map: WorldMap = state.worlds[below]
	for y: int in map.height:
		for x: int in map.width:
			var pos: WorldPos = WorldPos.at(below, Vector2i(x, y))
			var depth: int = Heartland._depth(realm, heart, pos)
			if depth >= least and depth < best_depth and state.armies_at(pos).is_empty() and state.site_at(pos) == null \
					and core.content.get_terrain(map.terrain_at(pos.cell)).passable and not core.content.get_terrain(map.terrain_at(pos.cell)).conceals:
				best = pos
				best_depth = depth
	return best


func _intruder(at: WorldPos, units: Dictionary[String, int] = {"naga_guard": 1}) -> ArmyState:
	return TestFixtures.add_army(core, 0, at.cell, units, at.world)


func _of(events: Array[GameEvent], type: String) -> Array[GameEvent]:
	return events.filter(func(event: GameEvent) -> bool: return event.type == type)


func _rest() -> void:
	for army: ArmyState in state.armies.values():
		army.rest(core.content)
	state.turn += 1


func test_an_army_in_the_heart_of_the_land_is_warned_and_an_enemy_only_when_it_goes_farther() -> void:
	var army: ArmyState = _intruder(_spot(4))
	var told: Array[GameEvent] = _of(Heartland.month_passed(core.content, state), GameEvent.TRESPASS)
	assert_eq(told.size(), 1)
	assert_eq(DictRead.get_string(told[0].data, "why"), "warned")
	assert_gt(naga.called.size(), 0, "a patrol comes")
	_rest()
	assert_eq(_of(Heartland.month_passed(core.content, state), GameEvent.TRESPASS).size(), 0, "one warning is enough")
	assert_eq(Relations.level(core.content, state, 0, naga.id), Relations.NEUTRAL)
	army.pos = _spot(3)
	told = _of(Heartland.month_passed(core.content, state), GameEvent.TRESPASS)
	assert_eq(DictRead.get_string(told[0].data, "why"), "farther")
	assert_eq(Relations.level(core.content, state, 0, naga.id), Relations.HOSTILE, "an enemy, but not for good")


func test_who_turns_around_is_forgotten_and_friends_may_go_everywhere() -> void:
	var army: ArmyState = _intruder(_spot(4))
	Heartland.month_passed(core.content, state)
	assert_true(naga.warned.has(army.id))
	army.pos = WorldPos.at(0, Vector2i(1, 1))
	Heartland.month_passed(core.content, state)
	assert_true(naga.warned.is_empty())
	Relations.set_level(core.content, state, 0, naga.id, Relations.FRIENDLY)
	army.pos = _spot(1)
	assert_eq(Heartland.month_passed(core.content, state).size(), 0)


func test_nobody_comes_near_the_palace() -> void:
	var palace: SiteState = _site("naga_palace")
	var army: ArmyState = _intruder(_spot(5))
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if state.worlds[below].in_bounds(palace.pos.cell + offset):
			army.pos = WorldPos.at(below, palace.pos.cell + offset)
	var told: Array[GameEvent] = _of(Heartland.month_passed(core.content, state), GameEvent.TRESPASS)
	assert_eq(DictRead.get_string(told[0].data, "why"), "sacred")
	assert_eq(Relations.level(core.content, state, 0, naga.id), Relations.HOSTILE)


func test_the_alarm_brings_them_together_before_they_strike() -> void:
	for army: ArmyState in state.armies_of(naga.id, true).duplicate():
		if army.band != null or naga.patrols.has(army.id):
			state.remove_army(army.id)
	naga.patrols.clear()
	Relations.set_level(core.content, state, 0, naga.id, Relations.HOSTILE)
	var city: SiteState = _site("naga_city")
	var at: WorldPos = _spot(3)
	var foe: ArmyState = _intruder(at, {"naga_guard": 10})
	var groups: Array[ArmyState] = []
	for index: int in 2:
		var group: ArmyState = NpcFactions.raise(core.content, state, naga.id, city.pos, {"naga_guard": 8})
		group.band = BandState.create("naga_city_watch", city.id, BandState.PROWL)
		groups.append(group)
	assert_lt(NpcFactions.power_of(core.content, [groups[0]]), realm.odds * NpcFactions.power_of(core.content, [foe]), "one alone is too weak")
	var struck: Array[int] = []
	for _month: int in 12:
		naga.called.clear()
		Alarm.month_passed(core.content, state, [] as Array[GameEvent])
		for group: ArmyState in groups:
			if group.attack_target != null:
				struck.append(group.id)
		if not struck.is_empty():
			break
		_rest()
	assert_eq(struck.size(), 2, "both in the same month")
	state.remove_army(groups[1].id)
	groups[0].attack_target = null
	_rest()
	naga.called.clear()
	naga.alarms.clear()
	Alarm.month_passed(core.content, state, [] as Array[GameEvent])
	assert_null(groups[0].attack_target, "alone it does not attack")
	assert_true(naga.called.has(groups[0].id))


func test_caravans_feed_the_places_and_without_them_people_starve() -> void:
	var city: SiteState = _site("naga_city")
	var fullest: int = 0
	for _month: int in 40:
		Caravans.month_passed(core.content, state)
		fullest = maxi(fullest, city.larder)
		_rest()
	assert_gt(city.larder, 0)
	assert_gt(fullest, realm.larder_start, "a load came home")
	for army: ArmyState in state.armies_of(naga.id, true).duplicate():
		if army.band != null and army.band.def_id == realm.caravan:
			state.remove_army(army.id)
	naga.resources["gold"] = 0
	city.larder = 1
	var region: RegionMap.Region = Population.region_at(state, city.pos)
	var before: int = region.free["naga"]
	for _month: int in 6:
		Caravans.month_passed(core.content, state)
	assert_true(Caravans.starves(city))
	assert_lt(region.free["naga"], before)
	assert_lt(_guard(city).units[0].fed, 100, "its guards grow weak")
	assert_eq(SiteState.from_dict(city.to_dict()).larder, city.larder)


func test_whoever_robs_a_caravan_gets_what_it_carries() -> void:
	var city: SiteState = _site("naga_city")
	var caravan: ArmyState = NpcFactions.raise(core.content, state, naga.id, _spot(4), {"naga_gatherer": 1})
	caravan.band = BandState.create(realm.caravan, city.id, BandState.HOME)
	caravan.band.goods = {"food": 12}
	var robber: ArmyState = _intruder(_spot(5), {"naga_guard": 12})
	var food: int = state.players[0].resources["food"]
	var events: Array[GameEvent] = ConquestRules.attack(core.content, state, [robber] as Array[ArmyState], caravan.pos.duplicate_pos())
	assert_eq(_of(events, GameEvent.BAND_ROBBED).size(), 1)
	assert_eq(state.players[0].resources["food"], food + 12)


func test_people_flee_a_fallen_place_and_settlers_bring_it_back() -> void:
	var camp: SiteState = null
	for site: SiteState in state.sites_of(naga.id):
		if site.def_id == "naga_outpost" and (camp == null or Gatherers._gap(site.pos, _site("naga_city").pos) < Gatherers._gap(camp.pos, _site("naga_city").pos)):
			camp = site
	var city: SiteState = _site("naga_city")
	for army: ArmyState in state.armies_at(camp.pos).duplicate():
		state.remove_army(army.id)
	var taker: ArmyState = _intruder(camp.pos, {"naga_guard": 3})
	var events: Array[GameEvent] = ConquestRules.enter(core.content, state, taker)
	assert_eq(_of(events, GameEvent.PLACE_FLED).size(), 1)
	assert_true(camp.emptied)
	var folk: int = _band(realm.refugees).band.folk
	var region: RegionMap.Region = Population.region_at(state, city.pos)
	var before: int = region.free["naga"]
	for _month: int in 40:
		if _band(realm.refugees) == null:
			break
		Settlers.month_passed(core.content, state)
		_rest()
	assert_null(_band(realm.refugees))
	assert_eq(region.free["naga"], before + folk, "they live in the city now")
	assert_true(camp.emptied, "nobody settles where the enemy stands")
	state.remove_army(taker.id)
	naga.resources = {"gold": 0, "food": 0, "stone": 0}
	Settlers.month_passed(core.content, state)
	assert_null(_band(realm.settlers), "nothing without the goods")
	naga.resources = {"gold": 1000, "food": 1000, "stone": 1000}
	Settlers.month_passed(core.content, state)
	assert_not_null(_band(realm.settlers))
	assert_lt(naga.resources["stone"], 1000)
	for _month: int in 40:
		if not camp.emptied:
			break
		Settlers.month_passed(core.content, state)
		_rest()
	assert_false(camp.emptied)
	assert_eq(camp.owner, naga.id)
	assert_false(state.armies_at(camp.pos).is_empty(), "the first guards of the new post")


func test_the_queen_goes_to_the_temple_every_two_years_and_comes_home() -> void:
	var palace: SiteState = _site("naga_palace")
	var guard: int = _guard(palace).units.size()
	state.turn = realm.journey_every
	var events: Array[GameEvent] = RoyalJourney.month_passed(core.content, state)
	assert_eq(events[0].type, GameEvent.QUEEN_TRAVELS)
	assert_true(RoyalJourney.guards_away(core.content, state, naga, palace))
	var escort: int = _band(realm.journey).units.size()
	assert_gt(escort * 2, guard, "most go with her")
	assert_eq(Dynasty.month_passed(core.content, state).size(), 0, "she is still the Queen")
	var there: bool = false
	for _month: int in 30:
		var travelling: ArmyState = _band(realm.journey)
		if travelling == null:
			break
		there = there or travelling.pos.equals(_site("temple_of_neptune").pos)
		_rest()
		RoyalJourney.month_passed(core.content, state)
	assert_true(there)
	assert_null(_band(realm.journey))
	assert_eq(_guard(palace).units.size(), guard, "all together again")


func test_all_of_it_is_saved() -> void:
	for _month: int in 5:
		for _seat: int in 2:
			core.submit(EndTurnCommand.create(state.current().id))
	naga.warned[3] = 4
	naga.alarms[5] = 6
	_site("naga_outpost").emptied = true
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	var loaded: GameCore = GameCore.from_save_dict(core.content, parsed)
	assert_eq(loaded.state.checksum(), state.checksum())
	assert_eq(NpcFactions.seat_of(loaded.state, "naga").warned, naga.warned)

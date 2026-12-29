extends GutTest
## How the ancient Deep Ones live ([Horde]): hundreds around every Sunken City, circles around the sane Dreamseers who carry off people, and captives
## who become Deep Ones.

var core: GameCore
var state: GameState
var horde: HordeDef
var deep: PlayerState
var below: int
var city: SiteState


func before_each() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	core = GameCore.new_game(TestFixtures.content(), setup)
	state = core.state
	below = state.world_index_of("underwater")
	deep = NpcFactions.seat_of(state, "deep_ones")
	horde = Horde.of(core.content, deep)
	city = _cities()[0]


func _cities() -> Array[SiteState]:
	return state.sites_of(deep.id).filter(func(site: SiteState) -> bool: return site.def_id == "sunken_city")


func _bands(kind: String) -> Array[ArmyState]:
	return state.armies_of(deep.id, true).filter(func(army: ArmyState) -> bool: return army.band != null and army.band.def_id == kind)


func _all() -> int:
	var count: int = 0
	for army: ArmyState in state.armies_of(deep.id, true):
		count += army.size()
	return count


## Only the Deep Ones are left beneath the sea.
func _alone() -> void:
	for army: ArmyState in state.armies_on(below).duplicate():
		if army.owner != deep.id:
			state.remove_army(army.id)


func _month() -> Array[GameEvent]:
	var events: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, state)
	events.append_array(Horde.month_passed(core.content, state))
	for army: ArmyState in state.armies.values():
		army.rest(core.content)
	state.turn += 1
	return events


func _naga() -> int:
	var count: int = 0
	for region: RegionMap.Region in state.worlds[below].regions.list:
		count += region.free["naga"] if region.free.has("naga") else 0
	return count


func _captives() -> int:
	var count: int = 0
	for army: ArmyState in state.armies_of(deep.id, true):
		count += Horde.count(army.band.captives) if army.band != null else 0
	for site: SiteState in _cities():
		count += Horde.count(site.captives)
	return count


## The region where most Naga live.
func _richest() -> int:
	var map: RegionMap = state.worlds[below].regions
	var best: int = 0
	for index: int in map.list.size():
		if Horde._takeable(map.list[index]) > Horde._takeable(map.list[best]):
			best = index
	return best


## A circle that stands in region [param region] and takes people there.
func _taking(region: int) -> ArmyState:
	var circle: ArmyState = _bands(horde.circle)[0]
	var map: RegionMap = state.worlds[below].regions
	for tile: int in map.tiles_of(region):
		var pos: WorldPos = WorldPos.at(below, Vector2i(tile % map.width, floori(tile / float(map.width))))
		if state.site_at(pos) == null and state.armies_at(pos).is_empty() and Bands._costs(core.content, circle)[state.worlds[below].terrain_at(pos.cell)] > 0:
			circle.pos = pos
	circle.band.errand = BandState.PROWL
	circle.band.region = region
	circle.band.goal = null
	circle.band.idle = 4
	return circle


func test_hundreds_live_around_every_city() -> void:
	assert_gt(_cities().size(), 0)
	for home: SiteState in _cities():
		var count: int = 0
		var circles: int = 0
		for army: ArmyState in state.armies_of(deep.id, true):
			if army.pos.equals(home.pos) or (army.band != null and army.band.home == home.id):
				count += army.size()
			if army.band != null and army.band.home == home.id and army.band.def_id == horde.circle:
				circles += 1
				assert_eq(army.face(), horde.seer, "a Dreamseer leads them")
				assert_eq(army.count_of(horde.seer), 1)
				assert_between(army.size(), 2, horde.circle_size.y)
		assert_between(count, horde.people.x, horde.people.y)
		assert_between(circles, horde.circles.x, horde.circles.y)
		assert_gt(Horde._guard(state, deep, home).size(), 60)
	for army: ArmyState in _bands(horde.lost):
		assert_true(horde.ground.has(state.worlds[below].terrain_at(army.pos.cell)), "they start in the ruins")


func test_nobody_is_born_or_bought() -> void:
	_alone()
	deep.resources["gold"] = 100000
	for tile: RegionMap.Region in state.worlds[below].regions.list:
		tile.free.clear()
	var before: int = _all()
	Horde._guard(state, deep, city).units.resize(20)
	var after: int = _all()
	assert_lt(after, before)
	for _step: int in 12:
		NpcFactions.month_passed(core.content, state)
		_month()
	assert_eq(_all(), after)


func test_captives_in_the_city_become_deep_ones_bit_by_bit() -> void:
	_alone()
	var guard: ArmyState = Horde._guard(state, deep, city)
	var before: int = guard.size()
	city.captives["naga"] = 30
	Horde._change(core.content, state, deep, horde, city, GameRng.from_seed(1))
	assert_eq([city.captives["naga"], guard.size() - before], [27, 3])
	for step: int in 40:
		Horde._change(core.content, state, deep, horde, city, GameRng.from_seed(step))
	assert_true(city.captives.is_empty())
	assert_eq(guard.size(), before + 30)
	assert_eq(guard.count_of(horde.seer), 1, "no new Dreamseer")


func test_from_a_crowded_city_a_pack_wanders_off() -> void:
	var guard: ArmyState = Horde._guard(state, deep, city)
	guard.join(core.content.get_unit("deep_one_ravager"), state.new_ids(200), 200)
	var before: int = _all()
	var packs: int = _bands(horde.lost).size()
	city.captives["naga"] = 1
	Horde._change(core.content, state, deep, horde, city, GameRng.from_seed(3))
	assert_eq(_bands(horde.lost).size(), packs + 1)
	assert_eq(_all(), before + 1)
	assert_eq(guard.commander().def_id, horde.seer, "who leads the guard stays")


func test_a_circle_takes_some_of_the_people_and_others_flee() -> void:
	var region: int = _richest()
	var circle: ArmyState = _taking(region)
	var map: RegionMap = state.worlds[below].regions
	var there: int = map.list[region].free["naga"]
	var all: int = _naga()
	var events: Array[GameEvent] = Horde._take(core.content, state, deep, horde, circle, map)
	var taken: int = circle.band.captives["naga"]
	assert_between(taken, ceili(circle.size() * horde.take_least / 100.0), circle.size())
	assert_eq(events[0].type, GameEvent.PEOPLE_TAKEN)
	assert_eq([events[0].data["count"], map.list[region].free["naga"]], [taken, there - taken - DictRead.get_int(events[0].data, "fled")])
	assert_gt(DictRead.get_int(events[0].data, "fled"), 0, "they have no control there")
	assert_eq(_naga(), all - taken, "who fled lives elsewhere now")
	circle.band.captives["naga"] = circle.size()
	assert_eq(DictRead.get_int(Horde._take(core.content, state, deep, horde, circle, map)[0].data, "count"), 0, "one for each warrior, no more")


func test_with_more_control_more_are_taken_and_fewer_flee() -> void:
	var region: int = _richest()
	var circle: ArmyState = _taking(region)
	var map: RegionMap = state.worlds[below].regions
	map.list[region].free["naga"] = 300
	var strong: PackedByteArray = PackedByteArray()
	strong.resize(map.tiles.size())
	strong.fill(100)
	for player: PlayerState in state.players:
		var none: PackedByteArray = PackedByteArray()
		none.resize(map.tiles.size())
		map.set_strength(player.id, strong if player.id == deep.id else none)
	assert_eq(RegionControl.control_of(core.content, state, deep.id, below, region), 100)
	var events: Array[GameEvent] = Horde._take(core.content, state, deep, horde, circle, map)
	assert_eq(DictRead.get_int(events[0].data, "count"), mini(floori((300 - NpcFactions.KEPT) * horde.take_percent / 100.0), circle.size()))
	assert_eq(DictRead.get_int(events[0].data, "fled"), 0)


func test_one_circle_of_a_city_at_a_time_goes_and_comes_home_with_captives() -> void:
	_alone()
	var people: int = _naga()
	var grown: int = _all()
	for circle: ArmyState in _bands(horde.circle):
		circle.band.idle = 1
	var most: Dictionary[int, int] = {}
	var brought: bool = false
	var eaten: int = 0
	for _step: int in 70:
		for event: GameEvent in _month():
			eaten += DictRead.get_int(event.data, "count") if event.type == GameEvent.PEOPLE_EATEN else 0
		var away: Dictionary[int, int] = {}
		for circle: ArmyState in _bands(horde.circle):
			if circle.band.errand != BandState.REST:
				away[circle.band.home] = (away[circle.band.home] if away.has(circle.band.home) else 0) + 1
		for home: int in away:
			most[home] = maxi(most[home] if most.has(home) else 0, away[home])
		brought = brought or _cities().any(func(site: SiteState) -> bool: return not site.captives.is_empty())
	assert_true(brought)
	assert_false(most.is_empty())
	for home: int in most:
		assert_eq(most[home], 1)
	assert_gt(_all(), grown)
	assert_gt(eaten, 0, "they eat where they are")
	assert_eq(_naga() + _captives() + _all() - grown + eaten, people, "nobody else is lost and nobody comes from nowhere")


func test_whoever_beats_them_sets_the_captives_free() -> void:
	_alone()
	var circle: ArmyState = _taking(_richest())
	circle.band.captives["naga"] = 12
	var people: int = _naga()
	var beside: Vector2i = circle.pos.cell
	for step: Vector2i in Pathfinder.STRAIGHT + Pathfinder.DIAGONAL:
		if state.worlds[below].in_bounds(circle.pos.cell + step) and state.site_at(WorldPos.at(below, circle.pos.cell + step)) == null:
			beside = circle.pos.cell + step
	var heroes: ArmyState = TestFixtures.add_army(core, 0, beside, {"captain": 1, "abyssal_behemoth": 60}, below)
	var events: Array[GameEvent] = ConquestRules.attack(core.content, state, [heroes], circle.pos)
	assert_null(state.get_army(circle.id))
	var freed: Array[GameEvent] = events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.CAPTIVES_FREED)
	assert_eq(freed.size(), 1)
	assert_eq([freed[0].data["player"], freed[0].data["freed"]], [0, {"naga": 12} as Dictionary[String, int]])
	assert_eq(_naga(), people + 12)


func test_whoever_takes_the_city_sets_those_there_free() -> void:
	_alone()
	city.captives["naga"] = 9
	for army: ArmyState in state.armies_at(city.pos).duplicate():
		state.remove_army(army.id)
	var people: int = _naga()
	var heroes: ArmyState = TestFixtures.add_army(core, 0, city.pos.cell, {"captain": 1}, below)
	var events: Array[GameEvent] = ConquestRules.enter(core.content, state, heroes)
	assert_eq(city.owner, 0)
	assert_true(events.any(func(event: GameEvent) -> bool: return event.type == GameEvent.CAPTIVES_FREED))
	assert_true(city.captives.is_empty())
	assert_eq(_naga(), people + 9)


func test_without_its_dreamseer_a_circle_is_lost() -> void:
	_alone()
	for circle: ArmyState in _bands(horde.circle):
		circle.units = circle.units.filter(func(unit: UnitState) -> bool: return unit.def_id != horde.seer)
		circle.band.idle = 1
	_month()
	assert_eq(_bands(horde.circle).size(), 0)
	var people: int = _naga()
	for _step: int in 40:
		_month()
	assert_eq(_naga(), people, "and nobody is taken any more")


func test_the_lost_hunt_what_is_not_stronger() -> void:
	_alone()
	var pack: ArmyState = _bands(horde.lost)[0]
	for other: ArmyState in _bands(horde.lost).slice(1):
		state.remove_army(other.id)
	var beside: WorldPos = Horde._free_ground(core.content, state, GameRng.from_seed(3), pack.pos, 2, horde.ground, Bands._costs(core.content, pack))
	var strong: ArmyState = TestFixtures.add_army(core, 0, beside.cell, {"captain": 1, "abyssal_behemoth": 60}, below)
	assert_true(Horde._strike(core.content, state, pack, horde.prey_kinds(false)).is_empty())
	assert_null(pack.attack_target)
	strong.units = strong.units.slice(0, 1)
	Horde._strike(core.content, state, pack, horde.prey_kinds(false))
	assert_not_null(pack.attack_target)


func test_of_those_who_fall_against_them_some_are_dragged_off() -> void:
	var naga: PlayerState = NpcFactions.seat_of(state, "naga")
	var pack: ArmyState = _bands(horde.lost)[0]
	var beaten: ArmyState = TestFixtures.add_army(core, naga.id, pack.pos.cell + Vector2i.RIGHT, {"naga_gatherer": 8}, below)
	var dead: Array[int] = []
	for unit: UnitState in beaten.units:
		dead.append(unit.id)
	Horde.after_battle(core.content, state, [pack], [beaten], dead)
	assert_eq(pack.band.captives, {"naga": floori(8 * horde.catches / 100.0)} as Dictionary[String, int])
	pack.band.captives.clear()
	var militia: ArmyState = TestFixtures.add_army(core, 0, pack.pos.cell + Vector2i.LEFT, {"militia": 8}, below)
	dead.clear()
	for unit: UnitState in militia.units:
		dead.append(unit.id)
	Horde.after_battle(core.content, state, [pack], [militia], dead)
	assert_true(pack.band.captives.is_empty(), "no humans live in this sea")


func test_a_pack_goes_far_to_hunt_and_comes_back() -> void:
	_alone()
	var pack: ArmyState = _bands(horde.lost)[0]
	assert_true(Horde._go_hunting(core.content, state, horde, pack, GameRng.from_seed(4)))
	assert_eq(pack.band.errand, BandState.PROWL)
	assert_true(horde.hunt_ground.has(state.worlds[below].terrain_at(pack.band.goal.cell)))
	assert_lte(Bands._gap(pack.band.goal, pack.pos), horde.hunt_reach)
	var there: bool = false
	var back: bool = false
	for _step: int in 80:
		_month()
		there = there or horde.hunt_ground.has(state.worlds[below].terrain_at(pack.pos.cell))
		# It may set out again later.
		back = back or (there and pack.band.errand != BandState.PROWL)
	assert_true(there)
	assert_true(back, "and home again")


func test_captives_are_saved() -> void:
	city.captives["naga"] = 7
	var circle: ArmyState = _taking(_richest())
	circle.band.captives["naga"] = 5
	var saved: Dictionary = DictRead.parse_json(JSON.stringify(core.to_save_dict()))
	var again: GameState = GameCore.from_save_dict(core.content, saved).state
	assert_eq(again.checksum(), state.checksum())
	assert_eq(again.sites[city.id].captives, city.captives)
	assert_eq([again.armies[circle.id].band.captives, again.armies[circle.id].band.region], [circle.band.captives, circle.band.region])


func test_months_beneath_the_sea_do_not_harm_them() -> void:
	_alone()
	var before: int = _all()
	for _step: int in 3:
		core.submit(EndTurnCommand.create(state.current().id))
		core.submit(EndTurnCommand.create(state.current().id))
	assert_gte(_all(), before)
	for army: ArmyState in _bands(horde.lost):
		for unit: UnitState in army.units:
			assert_eq([unit.hungry, unit.madness, unit.under], [0, 0, 0])

extends GutTest
## The Naga learn from what is done to them: bigger caravans, hunters beneath the sea, warriors on the land ([Caravans], [Vengeance]), and what the
## land does to them ([Perils]).

var core: GameCore
var state: GameState
var content: ContentDB
var naga: PlayerState
var realm: RealmDef
var rules: VengeanceDef
var below: int


func before_each() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	core = GameCore.new_game(TestFixtures.content(), setup)
	state = core.state
	content = core.content
	naga = NpcFactions.seat_of(state, "naga")
	realm = content.get_faction("naga").realm
	rules = realm.vengeance
	below = state.world_index_of("underwater")


func _bands(kind: String) -> Array[ArmyState]:
	return state.armies_of(naga.id, true).filter(func(army: ArmyState) -> bool: return army.band != null and army.band.def_id == kind)


func _site(kind: String) -> SiteState:
	return state.sites_on(below).filter(func(site: SiteState) -> bool: return site.def_id == kind)[0]


func _hostile() -> void:
	Relations.set_level(content, state, 0, naga.id, Relations.IRREDEEMABLE)


func _anger(points: int, at: WorldPos) -> void:
	_hostile()
	naga.wrongs[0] = points
	naga.wronged_when[0] = state.turn
	naga.wronged_at[0] = at.duplicate_pos()


func _free_beside(pos: WorldPos) -> WorldPos:
	for ring: int in range(1, 9):
		for y: int in range(-ring, ring + 1):
			for x: int in range(-ring, ring + 1):
				var at: WorldPos = WorldPos.at(pos.world, pos.cell + Vector2i(x, y))
				var map: WorldMap = state.worlds[pos.world]
				if map.in_bounds(at.cell) and content.get_terrain(map.terrain_at(at.cell)).passable and state.site_at(at) == null and state.armies_at(at).is_empty():
					return at
	return null


# --- Caravans ---

func test_a_missing_caravan_is_waited_for_and_then_the_next_is_bigger() -> void:
	var city: SiteState = _site("naga_city")
	for _month: int in 3:
		Caravans.month_passed(content, state)
		state.turn += 1
	assert_gt(city.due, state.turn, "it is out, and expected back")
	for army: ArmyState in _bands(realm.caravan):
		if army.band.home == city.id:
			state.remove_army(army.id)
	city.larder = 15
	Caravans.month_passed(content, state)
	assert_false(_bands(realm.caravan).any(func(army: ArmyState) -> bool: return army.band.home == city.id), "it may still come back")
	assert_eq(naga.caravan_step, 0)
	state.turn = city.due
	naga.resources["gold"] = 1000
	naga.resources["food"] = 1000
	Caravans.month_passed(content, state)
	assert_eq(naga.caravan_step, 1)
	var next: ArmyState = _bands(realm.caravan).filter(func(army: ArmyState) -> bool: return army.band.home == city.id)[0]
	assert_eq(next.count_of("naga_guard"), realm.caravan_units["naga_guard"] + 3)
	assert_gt(next.size(), 10)
	state.turn = naga.caravan_lost + realm.caravan_calm
	Caravans.month_passed(content, state)
	assert_eq(naga.caravan_step, 0, "after a long time without a loss they are as before")


func test_a_hungry_place_does_not_wait() -> void:
	var city: SiteState = _site("naga_city")
	naga.resources["gold"] = 1000
	naga.resources["food"] = 1000
	city.larder = 4
	city.due = state.turn + 10
	Caravans.month_passed(content, state)
	assert_true(_bands(realm.caravan).any(func(army: ArmyState) -> bool: return army.band.home == city.id))


# --- Wrongs ---

func test_they_remember_who_attacks_their_caravans_but_not_who_defends_himself() -> void:
	var caravan: ArmyState = NpcFactions.raise(content, state, naga.id, _free_beside(_site("naga_city").pos), realm.caravan_units)
	caravan.band = BandState.create(realm.caravan, _site("naga_city").id, BandState.GATHER)
	Vengeance.wronged(content, state, 0, naga.id, caravan.pos, caravan)
	assert_eq(naga.wrongs[0], rules.caravan)
	caravan.band = BandState.create(rules.hunters.band, _site("naga_city").id, BandState.PROWL)
	Vengeance.wronged(content, state, 0, naga.id, caravan.pos, caravan)
	assert_eq(naga.wrongs[0], rules.caravan, "hunters are no wrong")
	Vengeance.wronged(content, state, 0, naga.id, caravan.pos)
	assert_eq(naga.wrongs[0], rules.caravan + rules.site)
	Vengeance.wronged(content, state, naga.id, 0, caravan.pos)
	assert_eq(state.players[0].wrongs.size(), 0)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	var again: PlayerState = NpcFactions.seat_of(GameCore.from_save_dict(content, parsed).state, "naga")
	assert_eq(again.wrongs, naga.wrongs)
	assert_true(again.wronged_at[0].equals(caravan.pos))


func test_they_forget_only_when_left_in_peace() -> void:
	_anger(15, _site("naga_city").pos)
	Vengeance.month_passed(content, state)
	assert_eq(naga.wrongs[0], 15)
	state.turn += rules.peace + 1
	Vengeance.month_passed(content, state)
	assert_eq(naga.wrongs[0], 15 - rules.fade)


# --- Hunters ---

func test_hunters_are_called_from_the_outposts_first() -> void:
	var outpost: SiteState = _site("naga_outpost")
	var guards: int = 0
	for army: ArmyState in state.armies_at(outpost.pos):
		guards += army.size() if army.band == null else 0
	naga.resources["gold"] = 1000
	naga.resources["food"] = 1000
	_anger(rules.hunt_from, outpost.pos)
	var events: Array[GameEvent] = Vengeance.month_passed(content, state)
	assert_eq(_bands(rules.hunters.band).size(), 1)
	assert_true(events.any(func(event: GameEvent) -> bool: return event.type == GameEvent.VENGEANCE and event.data["what"] == "hunters"))
	var left: int = 0
	for army: ArmyState in state.armies_at(outpost.pos):
		left += army.size() if army.band == null else 0
	assert_lt(left, guards)
	assert_gte(left, rules.recall_keep)
	Vengeance.month_passed(content, state)
	assert_eq(_bands(rules.hunters.band).size(), 1, "one band at a time")


func test_without_gold_and_food_a_band_is_called_back_from_the_sunken_cities() -> void:
	for site: SiteState in state.sites_of(naga.id).filter(func(each: SiteState) -> bool: return each.def_id == "naga_outpost"):
		site.owner = GameState.NOBODY
	naga.resources["gold"] = 0
	naga.resources["food"] = 0
	_anger(rules.hunt_from, _site("naga_city").pos)
	Vengeance.month_passed(content, state)
	assert_eq(_bands(rules.hunters.band).size(), 0, "nobody to call and nothing to pay with")
	var raiders: ArmyState = NpcFactions.raise(content, state, naga.id, _free_beside(_site("sunken_city").pos), {"naga_spearmaster": 1, "naga_guard": 8, "naga_bladedancer": 6})
	raiders.band = BandState.create("naga_raiders", _site("naga_palace").id, BandState.PROWL)
	Vengeance.month_passed(content, state)
	assert_eq(raiders.band.def_id, rules.hunters.band)
	assert_eq(raiders.band.grudge, 0)


func test_hunters_attack_the_one_who_did_it_and_go_home_beaten() -> void:
	_anger(rules.hunt_from, _site("naga_city").pos)
	var hunters: ArmyState = NpcFactions.raise(content, state, naga.id, _free_beside(_site("naga_city").pos), rules.hunters.units)
	hunters.band = BandState.create(rules.hunters.band, _site("naga_city").id, BandState.PROWL)
	hunters.band.grudge = 0
	hunters.band.folk = hunters.size()
	hunters.band.idle = 8
	var foe: ArmyState = TestFixtures.add_army(core, 0, _free_beside(hunters.pos).cell, {"deep_one_ravager": 3}, below)
	Vengeance._hunt(content, state, naga, rules, hunters)
	assert_true(hunters.attack_target != null and hunters.attack_target.equals(foe.pos))
	hunters.attack_target = null
	state.remove_army(foe.id)
	hunters.units = hunters.units.slice(0, 5)
	Vengeance._hunt(content, state, naga, rules, hunters)
	assert_eq(hunters.band.errand, BandState.HOME)


# --- On land ---

## A tile of the sea above and ground beneath it, with free land beside it above.
func _beach() -> WorldPos:
	var map: WorldMap = state.worlds[0]
	var sea: SeaDef = Depths.sea_of(content, state, below)
	for y: int in range(1, map.height - 1):
		for x: int in range(1, map.width - 1):
			var at: WorldPos = WorldPos.at(below, Vector2i(x, y))
			if not sea.is_sea(map.terrain_at(at.cell)) or not content.get_terrain(state.worlds[below].terrain_at(at.cell)).passable \
					or not state.armies_at(at).is_empty() or state.site_at(at) != null or not state.armies_at(WorldPos.at(0, at.cell)).is_empty():
				continue
			for step: Vector2i in Pathfinder.STRAIGHT:
				var land: WorldPos = WorldPos.at(0, at.cell + step)
				if content.get_terrain(map.terrain_at(land.cell)).passable and state.site_at(land) == null and state.armies_at(land).is_empty():
					return at
	return null


func _land_beside(beach: WorldPos) -> WorldPos:
	for step: Vector2i in Pathfinder.STRAIGHT:
		var land: WorldPos = WorldPos.at(0, beach.cell + step)
		if content.get_terrain(state.worlds[0].terrain_at(land.cell)).passable and state.site_at(land) == null and state.armies_at(land).is_empty():
			return land
	return null


func test_naga_can_come_ashore_but_the_land_dries_them_out() -> void:
	var beach: WorldPos = _beach()
	var guards: ArmyState = TestFixtures.add_army(core, 0, beach.cell, {"naga_spearmaster": 1, "naga_guard": 6}, below)
	guards.rest(content)
	assert_eq(Depths.refusal(content, state, guards), "")
	var fish: ArmyState = TestFixtures.add_army(core, 0, beach.cell, {"siren": 1}, below)
	fish.rest(content)
	assert_ne(Depths.refusal(content, state, fish), "", "those who only live in the sea cannot")
	guards.pos = WorldPos.at(0, beach.cell)
	assert_false(Perils.dries(content, state, guards), "in the sea they are at home")
	guards.pos = _land_beside(beach)
	assert_true(Perils.dries(content, state, guards))
	var health: int = 0
	for unit: UnitState in guards.units:
		health += unit.hp
	var events: Array[GameEvent] = []
	for month: int in 10:
		state.turn += 1
		Perils._dry_out(content, state, guards, events)
	var now: int = 0
	for unit: UnitState in guards.units:
		now += unit.hp
	assert_between(roundi(now * 100.0 / health), 66, 74, "three percent a month")
	Economy.heal_units(content, state)
	var healed: int = 0
	for unit: UnitState in guards.units:
		healed += unit.hp
	assert_eq(healed, now, "nor do they heal there")


func test_warriors_come_ashore_plunder_and_flee_from_the_land() -> void:
	var beach: WorldPos = _beach()
	_anger(rules.land_from, beach)
	var village: SiteState = TestFixtures.add_site(core, "farm", _land_beside(beach).cell, 0, 0)
	var warriors: ArmyState = NpcFactions.raise(content, state, naga.id, beach, rules.raiders.units)
	warriors.rest(content)
	warriors.band = BandState.create(rules.raiders.band, _site("naga_city").id, BandState.RAID)
	warriors.band.grudge = 0
	warriors.band.folk = warriors.size()
	warriors.band.idle = 6
	warriors.band.mark = village.id
	warriors.band.goal = beach.duplicate_pos()
	state.players[0].resources["gold"] = 500
	var told: PackedStringArray = PackedStringArray()
	for _month: int in 3:
		for event: GameEvent in Vengeance._raid(content, state, naga, rules, warriors):
			told.append(DictRead.get_string(event.data, "what", event.type))
		warriors.rest(content)
	assert_has(told, "ashore")
	assert_has(told, GameEvent.SITE_RAIDED)
	assert_eq(village.owner, 0, "they keep nothing")
	assert_lt(state.players[0].resources["gold"], 500)
	assert_true(warriors.band.known.has(village.id), "once is enough")
	for unit: UnitState in warriors.units:
		unit.hp = maxi(floori(content.get_unit(unit.def_id).hp * 0.4), 1)
	warriors.band.errand = BandState.PROWL
	warriors.pos = _land_beside(beach) if _land_beside(beach) != null else warriors.pos
	Vengeance._raid(content, state, naga, rules, warriors)
	assert_eq(warriors.band.errand, BandState.HOME, "the land has hurt them too much")


func test_they_do_not_come_for_a_little() -> void:
	_anger(rules.land_from - 1, _site("naga_city").pos)
	naga.resources["gold"] = 5000
	Vengeance.month_passed(content, state)
	assert_eq(_bands(rules.raiders.band).size(), 0)
	assert_eq(_bands(rules.hunters.band).size(), 1)

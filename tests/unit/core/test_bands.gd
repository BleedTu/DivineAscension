extends GutTest
## Independents that move over the map ([Bands]) and the camps they come from ([Independents], data/bands.json,
## data/site_traits.json).

const CAMP: Vector2i = Vector2i(1, 1)

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["pppppppppppp", "pppppppppppp", "pppppppppppp", "pppppppppppp",
		"pppppppppppp", "pppppppppppp", "pppppppppppp", "pppppppppppp"]))
	core.state.roaming = true
	core.state.armies.clear()
	# Only what a test puts there: no animals.
	core.state.wildlife_rest[0] = 100000
	for player: PlayerState in core.state.players:
		player.resources["gold"] = 1000
		player.resources["food"] = 1000


func _band(kind: String, cell: Vector2i, units: Dictionary[String, int], errand: String, home: int = -1) -> ArmyState:
	var army: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, cell, units)
	army.band = BandState.create(kind, home, errand)
	army.rest(core.content)
	return army


## A month of the independents: battles, then their moves.
func _month() -> Array[GameEvent]:
	var events: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, core.state)
	events.append_array(Bands.month_passed(core.content, core.state))
	for army: ArmyState in core.state.armies.values():
		army.rest(core.content)
	return events


func _count(events: Array[GameEvent], type: String) -> int:
	return events.filter(func(event: GameEvent) -> bool: return event.type == type).size()


func test_sites_have_traits_that_say_who_gathers_there() -> void:
	for site_id: String in ["lair", "bandit_camp", "outlaw_hold", "ant_nest", "crawler_nest"]:
		var def: SiteDef = core.content.get_site(site_id)
		assert_true(def.is_camp(), site_id)
		assert_false(core.content.site_traits[def.traits[0]].description.is_empty(), site_id)
	assert_eq(core.content.get_site("bandit_camp").band, "bandits")
	assert_eq(core.content.get_site("lair").band, "monsters")
	assert_eq(core.content.get_site("ant_nest").band, "ants")
	assert_false(core.content.get_site("soul_pit").is_camp(), "Hell's pits are cleared for good")


func test_a_held_camp_comes_back_only_without_troops() -> void:
	var camp: SiteState = TestFixtures.add_site(core, "bandit_camp", CAMP, 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, CAMP, {"dawn_herald": 1})
	for _month_passes: int in 12:
		Independents.grow_lairs(core.content, core.state)
	assert_eq(camp.owner, 0, "troops keep it")
	assert_eq(core.state.armies_at(camp.pos).size(), 1)
	army.leader_id = 0
	Independents.grow_lairs(core.content, core.state)
	assert_eq(camp.owner, 0, "a garrison without a commander does too")
	core.state.remove_army(army.id)
	var events: Array[GameEvent] = []
	for _month_passes: int in Independents.RETURN_MONTHS:
		assert_eq(camp.owner, 0)
		events.append_array(Independents.grow_lairs(core.content, core.state))
	assert_eq(camp.owner, GameState.NOBODY, "left empty, it is theirs again")
	assert_eq(_count(events, GameEvent.CAMP_RETURNED), 1)
	assert_not_null(Bands.guard_of(core.state, camp))


func test_a_camp_pays_its_bounty_once() -> void:
	var camp: SiteState = TestFixtures.add_site(core, "bandit_camp", CAMP)
	camp.looted = true
	var army: ArmyState = TestFixtures.add_army(core, 0, CAMP, {"dawn_herald": 1})
	ConquestRules.enter(core.content, core.state, army)
	assert_eq(core.state.players[0].resources["gold"], 1000 + core.content.get_site("bandit_camp").bounty["gold"])
	assert_eq(camp.owner, 0)
	Bands.come_back(camp, "bandits")
	ConquestRules.enter(core.content, core.state, army)
	assert_eq(camp.owner, 0)
	assert_eq(core.state.players[0].resources["gold"], 1000 + core.content.get_site("bandit_camp").bounty["gold"], "not again")


func test_a_ritual_destroys_a_held_camp_for_good() -> void:
	var camp: SiteState = TestFixtures.add_site(core, "bandit_camp", CAMP)
	var army: ArmyState = TestFixtures.add_army(core, 0, CAMP, {"dawn_herald": 1})
	army.rest(core.content)
	var raze: CastRitualCommand = CastRitualCommand.create(0, army.id, "raze_camp")
	assert_false(raze.validate(core.content, core.state).ok, "not while it is the bandits'")
	camp.owner = 0
	army.ap -= 1
	army.acts -= 1
	assert_false(raze.validate(core.content, core.state).ok, "it takes a whole month")
	army.rest(core.content)
	var result: CommandResult = core.submit(raze)
	assert_true(result.ok, result.reason)
	assert_null(core.state.site_at(WorldPos.at(0, CAMP)), "the tile is free")
	assert_eq(core.state.players[0].resources["gold"], 1000 - core.content.get_ritual("raze_camp").cost["gold"])
	assert_eq(army.points_left(), 0)
	TestFixtures.add_site(core, "village", CAMP, 0)
	army.rest(core.content)
	assert_false(raze.validate(core.content, core.state).ok, "only camps")


func test_bandits_leave_a_full_camp_raid_and_come_home() -> void:
	var camp: SiteState = TestFixtures.add_site(core, "bandit_camp", CAMP)
	TestFixtures.add_site(core, "village", Vector2i(8, 5), 0)
	var guard: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, CAMP, {"bandit": 12})
	var raids: int = 0
	var out: bool = false
	for _month_passes: int in 60:
		for event: GameEvent in _month():
			if event.type == GameEvent.SITE_RAIDED:
				raids += 1
				assert_eq(DictRead.get_int(event.data, "owner"), 0)
				assert_gt(DictRead.get_int(DictRead.get_dict(event.data, "taken"), "gold"), 0)
				assert_false(DictRead.get_bool(event.data, "lost"), "bandits only plunder")
		out = out or guard.units.size() < 12
	assert_true(out, "some left")
	assert_gt(raids, 0)
	assert_lt(core.state.players[0].resources["gold"], 1000)
	var living: int = 0
	for army: ArmyState in core.state.armies.values():
		living += army.units.size()
	assert_eq(living, 12, "nobody is lost or made up on the way")
	assert_eq(camp.owner, GameState.NOBODY)


func test_bandits_prefer_gold_and_monsters_food_and_large_places() -> void:
	var bandits: BandDef = core.content.bands["bandits"]
	var monsters: BandDef = core.content.bands["monsters"]
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(3, 3), 0)
	var town: SiteState = TestFixtures.add_site(core, "town", Vector2i(5, 3), 0)
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(7, 3), 0)
	var quarry: SiteState = TestFixtures.add_site(core, "quarry", Vector2i(9, 3), 0)
	assert_gt(Bands.worth_of(core.content, town, bandits), Bands.worth_of(core.content, village, bandits))
	assert_gt(Bands.worth_of(core.content, village, bandits), Bands.worth_of(core.content, farm, bandits))
	assert_gt(Bands.worth_of(core.content, farm, monsters), Bands.worth_of(core.content, village, monsters))
	assert_gt(Bands.worth_of(core.content, town, monsters), 0)
	assert_eq(Bands.worth_of(core.content, quarry, monsters), 0)


func test_a_way_that_crosses_itself_leads_on() -> void:
	TestFixtures.add_site(core, "village", Vector2i(6, 2), 0)
	var band: ArmyState = _band("bandits", Vector2i(2, 2), {"bandit": 6}, BandState.RAID)
	band.band.goal = WorldPos.at(0, Vector2i(6, 2))
	band.band.route.assign([Vector2i(2, 2), Vector2i(1, 2), Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2)])
	band.band.at = 3
	var raids: int = 0
	for _step: int in 60:
		var before: int = band.band.at
		raids += _count(_month(), GameEvent.SITE_RAIDED)
		if raids > 0:
			break
		if band.band.route.size() == 8:
			assert_gte(band.band.at, before, "never back to the start of the loop")
	assert_eq(raids, 1, "it got there")


func test_raiders_keep_away_from_strong_defenders_and_attack_weak_ones() -> void:
	TestFixtures.add_site(core, "village", Vector2i(3, 1), 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(3, 1), {"dawn_herald": 1, "dawn_spearman": 40})
	var band: ArmyState = _band("monsters", CAMP, {"wolf": 5}, BandState.RAID)
	for _month_passes: int in 10:
		assert_eq(_count(_month(), GameEvent.ATTACK_ORDERED), 0, "too strong")
	assert_not_null(core.state.get_army(band.id))
	army.units = army.units.slice(0, 1)
	band.units.append_array(TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(11, 7), {"brute": 6}).units)
	var ordered: int = 0
	for _month_passes: int in 40:
		ordered += _count(_month(), GameEvent.ATTACK_ORDERED)
	assert_gt(ordered, 0)


func test_ants_drive_out_whoever_is_near_their_nest() -> void:
	var nest: SiteState = TestFixtures.add_site(core, "ant_nest", CAMP)
	var near: SiteState = TestFixtures.add_site(core, "village", Vector2i(4, 1), 0)
	var far: SiteState = TestFixtures.add_site(core, "village", Vector2i(11, 7), 0)
	TestFixtures.add_army(core, GameState.NEUTRAL, CAMP, {"cave_crawler": 8})
	for _month_passes: int in 25:
		_month()
	assert_eq(near.owner, GameState.NOBODY)
	assert_eq(far.owner, 0, "out of their ground")
	assert_eq(nest.owner, GameState.NOBODY)


func test_a_citadel_is_raided_but_never_lost() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(3, 1), 0)
	var nest: SiteState = TestFixtures.add_site(core, "ant_nest", CAMP)
	var ants: ArmyState = _band("ants", Vector2i(3, 1), {"cave_crawler": 8}, BandState.RAID, nest.id)
	ants.band.goal = citadel.pos.duplicate_pos()
	var events: Array[GameEvent] = Bands.arrive(core.content, core.state, ants)
	assert_eq(_count(events, GameEvent.SITE_RAIDED), 1)
	assert_eq(citadel.owner, 0)
	assert_eq(ants.band.errand, BandState.HOME)


func test_a_queen_founds_a_new_nest_and_is_gone() -> void:
	var nest: SiteState = TestFixtures.add_site(core, "ant_nest", CAMP)
	var court: ArmyState = _band("ants", CAMP, {"ant_queen": 1, "cave_crawler": 7}, BandState.QUEEN, nest.id)
	var founded: int = 0
	for _month_passes: int in 10:
		if founded == 0:
			founded += _count(_month(), GameEvent.CAMP_FOUNDED)
	assert_eq(founded, 1)
	assert_eq(core.state.sites.size(), 2)
	for site: SiteState in core.state.sites.values():
		if site != nest:
			var gap: Vector2i = (site.pos.cell - CAMP).abs()
			assert_between(maxi(gap.x, gap.y), 3, 5)
			assert_eq(site.def_id, "ant_nest")
			assert_true(court.pos.equals(site.pos))
	assert_null(court.band, "her guard stays")
	assert_eq(court.units.size(), 7, "and she is the nest now")


func test_without_their_queen_the_ants_go_home() -> void:
	var nest: SiteState = TestFixtures.add_site(core, "ant_nest", CAMP)
	_band("ants", Vector2i(5, 5), {"cave_crawler": 4}, BandState.QUEEN, nest.id)
	for _month_passes: int in 10:
		_month()
	assert_eq(core.state.sites.size(), 1)
	assert_eq(core.state.armies.size(), 1)
	assert_eq(core.state.armies_at(nest.pos).size(), 1)


func test_patrols_walk_between_nests_and_return() -> void:
	var nest: SiteState = TestFixtures.add_site(core, "ant_nest", CAMP)
	var other: SiteState = TestFixtures.add_site(core, "ant_nest", Vector2i(8, 6))
	var patrol: ArmyState = _band("ants", CAMP, {"cave_crawler": 2}, BandState.PATROL, nest.id)
	patrol.band.goal = other.pos.duplicate_pos()
	TestFixtures.add_army(core, GameState.NEUTRAL, CAMP, {"cave_crawler": 3})
	var there: bool = false
	for _month_passes: int in 12:
		_month()
		there = there or patrol.pos.equals(other.pos)
	assert_true(there)
	assert_null(core.state.get_army(patrol.id), "back in the guard")
	assert_eq(Bands.guard_of(core.state, nest).units.size(), 5)


func test_a_band_takes_back_a_camp_left_empty() -> void:
	var camp: SiteState = TestFixtures.add_site(core, "bandit_camp", CAMP, 0)
	_band("bandits", Vector2i(4, 1), {"bandit": 5}, BandState.HOME, camp.id)
	var events: Array[GameEvent] = []
	for _month_passes: int in 4:
		events.append_array(_month())
	assert_eq(_count(events, GameEvent.CAMP_RETURNED), 1)
	assert_eq(camp.owner, GameState.NOBODY)
	assert_eq(Bands.guard_of(core.state, camp).units.size(), 5)


func test_animals_appear_on_forest_land_with_a_rest_in_between() -> void:
	var woods: GameCore = TestFixtures.arena(PackedStringArray(["pffffp", "pffffp", "pffffp", "pffffp"]))
	woods.state.roaming = true
	woods.state.armies.clear()
	var months: Array[int] = []
	for month: int in 200:
		var before: int = woods.state.armies.size()
		Bands.month_passed(woods.content, woods.state)
		if woods.state.armies.size() > before:
			months.append(month)
	assert_gt(months.size(), 1)
	for index: int in range(1, months.size()):
		assert_gt(months[index] - months[index - 1], woods.content.wildlife_rest)
	for army: ArmyState in woods.state.armies.values():
		assert_true(Bands.is_animals(woods.content, army))
		for unit: UnitState in army.units:
			assert_eq(unit.def_id, army.units[0].def_id, "one kind to a group")
	assert_eq(ConquestRules.wild_left(woods.content, woods.state, 0), 0, "animals do not keep a world wild")


func test_bands_survive_saving_and_stay_quiet_when_off() -> void:
	var camp: SiteState = TestFixtures.add_site(core, "bandit_camp", CAMP)
	TestFixtures.add_site(core, "village", Vector2i(9, 6), 0)
	var band: ArmyState = _band("bandits", CAMP, {"bandit": 5}, BandState.RAID, camp.id)
	for _month_passes: int in 4:
		_month()
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.state.to_dict()))
	var loaded: GameState = GameState.from_dict(data)
	assert_eq(loaded.checksum(), core.state.checksum())
	assert_eq(loaded.get_army(band.id).band.route, band.band.route)
	core.state.roaming = false
	var pos: WorldPos = band.pos
	Bands.month_passed(core.content, core.state)
	assert_true(band.pos.equals(pos))


func test_the_beasts_of_an_event_roam() -> void:
	var beasts: ArmyState = Independents.spawn_band(core.content, core.state, "maddened_beasts", WorldPos.at(0, CAMP))
	assert_eq(beasts.band.def_id, "monsters")
	var guards: ArmyState = Independents.spawn_band(core.content, core.state, "village_militia", WorldPos.at(0, Vector2i(5, 5)))
	assert_null(guards.band)


# --- What they know ---

## A wide field with a camp at one end; the band of [param units] stands at [param cell].
func _wide(cell: Vector2i, units: Dictionary[String, int] = {"bandit": 6}) -> ArmyState:
	var row: String = "p".repeat(30)
	core = TestFixtures.arena(PackedStringArray([row, row, row, row, row, row, row, row, row, row]))
	core.state.roaming = true
	core.state.armies.clear()
	core.state.wildlife_rest[0] = 100000
	return _band("bandits", cell, units, BandState.RAID)


func _think(band: ArmyState) -> void:
	Bands._think(core.content, core.state, band, core.content.bands[band.band.def_id], Eyes.of_army(core.content, core.state, band))


func test_a_band_sees_as_far_as_any_army_and_hears_only_whispers_of_the_rest() -> void:
	var band: ArmyState = _wide(Vector2i(3, 5))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(14, 5), 0)
	_think(band)
	assert_null(band.band.goal, "too far away to see")
	assert_not_null(band.band.whisper, "but it hears that there is something")
	band.pos = WorldPos.at(0, Vector2i(14 - core.content.sight_army, 5))
	_think(band)
	assert_true(band.band.goal != null and band.band.goal.equals(village.pos), "now it sees it")
	assert_null(band.band.whisper)


func test_whispers_are_rough_and_now_and_then_wrong() -> void:
	var band: ArmyState = _wide(Vector2i(3, 5))
	var truth: WorldPos = WorldPos.at(0, Vector2i(16, 5))
	var costs: Dictionary[String, int] = Bands._costs(core.content, band)
	var exact: int = 0
	var wrong: int = 0
	for _time: int in 300:
		var off: int = Bands._gap(Director.whisper(core.content, core.state, band.pos, truth, costs), truth)
		exact += 1 if off == 0 else 0
		wrong += 1 if off > core.content.minds.blur.y else 0
	assert_lt(exact, 90, "mostly not the very tile")
	assert_between(wrong, 10, 75, "one in seven or so leads elsewhere")


func test_what_is_too_strong_they_learn_only_when_they_see_it() -> void:
	var band: ArmyState = _wide(Vector2i(3, 5))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(14, 5), 0)
	band.band.goal = village.pos.duplicate_pos()
	band.band.known = [village.id] as Array[int]
	var guards: ArmyState = TestFixtures.add_army(core, 0, Vector2i(14, 5), {"dawn_herald": 1, "dawn_spearman": 40})
	_think(band)
	assert_not_null(band.band.goal, "from afar they know nothing of the guards")
	band.pos = WorldPos.at(0, Vector2i(12, 5))
	_think(band)
	assert_null(band.band.goal, "now they see them")
	assert_does_not_have(band.band.known, village.id, "and remember")
	assert_not_null(core.state.get_army(guards.id))


func test_a_camp_remembers_where_raids_paid() -> void:
	core.state.rng = GameRng.from_seed(5)
	var camp: SiteState = TestFixtures.add_site(core, "bandit_camp", CAMP)
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(8, 5), 0)
	TestFixtures.add_army(core, GameState.NEUTRAL, CAMP, {"bandit": 12})
	var robber: ArmyState = _band("bandits", Vector2i(8, 5), {"bandit": 5}, BandState.RAID, camp.id)
	robber.band.goal = village.pos.duplicate_pos()
	Bands.arrive(core.content, core.state, robber)
	assert_eq(robber.band.known, [village.id] as Array[int])
	robber.pos = camp.pos.duplicate_pos()
	Bands.arrive(core.content, core.state, robber)
	assert_eq(camp.remembers, [village.id] as Array[int], "home again, the others hear of it")
	var order: Bands.Order = Bands.Order.new()
	order.site = camp
	order.guard = Bands.guard_of(core.state, camp)
	order.count = 6
	order.errand = BandState.RAID
	Bands._leave(core.content, core.state, order)
	var next: ArmyState = core.state.armies_of(GameState.NEUTRAL, true).filter(func(army: ArmyState) -> bool: return army.band != null)[0]
	assert_eq(next.band.known, [village.id] as Array[int])
	var data: Dictionary = DictRead.parse_json(JSON.stringify(core.state.to_dict()))
	assert_eq(GameState.from_dict(data).checksum(), core.state.checksum())


func test_they_run_from_a_much_stronger_army_they_see() -> void:
	var band: ArmyState = _wide(Vector2i(14, 5))
	var hunters: ArmyState = TestFixtures.add_army(core, 0, Vector2i(16, 5), {"dawn_herald": 1, "dawn_spearman": 40})
	for _time: int in 3:
		var before: int = Bands._gap(band.pos, hunters.pos)
		if before <= core.content.sight_army:
			_month()
			assert_gt(Bands._gap(band.pos, hunters.pos), before)
	hunters.pos = WorldPos.at(0, Vector2i(29, 0))
	hunters.units = hunters.units.slice(0, 1)
	hunters.pos = band.pos.duplicate_pos()
	hunters.pos.cell.x += 2
	assert_null(Bands._danger(core.content, core.state, band, Eyes.of_army(core.content, core.state, band)), "not from a lone commander")


func test_they_do_not_always_walk_the_whole_way() -> void:
	var lengths: Dictionary[int, int] = {}
	for _time: int in 60:
		var band: ArmyState = _wide(Vector2i(2, 5))
		core.state.rng = GameRng.from_seed(_time + 1)
		band.band.goal = WorldPos.at(0, Vector2i(25, 5))
		_month()
		var walked: int = Bands._gap(band.pos, WorldPos.at(0, Vector2i(2, 5)))
		lengths[walked] = (lengths[walked] if lengths.has(walked) else 0) + 1
	assert_gt(lengths.size(), 2, "%s" % lengths)
	var most: int = lengths.keys().max()
	assert_gt(lengths[most], 25, "with a goal they march most months")


func test_who_took_their_camp_is_told_plainly() -> void:
	var band: ArmyState = _wide(Vector2i(3, 5))
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(14, 5), 1)
	var def: BandDef = core.content.bands["bandits"]
	assert_false(Bands._told_plainly(core.content, band.band, def, village))
	band.band.grudge = 1
	assert_true(Bands._told_plainly(core.content, band.band, def, village))
	assert_true(Bands._told_plainly(core.content, BandState.create("monsters", -1, BandState.RAID), core.content.bands["monsters"],
		TestFixtures.add_site(core, "town", Vector2i(20, 5), 0)), "a large city everybody knows of")


# --- Raiding parties of their own ---

func _raiders() -> Array[ArmyState]:
	return core.state.armies_of(GameState.NEUTRAL, true).filter(func(army: ArmyState) -> bool: return army.band != null)


func test_an_outlaw_hold_sends_two_parties_and_keeps_a_guard() -> void:
	var sizes: Array[Vector2i] = [Vector2i(99, 0), Vector2i(99, 0)]
	for game_seed: int in range(1, 25):
		before_each()
		core.state.rng = GameRng.from_seed(game_seed)
		var hold: SiteState = TestFixtures.add_site(core, "outlaw_hold", CAMP)
		# Nothing to rob: they look around, so both are out for a while.
		var guard: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, CAMP, {"bandit": 32})
		var seen: Dictionary[int, bool] = {}
		for _month_passes: int in 3:
			_month()
			var parties: Dictionary[int, bool] = {}
			for band: ArmyState in _raiders():
				assert_false(parties.has(band.band.party), "one of each at a time")
				parties[band.band.party] = true
				if not seen.has(band.id):
					seen[band.id] = true
					sizes[band.band.party] = Vector2i(mini(sizes[band.band.party].x, band.units.size()), maxi(sizes[band.band.party].y, band.units.size()))
			assert_lt(parties.size(), 3)
			if core.state.get_army(guard.id) != null:
				assert_gte(guard.units.size(), core.content.get_site(hold.def_id).keeps)
	assert_between(sizes[0].x, 9, 11)
	assert_between(sizes[0].y, 12, 14)
	assert_between(sizes[1].x, 4, 6)
	assert_between(sizes[1].y, 7, 9)


func test_a_small_hold_sends_only_the_small_party() -> void:
	TestFixtures.add_site(core, "outlaw_hold", CAMP)
	TestFixtures.add_army(core, GameState.NEUTRAL, CAMP, {"bandit": 10})
	for _month_passes: int in 12:
		_month()
		for band: ArmyState in _raiders():
			assert_eq(band.band.party, 1)
			assert_lte(band.units.size(), 5, "five stay")


func test_camps_fill_up_again() -> void:
	var camp: SiteState = TestFixtures.add_site(core, "bandit_camp", CAMP)
	var hold: SiteState = TestFixtures.add_site(core, "outlaw_hold", Vector2i(8, 6))
	TestFixtures.add_army(core, GameState.NEUTRAL, CAMP, {"bandit": 5})
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(8, 6), {"bandit": 29})
	for _month_passes: int in 4:
		Independents.grow_lairs(core.content, core.state)
	assert_eq(Bands.guard_of(core.state, camp).units.size(), 7, "one every two months")
	assert_eq(Bands.guard_of(core.state, hold).units.size(), core.content.get_site("outlaw_hold").max_units, "two every two months, up to the most")


func test_what_one_party_learned_is_added_to_what_the_other_told() -> void:
	var hold: SiteState = TestFixtures.add_site(core, "outlaw_hold", CAMP)
	hold.remembers = [7, 8] as Array[int]
	TestFixtures.add_army(core, GameState.NEUTRAL, CAMP, {"bandit": 9})
	var party: ArmyState = _band("bandits", CAMP, {"bandit": 5}, BandState.HOME, hold.id)
	party.band.known = [9, 7] as Array[int]
	party.band.warn(7)
	Bands.arrive(core.content, core.state, party)
	assert_eq(hold.remembers, [9, 8] as Array[int], "the new one, the other's, and not what was too strong")

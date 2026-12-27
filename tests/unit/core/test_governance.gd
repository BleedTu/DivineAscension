extends GutTest
## Ruling over people of another race ([Governance]), with the Naga as the example.

var core: GameCore
var state: GameState
var content: ContentDB
var me: PlayerState
var naga: PlayerState
var below: int
var city: SiteState
var place: Vector2i


func before_each() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	core = GameCore.new_game(TestFixtures.content(), setup)
	state = core.state
	content = core.content
	me = state.players[0]
	naga = NpcFactions.seat_of(state, "naga")
	below = state.world_index_of("underwater")
	city = state.sites_on(below).filter(func(site: SiteState) -> bool: return site.def_id == "naga_city")[0]
	place = Vector2i(below, state.worlds[below].regions.region_at(city.pos.cell))


func _region() -> RegionMap.Region:
	return state.worlds[place.x].regions.list[place.y]


func _take(owner_id: int = 0) -> void:
	var command: DebugCommand = DebugCommand.create(0, "take_region")
	command.pos = city.pos
	command.owner = owner_id
	command.apply(content, state)
	Classes.month_passed(content, state, [])


func _set_standing(standing: String) -> void:
	me.standings_set.clear()
	assert_true(core.submit(SetStandingCommand.create(0, "naga", standing)).ok, standing)


func _points(cause: String) -> int:
	for reason: Classes.Reason in Classes.reasons(content, state, me, ClassesDef.COMMONERS, place, {}):
		if reason.cause == cause:
			return reason.points
	return 0


func test_the_queens_people_are_no_strangers_to_her() -> void:
	assert_eq(Population.commander_of(content, state, place.x, place.y), naga.id)
	assert_false(Governance.foreign(content, naga, "naga"))
	assert_true(Governance.foreign(content, me, "naga"))
	assert_false(Governance.foreign(content, me, "human"))
	assert_eq(Governance.opinion(content, "naga", naga), 0)
	assert_eq(Governance.opinion(content, "naga", me), -30)
	assert_eq(Governance.opinion(content, "naga", NpcFactions.seat_of(state, "deep_ones")), Governance.HATE)


func test_who_takes_their_region_rules_them_as_subjects_and_is_told() -> void:
	var command: DebugCommand = DebugCommand.create(0, "take_region")
	command.pos = city.pos
	command.owner = 0
	command.apply(content, state)
	var told: Array[GameEvent] = Classes.month_passed(content, state, []).filter(func(event: GameEvent) -> bool: return event.type == GameEvent.STRANGERS_RULED)
	assert_eq(told.size(), 1)
	assert_eq(me.standings["naga"], "subjects")
	assert_gt(Governance.strangers_of(content, state, me)["naga"], 100)
	assert_eq(Classes.month_passed(content, state, []).filter(func(event: GameEvent) -> bool: return event.type == GameEvent.STRANGERS_RULED).size(), 0, "only once")


func test_they_hate_strangers_and_wait_for_their_queen() -> void:
	_take()
	assert_eq(_points(Classes.STRANGER), -30)
	assert_eq(_points(Classes.STANDING), -8)
	assert_eq(_points(Classes.DYNASTY), -25)
	naga.fallen = true
	assert_eq(_points(Classes.DYNASTY), 0, "there is nobody left to wait for")
	_set_standing("equal")
	assert_eq(_points(Classes.STANDING), 0)
	assert_eq(_points(Classes.STRANGER), -30, "that never changes")


func test_a_change_holds_for_some_months() -> void:
	_take()
	assert_true(core.submit(SetStandingCommand.create(0, "naga", "equal")).ok)
	assert_false(SetStandingCommand.create(0, "naga", "slaves").validate(content, state).ok)
	state.turn += content.classes.standing_months
	assert_true(SetStandingCommand.create(0, "naga", "slaves").validate(content, state).ok)
	assert_false(SetStandingCommand.create(0, "human", "slaves").validate(content, state).ok, "nothing to decide about their own race")
	var command: SetStandingCommand = CommandCodec.from_dict(SetStandingCommand.create(0, "naga", "slaves").to_dict()) as SetStandingCommand
	assert_eq([command.race, command.standing], ["naga", "slaves"])


func test_workers_only_have_no_elders_and_resent_it() -> void:
	var elders: int = _region().elites["naga"]
	var free: int = _region().free["naga"]
	assert_gt(elders, 0)
	_take()
	assert_eq(_region().elite_people(), 0, "subjects have no elders either")
	assert_eq(_region().free["naga"], free + elders)
	_set_standing("equal")
	_region().free["naga"] -= 5
	_region().elites["naga"] = 5
	_set_standing("workers")
	assert_eq(_region().elite_people(), 0)
	assert_true(_region().moods[ClassesDef.COMMONERS].blows.has(Classes.DEGRADED))


func test_slaves_count_as_slaves_but_stay_naga() -> void:
	_take()
	var people: int = Classes.commoners_in(content, state, place) + _region().elite_people()
	_region().moods[ClassesDef.COMMONERS].rebellion = 4000
	_set_standing("slaves")
	assert_eq(Classes.commoners_in(content, state, place), 0)
	assert_eq(Classes.slaves_in(content, state, place), people)
	assert_eq(me.moods[ClassesDef.SLAVES].rebellion, 4000, "their anger is not forgotten")
	assert_eq(Population.births(content, _region())["naga"], 0)
	Classes.month_passed(content, state, [])
	assert_false(_region().moods.has(ClassesDef.COMMONERS), "nobody asks how they feel")
	assert_gt(me.moods[ClassesDef.SLAVES].rebellion, 4000)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	assert_eq(GameCore.from_save_dict(content, parsed).state.checksum(), state.checksum())
	_set_standing("equal")
	assert_eq(Classes.slaves_in(content, state, place), 0)
	assert_eq(Population.main_race(_region()), "naga")


func test_their_towns_give_soldiers_who_cost_much_and_no_commanders() -> void:
	_take()
	var offered: PackedStringArray = Governance.recruits_at(content, state, me, city)
	assert_true(offered.has("naga_guard"))
	assert_false(offered.has("dawn_spearman"), "no humans live here")
	for unit_id: String in offered:
		assert_false(content.get_unit(unit_id).commander, unit_id)
		assert_gte(content.get_unit(unit_id).cost["food"], 15, unit_id)
	_rich()
	var free: int = _region().free["naga"]
	assert_true(core.submit(RecruitCommand.create(0, city.id, "naga_guard")).ok)
	assert_eq(_region().free["naga"], free - 4)
	assert_false(RecruitCommand.create(0, city.id, "naga_elder").validate(content, state).ok)
	assert_false(RecruitCommand.create(0, city.id, "naga_princess").validate(content, state).ok)
	_set_standing("workers")
	assert_eq(Governance.recruits_at(content, state, me, city).size(), 0)
	var home: SiteState = state.get_site(me.home_site)
	assert_eq(Governance.recruits_at(content, state, me, home), content.get_faction(me.faction_id).recruits, "at home everything is as before")


func _rich() -> void:
	for good: String in me.resources:
		me.resources[good] = 5000


## Every kind of commander of the Naga that offers itself in ten times a hundred months.
func _commanders_offered() -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	for month: int in 1000:
		state.turn = 1000 + month
		me.offers.clear()
		Mercenaries._roll_races(content, state, me, 0)
		for offer: String in me.offers:
			found[offer] = (found[offer] if found.has(offer) else 0) + 1
	return found


func test_conquerors_are_offered_a_spearmaster_once_in_a_long_time_and_never_an_elder() -> void:
	assert_eq(_commanders_offered().size(), 0, "nobody who does not rule them")
	_take()
	var offered: Dictionary[String, int] = _commanders_offered()
	assert_eq(offered.keys(), ["naga_spearmaster"])
	assert_between(offered["naga_spearmaster"], 5, 45)
	_set_standing("slaves")
	assert_eq(_commanders_offered().size(), 0, "nobody serves who holds their people as slaves")


func test_a_spearmaster_comes_to_a_town_of_the_naga_for_much_iron() -> void:
	_take()
	_rich()
	me.offers = PackedStringArray(["naga_spearmaster"])
	assert_false(HireMercenaryCommand.create(0, "naga_spearmaster", me.home_site).validate(content, state).ok, "not on land")
	assert_true(core.submit(HireMercenaryCommand.create(0, "naga_spearmaster", city.id)).ok)
	assert_eq(me.resources["iron"], 5000 - 150)
	assert_true(state.armies_at(city.pos).any(func(army: ArmyState) -> bool: return army.owner == 0 and army.has_kind("naga_spearmaster")))


func test_naga_eat_more_than_humans_where_a_player_governs() -> void:
	var people: int = _region().residents()
	assert_eq(Provision.appetite(content, state, _region()), 100, "their own find what they need")
	_take()
	assert_eq(Provision.appetite(content, state, _region()), 130)
	assert_eq(Provision._soldier_eats(content, "naga_guard"), 125)
	assert_eq(Provision._soldier_eats(content, "dawn_spearman"), 100)
	var fed: PackedStringArray = content.get_faction("naga").realm.fed
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		if fed.has(site.def_id):
			site.larder = 10
	assert_eq(Provision.governed_need(content, state, place, people), 0, "with kelp in the larders they need nothing from the store")
	for site: SiteState in RegionControl.sites_in(content, state, place.x, place.y):
		if fed.has(site.def_id):
			site.larder = 0
	assert_gt(Provision.governed_need(content, state, place, people), 1000, "without any the store feeds them like everybody else")


# --- Kelp and caravans ---

func _caravans(player_id: int) -> Array[ArmyState]:
	return state.armies_of(player_id, true).filter(func(army: ArmyState) -> bool: return army.band != null and army.band.def_id == "naga_caravan")


func _months(count: int) -> void:
	for _month: int in count:
		Caravans.month_passed(content, state)
		for army: ArmyState in state.all_armies():
			army.rest(content)
		state.turn += 1


func test_every_naga_town_has_a_kelp_farm_near_by() -> void:
	var farms: Array[SiteState] = state.sites_of_kinds(["kelp_farm"])
	assert_eq(farms.size(), 5)
	for farm: SiteState in farms:
		assert_eq(farm.owner, naga.id)


func test_caravans_go_to_farms_that_no_enemy_holds_and_bring_less_from_the_wild() -> void:
	var realm: RealmDef = content.get_faction("naga").realm
	var gatherers: ArmyState = NpcFactions.raise(content, state, naga.id, city.pos, realm.caravan_units)
	gatherers.rest(content)
	var nearest: SiteState = Caravans.farm_for(content, state, realm, gatherers)
	assert_not_null(nearest)
	for army: ArmyState in state.armies_at(nearest.pos).duplicate():
		state.remove_army(army.id)
	nearest.owner = 0
	assert_ne(Caravans.farm_for(content, state, realm, gatherers), nearest, "somebody else holds it")
	for farm: SiteState in state.sites_of_kinds(realm.caravan_farms):
		farm.owner = 0
	assert_null(Caravans.farm_for(content, state, realm, gatherers))
	assert_not_null(Caravans._kelp(content, state, realm, gatherers), "then they cut what grows wild")
	assert_lt(realm.wild_months * 2, realm.load_months)


func test_caravans_swim_on_under_a_player_who_cannot_command_them() -> void:
	_marry()
	_rich()
	_months(1)
	var caravans: Array[ArmyState] = _caravans(0)
	assert_eq(caravans.size(), 5, "one for each town")
	var move: MoveCommand = MoveCommand.create(0, caravans[0].id, WorldPos.at(below, caravans[0].pos.cell + Vector2i(1, 0)))
	assert_false(move.validate(content, state).ok)
	var ids: Array[int] = [caravans[0].units[0].id]
	assert_false(DismissUnitsCommand.create(0, caravans[0].id, ids).validate(content, state).ok)
	assert_ne(Leadership.guard_on(state, caravans[0].pos, 0), caravans[0], "recruits do not join them")
	var before: int = city.larder
	var fullest: int = 0
	for _month: int in 14:
		_months(1)
		fullest = maxi(fullest, city.larder)
	assert_gt(fullest, before, "kelp came home")


func test_a_player_can_keep_the_caravans_at_home() -> void:
	assert_false(SetCaravansCommand.create(0, false).validate(content, state).ok, "they rule nobody who has any")
	_marry()
	_rich()
	_months(3)
	assert_true(core.submit(SetCaravansCommand.create(0, false)).ok)
	_months(8)
	assert_eq(_caravans(0).size(), 0, "they came home and are common people again")
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	assert_true(GameCore.from_save_dict(content, parsed).state.players[0].no_caravans)
	assert_true(core.submit(SetCaravansCommand.create(0, true)).ok)
	_months(1)
	assert_eq(_caravans(0).size(), 5)


# --- Marriage ---

func _marry() -> void:
	assert_true(core.submit(DebugCommand.create(0, "marry")).ok)


func test_a_marriage_brings_all_naga_as_kin() -> void:
	var sites: int = state.sites_of(naga.id).size()
	var armies: int = state.armies_of(naga.id, true).size()
	var mine: int = state.armies_of(0, true).size()
	_marry()
	assert_eq(state.sites_of(naga.id).size(), 0)
	assert_gt(state.sites_of(0).size(), sites)
	assert_eq(state.armies_of(0, true).size(), mine + armies)
	assert_true(state.armies_of(0, true).all(func(army: ArmyState) -> bool: return army.band == null or army.band.def_id == "naga_caravan"))
	assert_true(naga.eliminated)
	assert_false(Governance.foreign(content, me, "naga"))
	assert_eq(_points(Classes.STRANGER), 0)
	assert_eq(Population.commander_of(content, state, place.x, place.y), 0)
	assert_eq(Classes.month_passed(content, state, []).filter(func(event: GameEvent) -> bool: return event.type == GameEvent.STRANGERS_RULED).size(), 0)
	assert_false(_region().moods[ClassesDef.COMMONERS].blows.has(Classes.CONQUERED), "nobody conquered them")
	assert_gt(_region().elite_people(), 0, "elders stay elders")
	assert_false(core.submit(DebugCommand.create(0, "marry")).ok, "there is only one queen")
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	assert_eq(GameCore.from_save_dict(content, parsed).state.checksum(), state.checksum())


func test_kin_are_recruited_at_the_palace_and_the_outposts() -> void:
	_marry()
	_rich()
	for kind: String in ["naga_palace", "naga_outpost", "naga_city"]:
		var site: SiteState = state.sites_on(below).filter(func(each: SiteState) -> bool: return each.def_id == kind)[0]
		assert_true(RecruitCommand.create(0, site.id, "naga_gatherer").validate(content, state).ok, kind)
		assert_false(RecruitCommand.create(0, site.id, "naga_elder").validate(content, state).ok, "commanders are mercenaries")


func test_only_kin_are_offered_elders_and_even_more_rarely() -> void:
	_marry()
	var offered: Dictionary[String, int] = _commanders_offered()
	assert_gt(offered["naga_elder"], 0)
	assert_lt(offered["naga_elder"], 30)
	var price: MercenaryDef = content.get_mercenary("naga_elder")
	assert_gte(price.goods["blue_gems"], 30)


func test_an_elder_raises_a_princess_only_where_the_naga_are_kin() -> void:
	var elder: ArmyState = TestFixtures.add_army(core, 0, city.pos.cell + Vector2i(1, 0), {"naga_elder": 1}, below)
	elder.leader_id = elder.units[0].id
	elder.rest(content)
	_rich()
	var command: CastRitualCommand = CastRitualCommand.create(0, elder.id, "raise_princess")
	assert_false(command.validate(content, state).ok, "not without the marriage")
	_marry()
	_rich()
	assert_true(core.submit(command).ok)
	assert_true(elder.has_kind("naga_princess"))
	var herald: ArmyState = state.armies_of(0).filter(func(army: ArmyState) -> bool: return army.has_kind("dawn_herald"))[0]
	assert_false(CastRitualCommand.create(0, herald.id, "raise_princess").validate(content, state).ok, "only an elder")


func test_a_princess_follows_the_queen_under_a_player_too() -> void:
	_marry()
	for army: ArmyState in Dynasty.holders(state, 0, "naga_queen"):
		army.units = army.units.filter(func(unit: UnitState) -> bool: return unit.def_id != "naga_queen")
	var told: PackedStringArray = PackedStringArray()
	for _month: int in 6:
		for event: GameEvent in Dynasty.month_passed(content, state):
			told.append(event.type)
		state.turn += 1
	assert_eq(told, PackedStringArray([GameEvent.QUEEN_FELL, GameEvent.QUEEN_CROWNED]))
	assert_eq(Dynasty.holders(state, 0, "naga_queen").size(), 1)
	assert_eq(Dynasty.holders(state, 0, "naga_princess").size(), 2)


func test_they_rise_up_as_naga_and_go_home_as_naga() -> void:
	_take()
	var before: int = Classes.commoners_in(content, state, place)
	var news: Array[GameEvent] = Rebellions.break_out(content, state, 0, ClassesDef.COMMONERS, place)
	assert_eq(news[0].type, GameEvent.REBELLION_STARTED)
	var rebels: PlayerState = Rebellions.against(state, 0)
	assert_eq(rebels.rebellion.race, "naga")
	var fighters: int = 0
	for army: ArmyState in state.armies_of(rebels.id, true):
		assert_eq(army.pos.world, below)
		fighters += army.size()
		for unit: UnitState in army.units:
			assert_true(content.get_unit(unit.def_id).tags.has("naga"), unit.def_id)
	assert_eq(Classes.commoners_in(content, state, place), before - fighters)
	for _month: int in 3:
		RebelMoves.month_passed(content, state)
	assert_eq(RebellionState.from_dict(rebels.rebellion.to_dict()).race, "naga")
	Rebellions._end(content, state, rebels, Rebellions.BEATEN)
	assert_eq(Classes.commoners_in(content, state, place), before)
	assert_eq(_region().free.keys(), ["naga"], "no humans came of it")


func test_enslaved_naga_win_their_freedom() -> void:
	_take()
	_set_standing("slaves")
	var people: int = Classes.slaves_in(content, state, place)
	Rebellions.break_out(content, state, 0, ClassesDef.SLAVES, place)
	var rebels: PlayerState = Rebellions.against(state, 0)
	assert_eq(rebels.rebellion.race, "naga")
	assert_lt(Classes.slaves_in(content, state, place), people)
	for good: String in ["gold", "food", "wood", "iron", "stone"]:
		me.resources[good] = 100000
	var told: GameEvent = Rebellions.appease(content, state, rebels)
	assert_eq(me.standings["naga"], content.classes.standing_freed)
	assert_eq(Classes.slaves_in(content, state, place), 0)
	assert_gt(DictRead.get_int(told.data, "freed"), 0)


func test_those_they_hate_most_face_a_rising_at_once_unless_they_enslave() -> void:
	_take()
	content.races["naga"].opinions["human"] = Governance.HATE
	Classes.month_passed(content, state, [])
	assert_eq(_region().moods[ClassesDef.COMMONERS].rebellion, Classes.FULL_REBELLION)
	_set_standing("slaves")
	Classes.month_passed(content, state, [])
	assert_false(_region().moods.has(ClassesDef.COMMONERS))
	content.races["naga"].opinions.erase("human")


func test_when_the_naga_take_it_back_everything_is_as_before() -> void:
	_take()
	_set_standing("slaves")
	_take(naga.id)
	assert_eq(_region().bound.size(), 0)
	assert_eq(_region().moods[ClassesDef.COMMONERS].rebellion, 0)

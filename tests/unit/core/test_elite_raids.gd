extends GutTest
## The elites' rebellion ([EliteRaids]): who rises, raids, captives and their sale, hired men, hiding, getting things back, and
## giving in. Numbers: data/rebellions.json, kind "elites".

const WIDE: int = 36
const HIGH: int = 9
const HOME: Vector2i = Vector2i(0, 0)

var core: GameCore
var kind: RebellionsDef.Kind


## Plains in three regions of 12 columns. Player 0 rules the first two: a home town in the first with farms and a village, a farm in the
## second; nobody rules the third.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _row: int in HIGH:
		rows.append("p".repeat(WIDE))
	core = TestFixtures.arena(rows)
	kind = core.content.rebellions.kinds["elites"]
	var map: RegionMap = RegionMap.new()
	map.width = WIDE
	map.tiles.resize(WIDE * HIGH)
	for index: int in WIDE * HIGH:
		map.tiles[index] = floori(index % WIDE / 12.0)
	for middle: Vector2i in [Vector2i(3, 4), Vector2i(18, 4), Vector2i(30, 4)]:
		var region: RegionMap.Region = RegionMap.Region.new()
		region.centre = middle
		region.middle = middle
		region.land = 12 * HIGH
		map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	Population.start(core.content, core.state)
	core.state.armies.clear()
	core.state.players[0].home_site = TestFixtures.add_site(core, "town", Vector2i(3, 4), 0).id
	TestFixtures.add_site(core, "village", Vector2i(8, 7), 0)
	TestFixtures.add_site(core, "farm", Vector2i(9, 1), 0)
	TestFixtures.add_site(core, "farm", Vector2i(16, 4), 0)
	for index: int in 3:
		map.list[index].free = {"human": 300}
		map.list[index].elites = {}
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(WIDE * HIGH)
		for tile: int in levels.size():
			levels[tile] = 100 if id == 0 and tile % WIDE < 24 else 0
		map.set_strength(id, levels)
	Classes.start(core.content, core.state)
	for player: PlayerState in core.state.players:
		player.ruler = PlayerState.UNKNOWN_RULER
		for good: String in ["gold", "food", "wood", "stone"]:
			player.resources[good] = 1000
	for index: int in 3:
		map.list[index].elites = {}


func _region(index: int = 0) -> RegionMap.Region:
	return core.state.worlds[0].regions.list[index]


func _furious(elites: int, index: int = 0) -> void:
	_region(index).elites = {"human": elites}
	var mood: ClassMood = Classes.fresh(core.content, "", "elites")
	mood.happiness = 5
	mood.rebellion = Classes.FULL_REBELLION
	_region(index).moods["elites"] = mood


func _risen(elites: int = 10) -> PlayerState:
	_furious(elites)
	Rebellions.month_passed(core.content, core.state, [])
	return Rebellions.against(core.state, 0)


## One month of theirs: they move, then sell and hire.
func _month() -> Array[GameEvent]:
	core.state.turn += 1
	for army: ArmyState in core.state.armies.values():
		army.rest(core.content)
	var events: Array[GameEvent] = RebelMoves.month_passed(core.content, core.state)
	events.append_array(Rebellions.month_passed(core.content, core.state, []))
	return events


func _find(events: Array[GameEvent], type: String) -> Array[GameEvent]:
	return events.filter(func(event: GameEvent) -> bool: return event.type == type)


func _people() -> int:
	var count: int = 0
	for index: int in 3:
		count += Housing.people_in(core.content, core.state, Vector2i(0, index))
	return count


## A band that holds [param count] people of the first region, and the seat of its rebels.
func _captors(count: int) -> ArmyState:
	var seat: PlayerState = _risen()
	var band: ArmyState = core.state.armies_of(seat.id)[0]
	EliteRaids._carry_off(core.content, core.state, seat.rebellion.hauls[band.id], HOME, count)
	return band


func test_forty_percent_rise_but_at_least_three() -> void:
	for case: Vector2i in [Vector2i(10, 4), Vector2i(20, 8), Vector2i(40, 16), Vector2i(5, 3), Vector2i(3, 3)]:
		before_each()
		var seat: PlayerState = _risen(case.x)
		assert_not_null(seat, "%d elites" % case.x)
		assert_eq(_region().elite_people(), case.x - case.y)
		var elites: int = 0
		for army: ArmyState in core.state.armies_of(seat.id):
			elites += EliteRaids.elites_in(core.content, army.units)
			assert_false(army.leaderless())
		assert_eq(elites, case.y)
		assert_eq(Rebellions.fighters_of(core.state, seat.id), case.y * 9, "eight hired men each")
		assert_lt(core.state.armies_of(seat.id).size(), 9)
		assert_eq(core.state.sites_of(seat.id).size(), 0, "no camp, no sites")
	before_each()
	assert_null(_risen(2), "too few")


func test_one_region_of_elites_at_a_time_before_the_commoners() -> void:
	_furious(10, 1)
	var angry: ClassMood = Classes.fresh(core.content, "", "commoners")
	angry.happiness = 0
	angry.rebellion = Classes.FULL_REBELLION
	_region().moods["commoners"] = angry
	var seat: PlayerState = _risen()
	assert_eq(seat.rebellion.class_id, "elites")
	assert_false(Rebellions.burns(core.state, seat.rebellion.place), "they hold no land: others can still rise there")
	seat.rebellion.began = -20
	var events: Array[GameEvent] = Rebellions.month_passed(core.content, core.state, [])
	assert_eq(DictRead.get_string(_find(events, GameEvent.REBELLION_STARTED)[0].data, "class"), "commoners", "not the elites of another region")


func test_a_raid_takes_goods_and_people() -> void:
	var seat: PlayerState = _risen()
	var before: int = _people()
	var raids: Array[GameEvent] = []
	var sold: int = 0
	for _i: int in 12:
		var events: Array[GameEvent] = _month()
		raids.append_array(_find(events, GameEvent.REBELS_PLUNDERED))
		for sale: GameEvent in _find(events, GameEvent.CAPTIVES_SOLD):
			sold += DictRead.get_int(sale.data, "count")
	assert_gt(raids.size(), 4, "each band every few months")
	var taken: int = 0
	var gold: int = 0
	for raid: GameEvent in raids:
		taken += DictRead.get_int(raid.data, "people")
		gold += DictRead.get_int(DictRead.get_dict(raid.data, "taken"), "gold")
		assert_ne(DictRead.get_int(raid.data, "site"), core.state.players[0].home_site, "never the home")
	assert_gt(taken, 0)
	assert_eq(core.state.players[0].resources["gold"], 1000 - gold)
	assert_eq(_people(), before - taken)
	assert_eq(seat.rebellion.sold, sold)
	assert_eq(EliteRaids.captives_of(core.content, seat), taken - sold, "nobody is lost in between")
	assert_gt(sold, 0)


func test_only_strong_guards_and_patrols_keep_them_off() -> void:
	var band: ArmyState = _captors(0)
	var seat: PlayerState = core.state.players[band.owner]
	var farm: SiteState = core.state.site_at(WorldPos.at(0, Vector2i(16, 4)))
	assert_true(EliteRaids.open_to(core.content, core.state, seat, band, farm))
	var guard: ArmyState = TestFixtures.add_army(core, 0, farm.pos.cell, {"militia": 3})
	guard.leader_id = 0
	assert_true(EliteRaids.open_to(core.content, core.state, seat, band, farm), "three militiamen stop nobody")
	for _i: int in 20:
		guard.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("militia")))
	assert_false(EliteRaids.open_to(core.content, core.state, seat, band, farm))
	guard.units.clear()
	core.state.remove_army(guard.id)
	var patrol: ArmyState = Builders.raise(core.content, core.state, WorldPos.at(0, Vector2i(18, 4)), 0, core.content.get_unit("captain"))
	for _i: int in 20:
		patrol.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("dawn_swordsman")))
	assert_false(EliteRaids.open_to(core.content, core.state, seat, band, farm), "an army near by")
	patrol.pos = WorldPos.at(0, Vector2i(22, 4))
	assert_true(EliteRaids.open_to(core.content, core.state, seat, band, farm))
	assert_false(EliteRaids.open_to(core.content, core.state, seat, band, core.state.get_site(core.state.players[0].home_site)), "never the home")


func test_captives_are_sold_bit_by_bit_from_the_first_month() -> void:
	var band: ArmyState = _captors(4)
	var haul: HaulState = core.state.players[band.owner].rebellion.hauls[band.id]
	var left: Array[int] = []
	for _i: int in 6:
		EliteRaids._sell(core.content, haul)
		left.append(haul.people(kind.sale_months))
	assert_eq(left, [4, 3, 2, 2, 1, 0] as Array[int], "two thirds of one each month: less than one waits until it adds up")
	assert_eq(haul.goods["gold"], 4 * kind.sale_price)
	EliteRaids._carry_off(core.content, core.state, haul, HOME, 12)
	EliteRaids._sell(core.content, haul)
	assert_eq(haul.people(kind.sale_months), 10)


func test_a_beaten_band_loses_all_it_carries() -> void:
	var before: int = _people()
	var band: ArmyState = _captors(12)
	var seat: PlayerState = core.state.players[band.owner]
	var haul: HaulState = seat.rebellion.hauls[band.id]
	haul.goods = {"gold": 70, "food": 20}
	EliteRaids._sell(core.content, haul)
	EliteRaids._sell(core.content, haul)
	var news: Array[GameEvent] = Rebellions.scatter(core.content, core.state, band, 0)
	assert_eq(DictRead.get_int(_find(news, GameEvent.LOOT_RECOVERED)[0].data, "people"), 8, "a third was sold")
	assert_eq(core.state.players[0].resources["gold"], 1000 + 70 + 4 * kind.sale_price)
	assert_eq(core.state.players[0].resources["food"], 1020)
	assert_eq(_people(), before + _region().elite_people() - 4)
	assert_eq(_find(news, GameEvent.REBELS_FLED).size(), 1, "the others are left to flee to")
	assert_false(seat.rebellion.hauls.has(band.id))


func test_those_who_join_another_band_bring_what_they_carry() -> void:
	var band: ArmyState = _captors(6)
	var seat: PlayerState = core.state.players[band.owner]
	var other: ArmyState = core.state.armies_of(seat.id)[1]
	seat.rebellion.hauls[band.id].goods = {"gold": 10}
	band.leader_id = 0
	band.pos = other.pos.duplicate_pos()
	RebelMoves.month_passed(core.content, core.state)
	assert_null(core.state.get_army(band.id))
	assert_eq(EliteRaids.captives_of(core.content, seat) >= 6, true)
	assert_true(EliteRaids.goods_of(seat)["gold"] >= 10)


func test_the_end_brings_the_elites_home() -> void:
	var before: int = _people()
	var band: ArmyState = _captors(6)
	var seat: PlayerState = core.state.players[band.owner]
	for army: ArmyState in core.state.armies_of(seat.id).duplicate():
		if army != band:
			core.state.remove_army(army.id)
	band.units = band.units.slice(0, 5)
	var ended: Array[GameEvent] = _find(Rebellions.month_passed(core.content, core.state, []), GameEvent.REBELLION_ENDED)
	assert_eq(ended.size(), 1, "too few are left")
	assert_eq([ended[0].data["outcome"], ended[0].data["returned"], ended[0].data["people"]], ["beaten", 1, 5], "one of the six was just sold")
	assert_eq(_region().elite_people(), 6 + 1)
	assert_eq(_people(), before + 10 - 3 - 1, "ten elites were added; three fell and one was sold")
	assert_eq(_region().moods["elites"].rebellion, 0)
	assert_eq(core.state.players[0].calm_until, core.state.turn + core.content.rebellions.calm)


func test_gold_hires_men_up_to_a_limit() -> void:
	var band: ArmyState = _captors(0)
	var seat: PlayerState = core.state.players[band.owner]
	var haul: HaulState = seat.rebellion.hauls[band.id]
	haul.goods = {"gold": 1000}
	haul.next = core.state.turn + 5
	EliteRaids._hire(core.content, core.state, seat, band, haul)
	assert_eq(band.units.size(), 9 + kind.hires)
	assert_eq(haul.goods["gold"], 1000 - kind.hires * kind.hire_price)
	seat.rebellion.start = 13
	EliteRaids._hire(core.content, core.state, seat, band, haul)
	assert_eq(band.units.size(), 9 + kind.hires, "as strong as they can get")


func test_they_are_seen_only_from_near_by_or_from_a_tower() -> void:
	var band: ArmyState = _captors(0)
	band.pos = WorldPos.at(0, Vector2i(30, 4))
	var watch: ArmyState = TestFixtures.add_army(core, 0, Vector2i(33, 4), {"militia": 10})
	assert_true(Stealth.hidden_from(core.content, core.state, 0, band), "three tiles away")
	watch.pos = WorldPos.at(0, Vector2i(32, 4))
	assert_false(Stealth.hidden_from(core.content, core.state, 0, band), "two")
	watch.pos = WorldPos.at(0, Vector2i(24, 4))
	assert_true(Stealth.hidden_from(core.content, core.state, 0, band))
	TestFixtures.add_site(core, "guard_tower", Vector2i(24, 4), 0)
	assert_false(Stealth.hidden_from(core.content, core.state, 0, band), "a tower with its soldiers sees seven tiles far")
	watch.pos = WorldPos.at(0, Vector2i(20, 4))
	assert_true(Stealth.hidden_from(core.content, core.state, 0, band), "without soldiers it does not")
	assert_eq(Stealth.ambusher(core.content, core.state, [band] as Array[ArmyState], WorldPos.at(0, Vector2i(31, 4))), -1)


func test_between_raids_they_hide_in_a_region_beside_theirs() -> void:
	var seat: PlayerState = _risen()
	for haul: HaulState in seat.rebellion.hauls.values():
		haul.next = 100
	for _i: int in 8:
		_month()
	for army: ArmyState in core.state.armies_of(seat.id):
		assert_eq(core.state.worlds[0].regions.region_at(army.pos.cell), 1)
		for site: SiteState in core.state.sites_of(0):
			assert_gt(Rebellions._gap(site.pos.cell, army.pos.cell), 2, "out of sight")
	assert_eq(EliteRaids.hunting_grounds(core.content, core.state, seat), [0, 1] as Array[int])
	seat.rebellion.began = -20
	assert_eq(EliteRaids.hunting_grounds(core.content, core.state, seat), [0, 1, 2] as Array[int], "farther after a year")


func test_giving_in_costs_gold_and_frees_those_not_sold() -> void:
	var before: int = _people()
	var band: ArmyState = _captors(6)
	var seat: PlayerState = core.state.players[band.owner]
	seat.rebellion.hauls[band.id].goods = {"gold": 50}
	var price: Dictionary[String, int] = Rebellions.price_of(core.content, core.state, seat)
	assert_gt(price["gold"], 200)
	assert_true(core.submit(GiveInCommand.create(0, seat.id)).ok)
	assert_eq(core.state.players[0].resources["gold"], 1000 - price["gold"], "they keep the goods")
	assert_eq(_people(), before + 10, "all are home, with the ten elites")
	assert_eq(_region().elite_people(), 10)
	assert_eq(core.state.players[0].bold, core.content.rebellions.bold)
	assert_false(_region().moods.has("commoners") and _region().moods["commoners"].promised > 0, "no promise")


func test_it_is_over_when_there_is_nobody_left_to_rob() -> void:
	var seat: PlayerState = _risen()
	for site: SiteState in core.state.sites_of(0).duplicate():
		site.owner = 1
	var ended: Array[GameEvent] = _find(Rebellions.month_passed(core.content, core.state, []), GameEvent.REBELLION_ENDED)
	assert_eq(DictRead.get_string(ended[0].data, "outcome"), "lost")
	assert_true(seat.eliminated)


func test_it_is_saved_and_goes_on_the_same() -> void:
	_risen()
	for _i: int in 5:
		_month()
	var told: Dictionary = JSON.parse_string(JSON.stringify(core.state.to_dict()))
	var copy: GameCore = GameCore.new()
	copy.content = core.content
	copy.state = GameState.from_dict(told)
	var seat: PlayerState = Rebellions.against(core.state, 0)
	var again: PlayerState = Rebellions.against(copy.state, 0)
	assert_eq(again.rebellion.to_dict(), seat.rebellion.to_dict())
	assert_gt(seat.rebellion.hauls.size(), 2)
	assert_eq(EliteRaids.captives_of(core.content, again), EliteRaids.captives_of(core.content, seat))


func test_whole_months_run() -> void:
	_furious(20)
	core.state.players[0].is_ai = true
	core.state.players[1].is_ai = true
	for _i: int in 24:
		ConquestBot.run_ai_turns(core)
	pass_test("no errors")

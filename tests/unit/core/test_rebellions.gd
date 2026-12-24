extends GutTest
## Rebellions ([Rebellions], [RebelMoves]): the outbreak, growth, beaten rebels, how they end, and giving in. Numbers:
## data/rebellions.json.

const WIDE: int = 14
const HIGH: int = 9


## A field of plains, one region with 300 people who obey player 0, who holds a town in the middle and a few farms.
func _land() -> GameCore:
	var rows: PackedStringArray = PackedStringArray()
	for _row: int in HIGH:
		rows.append("p".repeat(WIDE))
	var core: GameCore = TestFixtures.arena(rows)
	var map: RegionMap = RegionMap.new()
	map.width = WIDE
	map.tiles.resize(WIDE * HIGH)
	var region: RegionMap.Region = RegionMap.Region.new()
	region.centre = Vector2i(7, 4)
	region.middle = region.centre
	region.land = WIDE * HIGH
	map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	Population.start(core.content, core.state)
	core.state.armies.clear()
	core.state.players[0].home_site = TestFixtures.add_site(core, "town", Vector2i(7, 4), 0).id
	for cell: Vector2i in [Vector2i(1, 1), Vector2i(12, 1), Vector2i(1, 7), Vector2i(12, 7), Vector2i(4, 1)]:
		TestFixtures.add_site(core, "farm", cell, 0)
	region.free["human"] = 300
	region.start = 300
	_obey(core, 0)
	Classes.start(core.content, core.state)
	for player: PlayerState in core.state.players:
		player.ruler = PlayerState.UNKNOWN_RULER
		for good: String in ["gold", "food", "wood", "stone"]:
			player.resources[good] = 1000
	return core


func _obey(core: GameCore, player: int) -> void:
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(WIDE * HIGH)
		levels.fill(100 if id == player else 0)
		core.state.worlds[0].regions.set_strength(id, levels)


func _region(core: GameCore) -> RegionMap.Region:
	return core.state.worlds[0].regions.list[0]


func _furious(core: GameCore, percent: int = 100) -> ClassMood:
	var mood: ClassMood = Classes.fresh(core.content, "", "commoners")
	mood.happiness = 10
	mood.rebellion = percent * 100
	_region(core).moods["commoners"] = mood
	return mood


func _month(core: GameCore, happened: Array[GameEvent] = []) -> Array[GameEvent]:
	return Rebellions.month_passed(core.content, core.state, happened)


func _find(events: Array[GameEvent], type: String) -> GameEvent:
	for event: GameEvent in events:
		if event.type == type:
			return event
	return null


## Rebels against player 0, right after the outbreak.
func _risen(core: GameCore) -> PlayerState:
	_furious(core)
	_month(core)
	return Rebellions.against(core.state, 0)


func _army(core: GameCore, of_player: int, cell: Vector2i, troops: int) -> ArmyState:
	var army: ArmyState = Builders.raise(core.content, core.state, WorldPos.at(0, cell), of_player, core.content.get_unit("captain"))
	for _i: int in troops:
		army.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("dawn_swordsman")))
	army.rest(core.content)
	return army


func _all_people(core: GameCore) -> int:
	var count: int = Housing.people_in(core.content, core.state, Vector2i.ZERO)
	for seat: PlayerState in core.state.players:
		if seat.rebellion != null:
			count += Rebellions.fighters_of(core.state, seat.id)
	return count


func test_nobody_rises_up_before_the_rebellion_is_complete() -> void:
	var core: GameCore = _land()
	_furious(core, 99)
	assert_eq(_month(core).size(), 0)
	assert_null(Rebellions.against(core.state, 0))
	_furious(core)
	var broke: GameEvent = _find(_month(core), GameEvent.REBELLION_STARTED)
	assert_not_null(broke, "always at 100 percent")
	assert_eq([broke.data["player"], broke.data["class"], broke.data["region"]], [0, "commoners", 0])


func test_the_outbreak_takes_people_sites_and_control() -> void:
	for game_seed: int in 6:
		var core: GameCore = _land()
		core.state.rng = GameRng.from_seed(game_seed)
		var before: int = _all_people(core)
		var seat: PlayerState = _risen(core)
		assert_eq(_all_people(core), before, "the rebels are people of the region")
		assert_between(Rebellions.fighters_of(core.state, seat.id), 30, 90, "10 to 30 percent of 300")
		assert_between(RegionControl.control_of(core.content, core.state, seat.id, 0, 0), 28, 45)
		assert_eq(core.state.players[0].home_site, core.state.site_at(WorldPos.at(0, Vector2i(7, 4))).id)
		assert_eq(core.state.site_at(WorldPos.at(0, Vector2i(7, 4))).owner, 0, "never the home at once")
		assert_eq(core.state.get_site(seat.rebellion.camp).def_id, "rebel_camp")
		var places: Dictionary[Vector2i, bool] = {}
		for army: ArmyState in core.state.armies_of(seat.id):
			places[army.pos.cell] = true
			assert_lte(army.units.size(), 61, "no more than the leader can lead")
		assert_between(places.size(), 2, 5, "several leaders in different places")
		assert_true(seat.npc)
		assert_true(Relations.at_war(core.content, core.state, seat.id, 0))
		assert_false(Relations.at_war(core.content, core.state, seat.id, 1), "at peace with everyone else")


func test_they_control_a_third_also_where_their_ruler_is_weak() -> void:
	for level: int in [40, 70]:
		var core: GameCore = _land()
		for site: SiteState in core.state.sites_of(0):
			if site.id != core.state.players[0].home_site:
				core.state.sites.erase(site.id)
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(WIDE * HIGH)
		levels.fill(level)
		core.state.worlds[0].regions.set_strength(0, levels)
		var seat: PlayerState = _risen(core)
		assert_between(RegionControl.control_of(core.content, core.state, seat.id, 0, 0), 28, 45, "of the region, not of what their ruler has")


func test_only_one_rebellion_at_a_time_and_none_in_calm_months() -> void:
	var core: GameCore = _land()
	_risen(core)
	_furious(core)
	assert_null(_find(_month(core), GameEvent.REBELLION_STARTED))
	core = _land()
	core.state.players[0].calm_until = core.state.turn + 1
	_furious(core)
	assert_null(_find(_month(core), GameEvent.REBELLION_STARTED), "they wait")
	core.state.turn += 1
	assert_not_null(_find(_month(core), GameEvent.REBELLION_STARTED))


func test_rebels_grow_while_they_hold_a_place_up_to_a_limit() -> void:
	var core: GameCore = _land()
	var seat: PlayerState = _risen(core)
	var before: int = Rebellions.fighters_of(core.state, seat.id)
	var people: int = _all_people(core)
	var joining: int = Rebellions.joining(core.content, core.state, seat)
	assert_gt(joining, 0)
	_month(core)
	assert_eq(Rebellions.fighters_of(core.state, seat.id), before + joining)
	assert_eq(_all_people(core), people)
	assert_gt(seat.rebellion.strength, 100)
	seat.rebellion.start = floori(Rebellions.points_of(core.content, core.state, seat) / 3.0)
	assert_eq(Rebellions.joining(core.content, core.state, seat), 0, "at three times their strength they stop")
	seat.rebellion.start = 100
	for site: SiteState in core.state.sites_of(seat.id):
		site.owner = 0
	assert_eq(Rebellions.joining(core.content, core.state, seat), 0, "nowhere to join them")


func test_beaten_rebels_flee_to_the_others_and_then_give_up() -> void:
	var core: GameCore = _land()
	var seat: PlayerState = _risen(core)
	var people: int = _all_people(core)
	var band: ArmyState = core.state.armies_of(seat.id)[1]
	var size: int = band.units.size()
	var told: Array[GameEvent] = Rebellions.scatter(core.content, core.state, band)
	core.state.remove_army(band.id)
	assert_eq(told[0].type, GameEvent.REBELS_FLED)
	assert_eq(seat.rebellion.fleeing.size(), 1)
	var fled: ArmyState = core.state.get_army(seat.rebellion.fleeing[0])
	assert_eq(fled.units.size(), size)
	assert_false(fled.pos.equals(band.pos))
	assert_eq(_all_people(core), people)
	told = Rebellions.scatter(core.content, core.state, fled)
	core.state.remove_army(fled.id)
	assert_eq(told[0].type, GameEvent.REBELS_GAVE_UP, "beaten twice")
	assert_eq(DictRead.get_int(told[0].data, "count"), size)
	assert_eq(_all_people(core), people, "they are people of the region again")


func test_those_who_flee_join_another_band() -> void:
	var core: GameCore = _land()
	var seat: PlayerState = _risen(core)
	var fighters: int = Rebellions.fighters_of(core.state, seat.id)
	var bands: int = core.state.armies_of(seat.id).size()
	Rebellions.scatter(core.content, core.state, core.state.armies_of(seat.id)[1])
	core.state.remove_army(core.state.armies_of(seat.id)[1].id)
	for _count: int in 12:
		RebelMoves.month_passed(core.content, core.state)
		for army: ArmyState in core.state.armies_of(seat.id, true):
			army.rest(core.content)
			army.attack_target = null
	assert_true(seat.rebellion.fleeing.is_empty())
	assert_eq(Rebellions.fighters_of(core.state, seat.id), fighters, "nobody got lost")
	assert_lte(core.state.armies_of(seat.id).size(), bands)


func test_a_beaten_rebellion_brings_calm_months() -> void:
	var core: GameCore = _land()
	var before: int = _all_people(core)
	var seat: PlayerState = _risen(core)
	for army: ArmyState in core.state.armies_of(seat.id):
		core.state.remove_army(army.id)
	var victor: ArmyState = _army(core, 0, core.state.get_site(seat.rebellion.camp).pos.cell, 5)
	assert_eq(ConquestRules.enter(core.content, core.state, victor)[0].type, GameEvent.REBEL_CAMP_DESTROYED)
	assert_null(core.state.get_site(seat.rebellion.camp))
	for site: SiteState in core.state.sites_of(seat.id):
		site.owner = 0
	var over: GameEvent = _find(_month(core), GameEvent.REBELLION_ENDED)
	assert_eq(DictRead.get_string(over.data, "outcome"), Rebellions.BEATEN)
	assert_true(seat.eliminated)
	assert_null(Rebellions.against(core.state, 0))
	assert_eq(core.state.players[0].calm_until, core.state.turn + 6)
	assert_eq(_region(core).moods["commoners"].rebellion, 0)
	assert_lt(_all_people(core), before, "the dead are gone")
	assert_eq(RegionControl.control_of(core.content, core.state, 0, 0, 0), 100)


func test_the_last_few_give_up() -> void:
	var core: GameCore = _land()
	var seat: PlayerState = _risen(core)
	seat.rebellion.start = 100000
	var over: GameEvent = _find(_month(core), GameEvent.REBELLION_ENDED)
	assert_eq(DictRead.get_string(over.data, "outcome"), Rebellions.BEATEN)
	assert_gt(DictRead.get_int(over.data, "returned"), 29)
	assert_eq(core.state.sites_of(0).size(), 6, "everything is their ruler's again")


func test_rebels_who_control_the_region_make_it_their_own() -> void:
	var core: GameCore = _land()
	var seat: PlayerState = _risen(core)
	_obey(core, seat.id)
	assert_null(_find(_month(core), GameEvent.REBELLION_ENDED))
	assert_null(_find(_month(core), GameEvent.REBELLION_ENDED))
	var over: GameEvent = _find(_month(core), GameEvent.REBELLION_ENDED)
	assert_eq(DictRead.get_string(over.data, "outcome"), Rebellions.WON, "after three months")
	assert_true(seat.rebellion.free)
	assert_false(seat.eliminated)
	assert_null(Rebellions.against(core.state, 0), "they are no rebels any more")
	assert_eq(core.state.players[0].calm_until, core.state.turn + 6)
	assert_true(Relations.at_war(core.content, core.state, seat.id, 0), "and can be conquered")
	assert_eq(Rebellions.joining(core.content, core.state, seat), 0)


func test_their_own_people_are_no_conquerors() -> void:
	var core: GameCore = _land()
	Classes.month_passed(core.content, core.state, [])
	var seat: PlayerState = _risen(core)
	_obey(core, seat.id)
	Classes.month_passed(core.content, core.state, [])
	assert_false(_region(core).moods["commoners"].blows.has(Classes.CONQUERED))
	assert_lt(_region(core).moods["commoners"].rebellion, 1000)


func test_giving_in_costs_goods_a_promise_and_makes_others_bolder() -> void:
	var core: GameCore = _land()
	var people: int = _all_people(core)
	var seat: PlayerState = _risen(core)
	var price: Dictionary[String, int] = Rebellions.price_of(core.content, core.state, seat)
	assert_between(price["gold"], 55, 90, "about 20 for 100 people")
	seat.rebellion.start = floori(seat.rebellion.start / 2.0)
	assert_gt(Rebellions.price_of(core.content, core.state, seat)["gold"], price["gold"] + 40, "the stronger, the more")
	price = Rebellions.price_of(core.content, core.state, seat)
	core.state.players[0].resources["food"] = 0
	assert_false(GiveInCommand.create(0, seat.id).validate(core.content, core.state).ok)
	core.state.players[0].resources["food"] = 1000
	var order: Command = CommandCodec.from_dict(GiveInCommand.create(0, seat.id).to_dict())
	assert_true(order.validate(core.content, core.state).ok)
	assert_eq(DictRead.get_string(order.apply(core.content, core.state)[0].data, "outcome"), Rebellions.APPEASED)
	assert_eq(core.state.players[0].resources["gold"], 1000 - price["gold"])
	assert_eq(_all_people(core), people, "everybody went home")
	assert_eq(core.state.sites_of(0).size(), 6)
	assert_eq(core.state.players[0].calm_until, 0, "no calm months")
	assert_eq(Rebellions.boldness(core.content, core.state, core.state.players[0]), 10)
	assert_eq([Classes.unrest(core.content, 20), Classes.unrest(core.content, 20, 50, 10)], [600, 660])
	assert_eq(_region(core).moods["commoners"].promised, core.state.turn + 24)
	assert_false(GiveInCommand.create(0, seat.id).validate(core.content, core.state).ok, "it is over")
	core.state.turn += 24
	assert_eq(Rebellions.boldness(core.content, core.state, core.state.players[0]), 0)


func test_a_promise_is_kept_or_broken() -> void:
	for kept: bool in [true, false]:
		var core: GameCore = _land()
		_furious(core, 0).promised = 5
		core.state.turn = 4
		assert_eq(_month(core).size(), 0)
		var farm: SiteState = core.state.site_at(WorldPos.at(0, Vector2i(1, 1)))
		var happened: Array[GameEvent] = []
		if kept:
			happened.append(GameEvent.make(GameEvent.SITE_GREW, {"player": 0, "site": farm.id, "from": "farm"}))
		core.state.turn = 5
		core.state.players[0].calm_until = 100
		var events: Array[GameEvent] = _month(core, happened)
		assert_eq(events[0].type, GameEvent.PROMISE_KEPT if kept else GameEvent.PROMISE_BROKEN)
		assert_eq(_region(core).moods["commoners"].promised, 0)
		assert_eq(_region(core).moods["commoners"].rebellion, 0 if kept else 10000)


func test_rebels_attack_their_ruler_and_animals_but_nobody_else() -> void:
	var core: GameCore = _land()
	var seat: PlayerState = _risen(core)
	for army: ArmyState in core.state.armies_of(seat.id):
		core.state.remove_army(army.id)
	for site: SiteState in core.state.sites_of(seat.id):
		core.state.sites.erase(site.id)
	seat.rebellion.camp = -1
	var band: ArmyState = _army(core, seat.id, Vector2i(6, 6), 20)
	var other: ArmyState = _army(core, 1, Vector2i(7, 6), 0)
	RebelMoves.month_passed(core.content, core.state)
	assert_false(band.attack_target != null and band.attack_target.equals(other.pos), "they are at peace")
	Relations.hostile_act(core.content, core.state, 1, seat.id, 10)
	for foe: String in ["player", "ruler", "bears"]:
		band.pos = WorldPos.at(0, Vector2i(6, 6))
		band.attack_target = null
		band.rest(core.content)
		for site: SiteState in core.state.sites_of(0):
			core.state.sites.erase(site.id)
		if foe == "ruler":
			core.state.remove_army(other.id)
			other = _army(core, 0, Vector2i(7, 6), 0)
		elif foe == "bears":
			core.state.remove_army(other.id)
			other = Bands.spawn_animals(core.content, core.state, core.content.bands["bears"], WorldPos.at(0, Vector2i(7, 6)))
		RebelMoves.month_passed(core.content, core.state)
		assert_not_null(band.attack_target, foe)
		if band.attack_target != null:
			assert_true(band.attack_target.equals(other.pos), foe)


func test_a_rebellion_is_saved() -> void:
	var core: GameCore = _land()
	var seat: PlayerState = _risen(core)
	Rebellions.scatter(core.content, core.state, core.state.armies_of(seat.id)[1])
	core.state.players[0].bold = 10
	core.state.players[0].bold_until = 9
	_region(core).moods["commoners"].promised = 7
	var data: Dictionary = JSON.parse_string(JSON.stringify(core.state.to_dict()))
	var back: GameState = GameState.from_dict(data)
	assert_eq(back.checksum(), core.state.checksum())
	assert_eq(back.players[seat.id].rebellion.fleeing, seat.rebellion.fleeing)
	assert_eq(back.players[seat.id].rebellion.place, Vector2i.ZERO)


func test_a_seat_is_used_again() -> void:
	var core: GameCore = _land()
	var seat: PlayerState = _risen(core)
	var seats: int = core.state.players.size()
	seat.rebellion.start = 100000
	_month(core)
	core.state.turn += 6
	assert_eq(_risen(core).id, seat.id)
	assert_eq(core.state.players.size(), seats)
	assert_false(seat.eliminated)


func test_whole_months_with_rebels_run() -> void:
	var core: GameCore = _land()
	_furious(core)
	_army(core, 0, Vector2i(7, 4), 12)
	_army(core, 1, Vector2i(0, 4), 1)
	for _count: int in 40:
		core.submit(EndTurnCommand.create(core.state.current().id))
	assert_gt(core.state.turn, 15)
	var data: Dictionary = JSON.parse_string(JSON.stringify(core.state.to_dict()))
	assert_eq(GameState.from_dict(data).checksum(), core.state.checksum())


# --- Slaves ---

## Slaves in the region (free and at work) and in an army of the player, ready to rise.
func _slaves(core: GameCore, free: int, in_army: int) -> ArmyState:
	_region(core).free["slave"] = free
	var army: ArmyState = _army(core, 0, Vector2i(7, 2), 5)
	for _count: int in in_army:
		army.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("slave")))
	var mood: ClassMood = Classes.fresh(core.content, "", "slaves")
	mood.rebellion = Classes.FULL_REBELLION
	core.state.players[0].moods["slaves"] = mood
	return army


func _slave_count(core: GameCore) -> int:
	return Classes.count(core.content, core.state, 0, "slaves", Classes.ALL, [Vector2i.ZERO])


func test_slaves_rise_at_work_and_out_of_the_armies() -> void:
	for game_seed: int in 5:
		var core: GameCore = _land()
		core.state.rng = GameRng.from_seed(game_seed)
		var army: ArmyState = _slaves(core, 100, 50)
		var commoners: int = Classes.commoners_in(core.content, core.state, Vector2i.ZERO)
		var broke: GameEvent = _find(_month(core), GameEvent.REBELLION_STARTED)
		assert_eq([broke.data["class"], broke.data["camp"]], ["slaves", -1])
		var seat: PlayerState = Rebellions.against(core.state, 0)
		var fighters: int = Rebellions.fighters_of(core.state, seat.id)
		assert_between(fighters, 88, 122, "60 to 80 percent of 150")
		assert_eq(fighters + _slave_count(core), 150, "nobody appears or gets lost")
		assert_eq(Classes.commoners_in(core.content, core.state, Vector2i.ZERO), commoners, "no commoner joins them")
		assert_between(army.units.size(), 6 + 10, 6 + 20, "the captain, the swordsmen and the slaves who stayed")
		var beside: bool = false
		for band: ArmyState in core.state.armies_of(seat.id):
			assert_lte(band.units.size(), 61)
			assert_false(band.pos.equals(army.pos))
			var gap: Vector2i = (band.pos.cell - army.pos.cell).abs()
			beside = beside or maxi(gap.x, gap.y) == 1
		assert_true(beside, "a band beside the army they left")
		assert_between(RegionControl.control_of(core.content, core.state, seat.id, 0, 0), 8, 32, "less than commoners take")


func test_too_few_slaves_wait_and_ready_slaves_come_before_commoners() -> void:
	var core: GameCore = _land()
	_slaves(core, 4, 3)
	assert_null(_find(_month(core), GameEvent.REBELLION_STARTED))
	core = _land()
	_slaves(core, 60, 0)
	_furious(core)
	assert_eq(DictRead.get_string(_find(_month(core), GameEvent.REBELLION_STARTED).data, "class"), "slaves")
	assert_null(_find(_month(core), GameEvent.REBELLION_STARTED), "one at a time")


func test_beaten_slaves_are_slaves_again() -> void:
	var core: GameCore = _land()
	_slaves(core, 80, 40)
	_month(core)
	var seat: PlayerState = Rebellions.against(core.state, 0)
	seat.rebellion.start = 100000
	var over: GameEvent = _find(_month(core), GameEvent.REBELLION_ENDED)
	assert_eq(DictRead.get_string(over.data, "outcome"), Rebellions.BEATEN)
	assert_eq(_slave_count(core), 120)
	assert_eq(core.state.players[0].moods["slaves"].rebellion, 0)
	assert_eq(core.state.players[0].calm_until, core.state.turn + 6)


func test_giving_in_to_slaves_sets_them_free_and_some_leave() -> void:
	var core: GameCore = _land()
	var army: ArmyState = _slaves(core, 100, 0)
	_month(core)
	var people: int = _all_people(core)
	var seat: PlayerState = Rebellions.against(core.state, 0)
	assert_eq(Rebellions.price_of(core.content, core.state, seat), {"gold": 10} as Dictionary[String, int], "10 gold for 100")
	var told: GameEvent = GiveInCommand.create(0, seat.id).apply(core.content, core.state)[0]
	assert_eq([told.data["outcome"], told.data["freed"], told.data["left"]], [Rebellions.APPEASED, 100, 30])
	assert_eq(_slave_count(core), 0)
	assert_eq(_all_people(core), people - 30, "no region beside this one: they are gone")
	assert_eq(core.state.players[0].calm_until, 0)
	assert_eq(Rebellions.boldness(core.content, core.state, core.state.players[0]), 10)
	assert_false(_region(core).moods.has("commoners") and _region(core).moods["commoners"].promised > 0, "nothing is promised")
	assert_eq(army.units.size(), 6)


func test_slaves_who_win_are_free() -> void:
	var core: GameCore = _land()
	_slaves(core, 100, 0)
	_month(core)
	var seat: PlayerState = Rebellions.against(core.state, 0)
	_obey(core, seat.id)
	for _count: int in 2:
		_month(core)
	assert_eq(DictRead.get_string(_find(_month(core), GameEvent.REBELLION_ENDED).data, "outcome"), Rebellions.WON)
	assert_eq(Classes.slaves_in(core.content, core.state, Vector2i.ZERO), 0)
	assert_true(seat.rebellion.free)
	var free: int = Classes.commoners_in(core.content, core.state, Vector2i.ZERO)
	Rebellions.go_home(core.content, core.state, seat, core.state.armies_of(seat.id)[0].units)
	assert_gt(Classes.commoners_in(core.content, core.state, Vector2i.ZERO), free, "commoners from now on")


func test_a_slave_rebellion_is_saved_and_runs_on() -> void:
	var core: GameCore = _land()
	var army: ArmyState = _slaves(core, 60, 40)
	var cheat: DebugCommand = DebugCommand.create(0, "rebellion")
	cheat.army_id = army.id
	cheat.def_id = "slaves"
	core.state.players[0].moods["slaves"].rebellion = 0
	assert_true(CommandCodec.from_dict(cheat.to_dict()).validate(core.content, core.state).ok)
	cheat.apply(core.content, core.state)
	_army(core, 1, Vector2i(0, 4), 1)
	for _count: int in 30:
		core.submit(EndTurnCommand.create(core.state.current().id))
	assert_gt(core.state.players.size(), 2, "they rose")
	var data: Dictionary = JSON.parse_string(JSON.stringify(core.state.to_dict()))
	assert_eq(GameState.from_dict(data).checksum(), core.state.checksum())


func test_slaves_never_control_the_home_or_the_tiles_of_troops() -> void:
	var core: GameCore = _land()
	var army: ArmyState = _slaves(core, 0, 60)
	var guard: ArmyState = _army(core, 0, Vector2i(7, 4), 3)
	assert_not_null(_find(_month(core), GameEvent.REBELLION_STARTED))
	var map: RegionMap = core.state.worlds[0].regions
	for held: ArmyState in [army, guard]:
		assert_eq(map.strength_at(0, map.tile_of(held.pos.cell)), 100)
		assert_eq(map.strength_at(Rebellions.against(core.state, 0).id, map.tile_of(held.pos.cell)), 0)


# --- Rebellions that last ---

## Two regions of player 0, the second with 100 people beside the first; both furious.
func _two_lands() -> GameCore:
	var core: GameCore = _land()
	var map: RegionMap = core.state.worlds[0].regions
	var second: RegionMap.Region = RegionMap.Region.new()
	second.centre = Vector2i(12, 1)
	second.middle = second.centre
	second.land = HIGH * 4
	second.obeys = 0
	second.free = {"human": 100}
	second.start = 100
	map.list.append(second)
	for index: int in map.tiles.size():
		if index % WIDE >= 10:
			map.tiles[index] = 1
	# Worked out from the tiles before.
	map.cells.clear()
	map.beside.clear()
	map.open_sea.clear()
	map.index_key = Vector2i(-1, -1)
	map.control_key = Vector3i(-1, -1, -1)
	_obey(core, 0)
	Classes.start(core.content, core.state)
	for region: RegionMap.Region in map.list:
		var mood: ClassMood = Classes.fresh(core.content, "", "commoners")
		mood.happiness = 10
		mood.rebellion = Classes.FULL_REBELLION
		region.moods["commoners"] = mood
	return core


func _later(core: GameCore, months: int) -> void:
	core.state.turn += months


func test_another_rises_after_a_year_but_no_more_than_three() -> void:
	var core: GameCore = _two_lands()
	_month(core)
	assert_eq(Rebellions.all_against(core.state, 0).size(), 1)
	assert_eq(Rebellions.may_break_out(core.content, core.state, 0), 12)
	_later(core, 11)
	_month(core)
	assert_eq(Rebellions.all_against(core.state, 0).size(), 1, "not yet")
	_later(core, 1)
	_month(core)
	var all: Array[PlayerState] = Rebellions.all_against(core.state, 0)
	assert_eq(all.size(), 2, "the other region rises too")
	assert_ne(all[0].rebellion.place, all[1].rebellion.place)
	assert_lt(all[0].rebellion.began, all[1].rebellion.began, "the oldest first")
	assert_false(Relations.at_war(core.content, core.state, all[0].id, all[1].id), "they leave each other alone")
	_later(core, 12)
	_slaves(core, 60, 0)
	_month(core)
	assert_eq(Rebellions.all_against(core.state, 0).size(), 3)
	assert_eq(Rebellions.may_break_out(core.content, core.state, 0), -1, "three at most")
	_later(core, 40)
	core.state.players[0].moods["soldiers"] = core.state.players[0].moods["slaves"]
	_month(core)
	assert_lte(Rebellions.all_against(core.state, 0).size(), 3)


func test_the_calm_begins_when_the_last_is_over() -> void:
	var core: GameCore = _two_lands()
	_month(core)
	_later(core, 12)
	_month(core)
	var all: Array[PlayerState] = Rebellions.all_against(core.state, 0)
	Rebellions._end(core.content, core.state, all[0], Rebellions.BEATEN)
	assert_eq(core.state.players[0].calm_until, 0, "the other goes on")
	Rebellions._end(core.content, core.state, all[1], Rebellions.BEATEN)
	assert_eq(core.state.players[0].calm_until, core.state.turn + 6)


func test_unrest_spreads_the_longer_it_lasts() -> void:
	var core: GameCore = _land()
	_risen(core)
	var began: int = core.state.turn
	for expected: Vector2i in [Vector2i(5, 0), Vector2i(6, 5), Vector2i(7, 10), Vector2i(15, 50), Vector2i(40, 50)]:
		core.state.turn = began + expected.x
		assert_eq(Rebellions.boldness(core.content, core.state, core.state.players[0]), expected.y, "after %d months" % expected.x)
	assert_eq(Rebellions.boldness(core.content, core.state, core.state.players[1]), 0)
	core.state.turn = began + 6
	assert_false(DictRead.get_bool(_find(_month(core), GameEvent.REBELLION_LASTS).data, "raids"), "the player is told")
	GiveInCommand.create(0, Rebellions.against(core.state, 0).id).apply(core.content, core.state)
	assert_eq(core.state.players[0].bold, 10, "only what giving in brings stays")


func test_after_a_year_they_raid_the_region_beside_and_grow_further() -> void:
	var core: GameCore = _two_lands()
	core.state.worlds[0].regions.list[1].moods.clear()
	_month(core)
	var seat: PlayerState = Rebellions.against(core.state, 0)
	assert_eq(seat.rebellion.place, Vector2i(0, 0))
	assert_eq(Rebellions.most_of(core.content, core.state, seat), 300)
	var early: Array[GameEvent] = RebelMoves.month_passed(core.content, core.state)
	assert_null(_find(early, GameEvent.REBELS_PLUNDERED))
	_later(core, 12)
	assert_eq(Rebellions.most_of(core.content, core.state, seat), 400)
	var raids: int = 0
	for _count: int in 12:
		for army: ArmyState in core.state.armies_of(seat.id, true):
			army.rest(core.content)
		for event: GameEvent in RebelMoves.month_passed(core.content, core.state):
			raids += 1 if event.type == GameEvent.REBELS_PLUNDERED else 0
		_later(core, 1)
	assert_between(raids, 1, 3, "one band every five months")


func test_giving_in_to_one_of_several() -> void:
	var core: GameCore = _two_lands()
	_month(core)
	var cheat: DebugCommand = DebugCommand.create(0, "rebellion")
	cheat.def_id = "older"
	cheat.army_id = _army(core, 0, Vector2i(7, 4), 1).id
	cheat.apply(core.content, core.state)
	_month(core)
	var all: Array[PlayerState] = Rebellions.all_against(core.state, 0)
	assert_eq(all.size(), 2)
	assert_true(GiveInCommand.create(0, all[1].id).validate(core.content, core.state).ok)
	GiveInCommand.create(0, all[1].id).apply(core.content, core.state)
	assert_eq(Rebellions.all_against(core.state, 0), [all[0]] as Array[PlayerState])
	assert_false(GiveInCommand.create(0, all[1].id).validate(core.content, core.state).ok, "over")

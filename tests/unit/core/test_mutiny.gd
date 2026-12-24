extends GutTest
## The soldiers' rebellion ([Mutiny]): who goes, fights for garrisons, plunder, deserters, giving up, winning and raids.

const WIDE: int = 20
const HIGH: int = 9
const HERE: Vector2i = Vector2i(0, 0)

var core: GameCore


## Plains in two regions, left (columns 0 to 11) and right, all controlled by player 0, whose home, a town, stands in the left one;
## a village (left) and a farm (right) lie open.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _row: int in HIGH:
		rows.append("p".repeat(WIDE))
	core = TestFixtures.arena(rows)
	var map: RegionMap = RegionMap.new()
	map.width = WIDE
	map.tiles.resize(WIDE * HIGH)
	for index: int in WIDE * HIGH:
		map.tiles[index] = 0 if index % WIDE < 12 else 1
	for middle: Vector2i in [Vector2i(3, 4), Vector2i(16, 4)]:
		var region: RegionMap.Region = RegionMap.Region.new()
		region.centre = middle
		region.middle = middle
		region.land = 90
		map.list.append(region)
	map.fit(core.state.players.size())
	core.state.worlds[0].regions = map
	core.state.regions = true
	Population.start(core.content, core.state)
	core.state.armies.clear()
	core.state.players[0].home_site = TestFixtures.add_site(core, "town", Vector2i(3, 4), 0).id
	TestFixtures.add_site(core, "village", Vector2i(8, 7), 0)
	TestFixtures.add_site(core, "farm", Vector2i(16, 4), 0)
	map.list[0].free["human"] = 200
	map.list[1].free["human"] = 100
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(WIDE * HIGH)
		levels.fill(100 if id == 0 else 0)
		map.set_strength(id, levels)
	Classes.start(core.content, core.state)
	for player: PlayerState in core.state.players:
		player.ruler = PlayerState.UNKNOWN_RULER
		for good: String in ["gold", "food", "wood", "stone"]:
			player.resources[good] = 1000


func _army(cell: Vector2i, units: Dictionary[String, int], player: int = 0) -> ArmyState:
	return TestFixtures.add_army(core, player, cell, units)


func _furious(happiness: int = 10) -> void:
	var mood: ClassMood = Classes.fresh(core.content, "", "soldiers")
	mood.happiness = happiness
	mood.rebellion = Classes.FULL_REBELLION
	core.state.players[0].moods["soldiers"] = mood


func _month() -> Array[GameEvent]:
	return Rebellions.month_passed(core.content, core.state, [])


func _find(events: Array[GameEvent], type: String) -> GameEvent:
	for event: GameEvent in events:
		if event.type == type:
			return event
	return null


func _seat() -> PlayerState:
	return Rebellions.against(core.state, 0)


func _soldiers(player: int) -> int:
	var count: int = 0
	for army: ArmyState in core.state.armies_of(player, true):
		count += Mutiny.soldiers_of(core.content, army).size()
	return count


func test_garrisons_go_first_and_nobody_gets_lost() -> void:
	for game_seed: int in 6:
		before_each()
		core.state.rng = GameRng.from_seed(game_seed)
		var led: ArmyState = _army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 70})
		var garrison: ArmyState = _army(Vector2i(8, 7), {"dawn_archer": 30})
		_furious()
		var told: GameEvent = _find(_month(), GameEvent.REBELLION_STARTED)
		assert_eq([told.data["class"], told.data["region"]], ["soldiers", 0])
		var gone: int = 100 - _soldiers(0)
		assert_between(gone, 10, 30, "10 to 30 percent")
		assert_eq(DictRead.get_int(told.data, "count"), gone)
		assert_eq(Rebellions.fighters_of(core.state, _seat().id), gone, "one of them leads each band")
		assert_gt((30 - garrison.units.size()) / 30.0, (71 - led.units.size()) / 70.0 * 2.0, "mostly from the garrison")
		assert_not_null(led.commander(), "commanders do not join")
		assert_not_null(core.state.get_site(_seat().rebellion.camp))


func test_mercenaries_rebel_too_but_slaves_and_the_few_do_not() -> void:
	_army(Vector2i(3, 6), {"captain": 1, "sellsword": 40, "slave": 40})
	_furious()
	_month()
	for army: ArmyState in core.state.armies_of(_seat().id):
		for unit: UnitState in army.units:
			assert_ne(unit.def_id, "slave")
	before_each()
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 33})
	_furious()
	assert_null(_find(_month(), GameEvent.REBELLION_STARTED), "fewer than ten would rise")
	_army(Vector2i(4, 6), {"dawn_swordsman": 1})
	assert_not_null(_find(_month(), GameEvent.REBELLION_STARTED))


func test_the_order_is_slaves_soldiers_commoners() -> void:
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 60, "slave": 20})
	_furious()
	var angry: ClassMood = Classes.fresh(core.content, "", "commoners")
	angry.happiness = 5
	angry.rebellion = Classes.FULL_REBELLION
	core.state.worlds[0].regions.list[0].moods["commoners"] = angry
	assert_eq(DictRead.get_string(_find(_month(), GameEvent.REBELLION_STARTED).data, "class"), "soldiers")
	before_each()
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 60, "slave": 20})
	_furious()
	core.state.players[0].moods["slaves"] = Classes.fresh(core.content, "", "slaves")
	core.state.players[0].moods["slaves"].rebellion = Classes.FULL_REBELLION
	assert_eq(DictRead.get_string(_find(_month(), GameEvent.REBELLION_STARTED).data, "class"), "slaves")


func test_they_fight_for_their_garrison_from_within() -> void:
	var tower: SiteState = TestFixtures.add_site(core, "guard_tower", Vector2i(10, 2), 0)
	_army(Vector2i(10, 2), {"dawn_swordsman": 30})
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 70})
	_furious()
	core.state.rng = GameRng.from_seed(4)
	var kind: RebellionsDef.Kind = core.content.rebellions.kinds["soldiers"]
	var going: Dictionary[int, int] = Mutiny._who_goes(core.content, core.state, 0, 0, kind.joins.y)
	var most: int = 0
	for army_id: int in going:
		most = maxi(most, going[army_id])
	assert_eq(most, 18, "sixty percent of the garrison")
	var tries: int = 0
	while core.state.attacking_armies().is_empty() and tries < 20:
		before_each()
		tower = TestFixtures.add_site(core, "guard_tower", Vector2i(10, 2), 0)
		_army(Vector2i(10, 2), {"dawn_swordsman": 30})
		_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 70})
		core.state.rng = GameRng.from_seed(tries)
		_furious()
		_month()
		tries += 1
	var attackers: Array[ArmyState] = core.state.attacking_armies()
	assert_false(attackers.is_empty(), "strong enough at last")
	assert_true(attackers[0].attack_target.equals(tower.pos))
	assert_eq(Battle.Setting.at(core.content, core.state, tower.pos, attackers).layout_id, "", "no walls between them")
	assert_eq(Battle.Setting.at(core.content, core.state, tower.pos, [_army(Vector2i(11, 2), {"captain": 1}, 1)] as Array[ArmyState]).layout_id, "guard_tower", "but against others")
	_month()
	assert_true(_seat().rebellion.inside.is_empty(), "only at once")


func test_unhappy_soldiers_desert_happy_ones_stay() -> void:
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 90})
	_furious()
	_month()
	var before: int = _soldiers(0)
	assert_gt(Rebellions.joining(core.content, core.state, _seat()), 0)
	var told: GameEvent = _find(_month(), GameEvent.SOLDIERS_DESERTED)
	assert_not_null(told)
	assert_eq(_soldiers(0), before - DictRead.get_int(told.data, "count"))
	core.state.players[0].moods["soldiers"].happiness = 55
	assert_eq(Rebellions.joining(core.content, core.state, _seat()), 0)
	assert_null(_find(_month(), GameEvent.SOLDIERS_DESERTED), "paid and content")


func test_they_never_negotiate_and_settle_when_beaten() -> void:
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 60, "sellsword": 60})
	_furious()
	_month()
	var seat: PlayerState = _seat()
	assert_string_contains(GiveInCommand.create(0, seat.id).validate(core.content, core.state).reason, "do not negotiate")
	var hired: int = 0
	var all: int = 0
	for army: ArmyState in core.state.armies_of(seat.id, true):
		for unit: UnitState in army.units:
			all += 1
			hired += 1 if unit.def_id == "sellsword" else 0
	assert_gt(hired, 0)
	var free: int = core.state.worlds[0].regions.list[0].free["human"]
	Rebellions._end(core.content, core.state, seat, Rebellions.BEATEN)
	assert_eq(core.state.worlds[0].regions.list[0].free["human"], free + all - hired, "mercenaries leave for good")
	assert_eq(core.state.players[0].moods["soldiers"].rebellion, 0)
	assert_eq(core.state.players[0].calm_until, core.state.turn + 6)


func test_they_plunder_open_sites_on_the_way() -> void:
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 60})
	_furious()
	_month()
	var seat: PlayerState = _seat()
	var band: ArmyState = _army(Vector2i(15, 4), {"rebel_leader": 1, "dawn_archer": 9}, seat.id)
	var robbed: Dictionary[int, bool] = {}
	var told: Array[GameEvent] = Mutiny.plunder(core.content, core.state, seat, band, robbed)
	assert_eq(told[0].type, GameEvent.REBELS_PLUNDERED)
	assert_eq([core.state.players[0].resources["gold"], core.state.players[0].resources["food"]], [990, 990])
	assert_true(Mutiny.plunder(core.content, core.state, seat, band, robbed).is_empty(), "once a month")
	_army(Vector2i(16, 4), {"dawn_archer": 1})
	assert_true(Mutiny.plunder(core.content, core.state, seat, band, {}).is_empty(), "not where troops stand")


func test_soldiers_who_win_make_no_peace_and_raid_the_region_beside() -> void:
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 60})
	_furious()
	_month()
	var seat: PlayerState = _seat()
	for army: ArmyState in core.state.armies_of(0, true):
		core.state.remove_army(army.id)
	core.state.players[0].moods.erase("soldiers")
	Rebellions._break_free(core.content, core.state, seat, Rebellions.WON)
	assert_eq(Relations.level(core.content, core.state, 0, seat.id), Relations.IRREDEEMABLE)
	assert_true(Relations.at_war(core.content, core.state, 0, seat.id))
	_army(Vector2i(9, 4), {"rebel_leader": 1, "dawn_archer": 12}, seat.id)
	var gold: int = core.state.players[0].resources["gold"]
	var raids: int = 0
	for month: int in 12:
		for event: GameEvent in RebelMoves.month_passed(core.content, core.state):
			if event.type == GameEvent.REBELS_PLUNDERED:
				raids += 1
				assert_gt(core.state.turn, 3, "not at once")
		core.state.turn += 1
		for army: ArmyState in core.state.armies_of(seat.id, true):
			army.rest(core.content)
	assert_between(raids, 1, 3)
	assert_lt(core.state.players[0].resources["gold"], gold)


func test_months_run_on_and_the_game_is_saved() -> void:
	var army: ArmyState = _army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 60, "sellsword": 20})
	_army(Vector2i(8, 7), {"dawn_archer": 20})
	_army(Vector2i(19, 0), {"captain": 1}, 1)
	var cheat: DebugCommand = DebugCommand.create(0, "rebellion")
	cheat.army_id = army.id
	cheat.def_id = "soldiers"
	assert_true(CommandCodec.from_dict(cheat.to_dict()).validate(core.content, core.state).ok)
	cheat.apply(core.content, core.state)
	var broke: bool = false
	for _count: int in 30:
		for event: GameEvent in core.submit(EndTurnCommand.create(core.state.current().id)).events:
			broke = broke or event.type == GameEvent.REBELLION_STARTED
		var data: Dictionary = JSON.parse_string(JSON.stringify(core.state.to_dict()))
		assert_eq(GameState.from_dict(data).checksum(), core.state.checksum())
	assert_true(broke)


func test_it_is_over_when_the_last_of_them_is_gone() -> void:
	_army(Vector2i(3, 6), {"captain": 1, "dawn_swordsman": 60})
	_furious()
	_month()
	var seat: PlayerState = _seat()
	for army: ArmyState in core.state.armies_of(seat.id, true):
		core.state.remove_army(army.id)
	assert_eq(DictRead.get_string(_find(_month(), GameEvent.REBELLION_ENDED).data, "outcome"), Rebellions.BEATEN, "an empty camp rebels no more")

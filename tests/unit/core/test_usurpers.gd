extends GutTest
## The leaders' rebellion ([Usurpers]): who rises and who follows, hired men, the region they take, the march on the home, winning the
## throne, giving in, prisoners, execution and mercy, and the loyalty of leaders and soldiers. Numbers: data/rebellions.json, kind "leaders".

const WIDE: int = 36
const HIGH: int = 9

var core: GameCore
var kind: RebellionsDef.Kind
var ruler: PlayerState
var home: SiteState


## Plains in three regions of 12 columns. Player 0 rules the first two: their home and a village in the first, a town and a farm in the second.
## Their ruler stands at home; a captain with 40 militia stands in the second region.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _row: int in HIGH:
		rows.append("p".repeat(WIDE))
	core = TestFixtures.arena(rows)
	kind = core.content.rebellions.kinds["leaders"]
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
	home = TestFixtures.add_site(core, "villa", Vector2i(3, 4), 0)
	core.state.players[0].home_site = home.id
	TestFixtures.add_site(core, "village", Vector2i(8, 7), 0)
	TestFixtures.add_site(core, "town", Vector2i(16, 2), 0)
	TestFixtures.add_site(core, "farm", Vector2i(20, 6), 0)
	ruler = core.state.players[0]
	for index: int in 3:
		map.list[index].free = {"human": 300}
		map.list[index].elites = {}
	for id: int in core.state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(WIDE * HIGH)
		for tile: int in levels.size():
			levels[tile] = 100 if id == 0 and tile % WIDE < 24 else 0
		map.set_strength(id, levels)
	for player: PlayerState in core.state.players:
		for good: String in ["gold", "food", "wood", "stone"]:
			player.resources[good] = 5000
	var court: ArmyState = _army("dawn_herald", Vector2i(3, 4), 10)
	_army("captain", Vector2i(14, 5), 40)
	Classes.start(core.content, core.state)
	ruler.ruler = court.leader_id
	ruler.moods[ClassesDef.LEADERS] = Classes.fresh(core.content, ruler.faction_id, ClassesDef.LEADERS)
	ruler.moods[ClassesDef.SOLDIERS] = Classes.fresh(core.content, ruler.faction_id, ClassesDef.SOLDIERS)


func _army(leader: String, cell: Vector2i, militia: int) -> ArmyState:
	var army: ArmyState = Builders.raise(core.content, core.state, WorldPos.at(0, cell), 0, core.content.get_unit(leader))
	for _i: int in militia:
		army.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("militia")))
	army.rest(core.content)
	return army


func _leader(index: int = 0) -> UnitState:
	return Classes.leaders_of(core.content, core.state, 0)[index]


func _furious() -> void:
	ruler.moods[ClassesDef.LEADERS].rebellion = Classes.FULL_REBELLION
	ruler.moods[ClassesDef.LEADERS].happiness = 0
	_leader().loyalty = 0


func _risen() -> PlayerState:
	_furious()
	Rebellions.month_passed(core.content, core.state, [])
	return Rebellions.against(core.state, 0)


## One month of theirs: battles ordered before, then they move, then the rebellion goes on.
func _month() -> Array[GameEvent]:
	var events: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, core.state)
	core.state.turn += 1
	for army: ArmyState in core.state.armies.values():
		army.rest(core.content)
	events.append_array(RebelMoves.month_passed(core.content, core.state))
	events.append_array(Rebellions.month_passed(core.content, core.state, []))
	events.append_array(VictoryRules.check(core.content, core.state, events))
	return events


func _find(events: Array[GameEvent], type: String) -> Array[GameEvent]:
	return events.filter(func(event: GameEvent) -> bool: return event.type == type)


func _troops(army: ArmyState) -> int:
	return army.units.filter(func(unit: UnitState) -> bool: return not core.content.get_unit(unit.def_id).commander).size()


func test_only_the_disloyal_rise_and_never_the_ruler() -> void:
	ruler.moods[ClassesDef.LEADERS].rebellion = Classes.FULL_REBELLION
	_leader().loyalty = 60
	assert_null(Usurpers.head(core.content, core.state, 0), "80% only")
	_leader().loyalty = 50
	assert_eq(Usurpers.head(core.content, core.state, 0), _leader())
	core.state.remove_army(Usurpers.army_of(core.state, 0, _leader().id).id)
	assert_null(Usurpers.head(core.content, core.state, 0), "only the ruler is left")


func test_the_unhappier_and_the_less_loyal_the_more_follow() -> void:
	var mood: ClassMood = ruler.moods[ClassesDef.SOLDIERS]
	for case: Vector3i in [Vector3i(100, 100, 70), Vector3i(0, 0, 100), Vector3i(50, 50, 85), Vector3i(100, 0, 85)]:
		mood.happiness = case.x
		mood.loyalty = case.y
		assert_eq(Usurpers.following(core.content, ruler), case.z)


func test_the_chief_takes_the_next_region_with_a_town_and_part_of_his_army() -> void:
	ruler.moods[ClassesDef.SOLDIERS].happiness = 50
	ruler.moods[ClassesDef.SOLDIERS].loyalty = 50
	var chief: UnitState = _leader()
	var before: ArmyState = Usurpers.army_of(core.state, 0, chief.id)
	var seat: PlayerState = _risen()
	assert_eq(seat.rebellion.class_id, "leaders")
	assert_eq(seat.rebellion.place, Vector2i(0, 1))
	assert_false(Usurpers.bare(core.state, seat))
	var band: ArmyState = Usurpers.army_of(core.state, seat.id, chief.id)
	assert_eq(_troops(band), 34, "85% of forty")
	assert_eq(_troops(before), 6)
	assert_true(before.leaderless())
	assert_eq(core.state.get_site(seat.rebellion.camp).pos.cell, band.pos.cell, "he makes the camp")
	assert_eq(core.state.site_at(WorldPos.at(0, Vector2i(16, 2))).owner, seat.id, "the town")
	assert_eq(home.owner, 0)
	var control: int = RegionControl.control_of(core.content, core.state, seat.id, 0, 1)
	if core.state.site_at(WorldPos.at(0, Vector2i(20, 6))).owner == seat.id:
		assert_eq(control, 100, "the farm went with him too: nobody else is strong there")
	else:
		assert_between(control, 30, 70, "the town counts for much")


func test_too_few_soldiers_are_filled_up_with_hired_men() -> void:
	var army: ArmyState = Usurpers.army_of(core.state, 0, _leader().id)
	army.units = army.units.slice(0, 1)
	ruler.moods[ClassesDef.LEADERS].wealth = 20 * 100 * Classes.FINE
	assert_eq(Usurpers.wealth_of(core.content, core.state, ruler), 20)
	var seat: PlayerState = _risen()
	assert_eq(Rebellions.fighters_of(core.state, seat.id), 21, "all their gold")
	assert_eq(ruler.moods[ClassesDef.LEADERS].wealth, 0)
	before_each()
	army = Usurpers.army_of(core.state, 0, _leader().id)
	army.units = army.units.slice(0, 1)
	ruler.moods[ClassesDef.LEADERS].wealth = 90 * 100 * Classes.FINE
	assert_eq(Rebellions.fighters_of(core.state, _risen().id), 31, "half of the sixty he can lead")
	assert_eq(ruler.moods[ClassesDef.LEADERS].wealth, 60 * 100 * Classes.FINE)


func test_others_join_from_seventy_percent_on_and_traitors_always() -> void:
	var second: UnitState = _army("captain", Vector2i(6, 1), 20).commander()
	var third: UnitState = _army("captain", Vector2i(6, 7), 20).commander()
	var fourth: UnitState = _army("captain", Vector2i(10, 4), 20).commander()
	second.loyalty = 65
	third.loyalty = 66
	fourth.loyalty = 90
	fourth.traits["traitorous"] = Traits.FOREVER
	var seat: PlayerState = _risen()
	assert_eq(seat.rebellion.leaders.size(), 3)
	assert_has(seat.rebellion.leaders, second.id)
	assert_does_not_have(seat.rebellion.leaders, third.id, "68%")
	assert_has(seat.rebellion.leaders, fourth.id)
	assert_eq(Classes.leaders_of(core.content, core.state, 0), [third] as Array[UnitState])


func test_a_leader_in_the_rulers_army_takes_only_his_part() -> void:
	var court: ArmyState = Usurpers.army_of(core.state, 0, ruler.ruler)
	var lonely: ArmyState = Usurpers.army_of(core.state, 0, _leader().id)
	court.units.append(lonely.commander())
	core.state.remove_army(lonely.id)
	for _i: int in 130:
		court.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("militia")))
	ruler.moods[ClassesDef.SOLDIERS].happiness = 0
	ruler.moods[ClassesDef.SOLDIERS].loyalty = 0
	var seat: PlayerState = _risen()
	assert_eq(_troops(core.state.armies_of(seat.id)[0]), 60, "he led sixty of a hundred and forty")
	assert_eq(_troops(court), 80)
	assert_false(court.leaderless())
	assert_eq(Classes.ruler_of(core.state, 0).def_id, "dawn_herald")


func test_leaders_rise_before_all_others() -> void:
	var angry: ClassMood = Classes.fresh(core.content, "", "commoners")
	angry.happiness = 0
	angry.rebellion = Classes.FULL_REBELLION
	core.state.worlds[0].regions.list[0].moods["commoners"] = angry
	assert_eq(_risen().rebellion.class_id, "leaders")
	assert_eq(Rebellions.all_against(core.state, 0).size(), 1)


func test_without_another_region_they_camp_at_the_edge_of_the_home() -> void:
	core.state.site_at(WorldPos.at(0, Vector2i(16, 2))).owner = GameState.NOBODY
	var seat: PlayerState = _risen()
	assert_eq(seat.rebellion.place, Vector2i(0, 0))
	assert_true(Usurpers.bare(core.state, seat))
	assert_eq(core.state.sites_of(seat.id).size(), 1, "only the camp")
	assert_gt(core.state.get_site(seat.rebellion.camp).pos.cell.x, 9)
	assert_gt(Rebellions.price_of(core.content, core.state, seat)["gold"], 200)
	var gold: int = ruler.resources["gold"]
	var fighters: int = Rebellions.fighters_of(core.state, seat.id)
	assert_true(core.submit(GiveInCommand.create(0, seat.id)).ok)
	assert_lt(ruler.resources["gold"], gold)
	assert_eq(Classes.leaders_of(core.content, core.state, 0).size(), 1, "he serves again")
	assert_eq(_troops(Usurpers.army_of(core.state, 0, _leader().id)), fighters - 1, "with his army")
	assert_null(Rebellions.against(core.state, 0))
	assert_eq(core.state.sites_of(seat.id).size(), 0)


func test_strong_enough_they_march_and_take_the_throne() -> void:
	home.def_id = "village"
	core.state.remove_army(Usurpers.army_of(core.state, 0, ruler.ruler).id)
	_army("captain", Vector2i(5, 1), 0).commander().loyalty = 100
	var old: ArmyState = _army("dawn_herald", Vector2i(10, 1), 1)
	ruler.ruler = old.leader_id
	var seat: PlayerState = _risen()
	var held: Array[int] = []
	var won: Array[GameEvent] = []
	for _i: int in 20:
		var events: Array[GameEvent] = _month()
		for event: GameEvent in _find(events, GameEvent.THRONE_HELD):
			held.append(DictRead.get_int(event.data, "months"))
		won.append_array(_find(events, GameEvent.USURPED))
		if not won.is_empty():
			break
	assert_eq(held, [2, 1] as Array[int])
	assert_eq(won.size(), 1)
	assert_true(seat.eliminated)
	assert_eq(home.owner, 0, "the faction goes on")
	assert_eq(core.state.sites_of(seat.id).size(), 0)
	assert_eq(core.state.armies_of(seat.id, true).size(), 0)
	assert_eq(Classes.ruler_of(core.state, 0).def_id, "captain")
	assert_false(ruler.eliminated)
	assert_true(old.leaderless(), "the old ruler is dead")
	assert_eq(ruler.calm_until, core.state.turn + core.content.rebellions.calm)
	assert_true(core.submit(EndReignCommand.create(0)).ok)
	assert_true(core.state.is_over())
	assert_eq(core.state.victory, Usurpers.VICTORY)


func test_the_throne_is_theirs_at_once_when_the_ruler_dies() -> void:
	var seat: PlayerState = _risen()
	home.owner = seat.id
	assert_eq(_find(Rebellions.month_passed(core.content, core.state, []), GameEvent.THRONE_HELD).size(), 1)
	core.state.remove_army(Usurpers.army_of(core.state, 0, ruler.ruler).id)
	assert_eq(_find(Rebellions.month_passed(core.content, core.state, []), GameEvent.USURPED).size(), 1)
	assert_eq(home.owner, 0)


func test_taking_the_home_back_starts_the_count_anew() -> void:
	var seat: PlayerState = _risen()
	home.owner = seat.id
	Rebellions.month_passed(core.content, core.state, [])
	Rebellions.month_passed(core.content, core.state, [])
	assert_eq(seat.rebellion.holding, 2)
	home.owner = 0
	Rebellions.month_passed(core.content, core.state, [])
	assert_eq(seat.rebellion.holding, 0)


func test_whoever_loses_everything_is_followed_by_the_usurper() -> void:
	var seat: PlayerState = _risen()
	for site: SiteState in core.state.sites_of(0).duplicate():
		site.owner = 1
	for army: ArmyState in core.state.armies_of(0, true).duplicate():
		core.state.remove_army(army.id)
	var events: Array[GameEvent] = VictoryRules.check(core.content, core.state, [GameEvent.make(GameEvent.ARMY_DESTROYED, {"owner": 0})])
	assert_eq(_find(events, GameEvent.USURPED).size(), 1)
	assert_eq(_find(events, GameEvent.PLAYER_ELIMINATED).size(), 0)
	assert_true(seat.eliminated)


func test_beaten_leaders_are_prisoners_and_soldiers_go_home() -> void:
	var chief: UnitState = _leader()
	var seat: PlayerState = _risen()
	var people: int = Housing.people_in(core.content, core.state, seat.rebellion.place)
	var band: ArmyState = Usurpers.army_of(core.state, seat.id, chief.id)
	band.units = band.units.slice(0, 5)
	seat.rebellion.start = 1000
	var events: Array[GameEvent] = Rebellions.month_passed(core.content, core.state, [])
	assert_eq(DictRead.get_string(_find(events, GameEvent.REBELLION_ENDED)[0].data, "outcome"), "beaten")
	assert_eq(ruler.prisoners, [chief] as Array[UnitState])
	assert_between(Housing.people_in(core.content, core.state, Vector2i(0, 1)) - people, 4, 20)
	assert_eq(ruler.moods[ClassesDef.LEADERS].rebellion, 0)


func test_without_leaders_the_others_give_up() -> void:
	var chief: UnitState = _leader()
	var seat: PlayerState = _risen()
	var band: ArmyState = Usurpers.army_of(core.state, seat.id, chief.id)
	band.units.erase(chief)
	band.leader_id = 0
	assert_eq(_find(Rebellions.month_passed(core.content, core.state, []), GameEvent.REBELLION_ENDED).size(), 1)
	assert_true(ruler.prisoners.is_empty(), "the dead are nobody's prisoners")


func test_an_execution_frightens_the_others() -> void:
	var loyal: UnitState = _leader()
	loyal.loyalty = 60
	var prisoner: UnitState = UnitState.create(core.state.new_id(), core.content.get_unit("captain"))
	ruler.prisoners = [prisoner]
	assert_false(core.submit(JudgeCommand.create(0, loyal.id, false)).ok)
	assert_true(core.submit(JudgeCommand.create(0, prisoner.id, false)).ok)
	assert_eq(loyal.loyalty, 60 - kind.fear)
	assert_true(ruler.prisoners.is_empty())
	assert_eq(Classes.leaders_of(core.content, core.state, 0).size(), 1)


func test_mercy_makes_them_loyal_or_traitors() -> void:
	var seen: Dictionary[String, int] = {}
	for _i: int in 40:
		var prisoner: UnitState = UnitState.create(core.state.new_id(), core.content.get_unit("captain"))
		ruler.prisoners = [prisoner]
		var told: CommandResult = core.submit(JudgeCommand.create(0, prisoner.id, true))
		var given: String = DictRead.get_string(told.events[0].data, "trait")
		seen[given] = (seen[given] if seen.has(given) else 0) + 1
		assert_eq(prisoner.traits.keys(), [given])
		assert_eq(Classes.loyalty_of(core.content, prisoner), 100 if given == "change_of_heart" else kind.pardoned)
		assert_eq(Usurpers.army_of(core.state, 0, prisoner.id).pos.cell, home.pos.cell)
	assert_eq(seen.size(), 2)
	assert_gt(seen["traitorous"], 9)
	assert_gt(seen["change_of_heart"], 9)
	assert_eq(ruler.traitors, seen["traitorous"])
	assert_eq(Rebellions.boldness(core.content, core.state, ruler), seen["traitorous"] * core.content.rebellions.treachery)


func test_a_change_of_heart_lasts() -> void:
	var leader: UnitState = _leader()
	leader.traits["change_of_heart"] = Traits.FOREVER
	leader.loyalty = 3
	ruler.moods[ClassesDef.LEADERS].rebellion = Classes.FULL_REBELLION
	assert_eq(Classes.risk_of(core.content, ruler.moods[ClassesDef.LEADERS], leader), 0)
	assert_null(Usurpers.head(core.content, core.state, 0))


func test_given_a_region_they_keep_peace_for_two_years() -> void:
	var seat: PlayerState = _risen()
	home.owner = seat.id
	assert_true(Rebellions.price_of(core.content, core.state, seat).is_empty(), "the region is the price")
	var gold: int = ruler.resources["gold"]
	assert_true(core.submit(GiveInCommand.create(0, seat.id)).ok)
	assert_eq(ruler.resources["gold"], gold)
	assert_eq(home.owner, 0, "they leave the home")
	for cell: Vector2i in [Vector2i(16, 2), Vector2i(20, 6)]:
		assert_eq(core.state.site_at(WorldPos.at(0, cell)).owner, seat.id)
	assert_eq(RegionControl.control_of(core.content, core.state, 0, 0, 1), 0)
	assert_eq(Relations.level(core.content, core.state, 0, seat.id), Relations.NEUTRAL)
	assert_null(Rebellions.against(core.state, 0))
	assert_eq(ruler.bold, core.content.rebellions.bold)
	core.state.turn += kind.peace - 1
	assert_eq(_find(Rebellions.month_passed(core.content, core.state, []), GameEvent.PEACE_OVER).size(), 0)
	core.state.turn += 1
	assert_eq(_find(Rebellions.month_passed(core.content, core.state, []), GameEvent.PEACE_OVER).size(), 1)
	assert_true(Relations.at_war(core.content, core.state, 0, seat.id))


func test_free_lords_take_land_nobody_holds() -> void:
	var seat: PlayerState = _risen()
	var farm: SiteState = TestFixtures.add_site(core, "farm", Vector2i(27, 4), GameState.NOBODY)
	core.submit(GiveInCommand.create(0, seat.id))
	for _i: int in 10:
		_month()
	assert_eq(farm.owner, seat.id)
	assert_eq(core.state.site_at(WorldPos.at(0, Vector2i(8, 7))).owner, 0, "not what is their old ruler's")


func test_the_loyalty_of_the_class_is_the_one_in_the_middle() -> void:
	var leaders: Array[UnitState] = []
	assert_eq(Classes.leaders_loyalty(core.content, leaders), -1)
	for loyalty: int in [90, 10, 40]:
		var unit: UnitState = UnitState.create(core.state.new_id(), core.content.get_unit("captain"))
		unit.loyalty = loyalty
		leaders.append(unit)
	assert_eq(Classes.leaders_loyalty(core.content, leaders), 40)
	leaders.pop_back()
	assert_eq(Classes.leaders_loyalty(core.content, leaders), 50)


func test_soldiers_grow_loyal_with_pay_and_lose_it_without() -> void:
	var mood: ClassMood = ruler.moods[ClassesDef.SOLDIERS]
	mood.wealth = 0
	mood.happiness = 60
	assert_eq(Classes.soldier_loyalty_reasons(core.content, ruler, mood)[0].points, 1)
	ruler.paid = 50
	mood.happiness = 20
	var points: int = 0
	for reason: Classes.Reason in Classes.soldier_loyalty_reasons(core.content, ruler, mood):
		points += reason.points
	assert_eq(points, -3)
	Classes.month_passed(core.content, core.state, [])
	assert_eq(ruler.moods[ClassesDef.SOLDIERS].loyalty, 47)


func test_it_is_saved() -> void:
	var seat: PlayerState = _risen()
	seat.rebellion.marching = true
	ruler.prisoners = [UnitState.create(core.state.new_id(), core.content.get_unit("captain"))]
	ruler.traitors = 2
	var copy: GameState = GameState.from_dict(DictRead.get_dict({"state": JSON.parse_string(JSON.stringify(core.state.to_dict()))}, "state"))
	assert_eq(copy.players[seat.id].rebellion.to_dict(), seat.rebellion.to_dict())
	assert_eq(copy.players[0].prisoners[0].id, ruler.prisoners[0].id)
	assert_eq(copy.players[0].traitors, 2)


func test_whole_months_run() -> void:
	_furious()
	ruler.is_ai = true
	core.state.players[1].is_ai = true
	for _i: int in 30:
		ConquestBot.run_ai_turns(core)
	pass_test("no errors")

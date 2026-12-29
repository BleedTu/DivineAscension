extends GutTest
## The people a cult changes in secret ([Changing]): how many they are, what they can be told, and what happens when their ruler discovers them.

var core: GameCore
var state: GameState
var content: ContentDB
var rules: CultDef.Secrets
var region: RegionMap.Region
var place: Vector2i
var home: SiteState


## A region of player 1 on land, with 200 free people, half of whom are changing for player 0.
func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	state.fog = false
	rules = Infiltration.rules_of(content, state, 0)
	home = state.get_site(state.players[0].home_site)
	var seat: SiteState = state.get_site(state.players[1].home_site)
	place = Vector2i(seat.pos.world, state.worlds[seat.pos.world].regions.region_at(seat.pos.cell))
	region = Changing.region_of(state, place)
	region.free = {"human": 200}
	region.corruption[0] = 500
	_ruled_by(1)


func _ruled_by(player: int) -> void:
	var map: RegionMap = Population.on(state, place.x)
	for one: int in state.players.size():
		var levels: PackedByteArray = PackedByteArray()
		levels.resize(map.tiles.size())
		levels.fill(100 if one == player else 0)
		map.set_strength(one, levels)


func _deep_ones() -> int:
	var count: int = 0
	for army: ArmyState in state.armies_of(0, true):
		for unit: UnitState in army.units:
			count += 1 if content.regions.feast.is_eater(content.get_unit(unit.def_id)) or unit.def_id == "undead_servant" else 0
	return count


func _tell(what: String, site: int = -1) -> CommandResult:
	return core.submit(ChangingCommand.create(0, what, place, site))


## The Herald stands on a free tile of the region.
func _go_there() -> ArmyState:
	var army: ArmyState = state.armies_of(0).filter(func(one: ArmyState) -> bool: return Cult.cube_of(content, state, one) != null)[0]
	army.pos = WorldPos.at(place.x, region.middle)
	return army


func _tower() -> SiteState:
	var site: SiteState = SiteState.create(state.new_id(), content.get_site("guard_tower"), WorldPos.at(place.x, region.middle))
	site.owner = 1
	state.sites[site.id] = site
	return site


## Months pass until [param type] happens. Returns the event, null when it does not.
func _until(type: String) -> GameEvent:
	for _month: int in 200:
		state.turn += 1
		for event: GameEvent in Changing.month_passed(content, state):
			if event.type == type:
				return event
	return null


func test_the_corrupted_part_of_the_people_is_changing() -> void:
	assert_eq(Changing.count(region, 0), 100)
	assert_eq(Changing.count(region, 1), 0)
	assert_false(ChangingCommand.create(1, ChangingCommand.COME, place).validate(content, state).ok, "only a cult gives such orders")


func test_told_to_come_some_leave_each_month_and_are_deep_ones_at_the_dock() -> void:
	_ruled_by(-1)
	var before: int = _deep_ones()
	Changing.month_passed(content, state)
	assert_eq(region.free["human"], 200, "they hide until they are told")
	assert_true(_tell(ChangingCommand.COME).ok)
	var events: Array[GameEvent] = Changing.month_passed(content, state)
	assert_eq(events.size(), 1)
	assert_eq(events[0].type, GameEvent.CHANGING_CAME)
	assert_eq(region.free["human"], 190)
	assert_eq(_deep_ones() - before, 10)
	assert_almost_eq(Changing.count(region, 0), 90, 1)
	assert_true(state.armies_at(home.pos).any(func(army: ArmyState) -> bool: return army.owner == 0 and army.size() > 1))
	assert_true(_tell(ChangingCommand.HIDE).ok)
	Changing.month_passed(content, state)
	assert_eq(region.free["human"], 190)


func test_they_rise_beside_a_commander() -> void:
	assert_false(_tell(ChangingCommand.RISE).ok, "nobody to lead them")
	var army: ArmyState = _go_there()
	region.corruption[0] = 100
	assert_false(_tell(ChangingCommand.RISE).ok, "too few")
	region.corruption[0] = 500
	var before: int = _deep_ones()
	assert_true(_tell(ChangingCommand.RISE).ok)
	assert_eq(_deep_ones() - before, 50, "half of them")
	assert_eq(region.free["human"], 150)
	assert_false(region.corruption.has(0), "the others are ordinary people again")
	var there: int = 0
	for one: ArmyState in state.armies_at(army.pos):
		there += one.size() if one.owner == 0 else 0
	assert_eq(there, army.size() + 50)


func test_they_wreck_a_tower_that_has_to_be_repaired() -> void:
	var tower: SiteState = _tower()
	assert_true(Changing.targets(content, state, 0, place).has(tower))
	var quiet: int = Changing.risk(content, state, 0, place)
	assert_true(_tell(ChangingCommand.SABOTAGE, tower.id).ok)
	assert_eq(tower.building, rules.wreck_months)
	assert_eq(region.free["human"], 190)
	assert_gt(Changing.risk(content, state, 0, place), quiet + 20)
	tower.building = 0
	assert_false(_tell(ChangingCommand.SABOTAGE, tower.id).ok, "once a month")
	assert_false(_tell(ChangingCommand.SABOTAGE, state.players[1].home_site).ok, "not a seat")


func test_the_more_they_are_the_sooner_they_are_discovered() -> void:
	assert_eq(Changing.risk(content, state, 0, place), 5)
	region.corruption[0] = 1000
	assert_eq(Changing.risk(content, state, 0, place), 10)
	region.comes[0] = 1
	assert_eq(Changing.risk(content, state, 0, place), 15)
	_ruled_by(0)
	assert_eq(Changing.risk(content, state, 0, place), 0, "nobody looks for them on the cult's own land")


func test_a_ruler_drives_them_out_or_kills_them() -> void:
	assert_false(ChangingCommand.create(1, ChangingCommand.KILL, place, -1, 0).validate(content, state).ok, "nobody knows of them")
	assert_not_null(_until(GameEvent.CHANGING_FOUND))
	assert_eq(Changing.known_count(state, 0, place), 100)
	region.corruption[0] = 600
	assert_eq(Changing.known_count(state, 0, place), 100, "those who came later are not known")
	var before: int = _deep_ones()
	state.current_player = 1
	assert_true(core.submit(ChangingCommand.create(1, ChangingCommand.DRIVE_OUT, place, -1, 0)).ok)
	assert_eq(region.free["human"], 100)
	assert_eq(_deep_ones() - before, 100, "they go to their cult")
	assert_almost_eq(Changing.count(region, 0), 20, 1)
	region.known[0] = region.corruption[0]
	region.moods[ClassesDef.COMMONERS] = Classes.fresh(content, "dawn_covenant", ClassesDef.COMMONERS)
	assert_true(core.submit(ChangingCommand.create(1, ChangingCommand.KILL, place, -1, 0)).ok)
	assert_eq(_deep_ones() - before, 100)
	assert_false(region.corruption.has(0))
	assert_eq(region.moods[ClassesDef.COMMONERS].blows[Classes.PURGED], rules.purge_blow)


func test_computer_players_act_at_once() -> void:
	state.players[1].is_ai = true
	assert_not_null(_until(GameEvent.CHANGING_FOUND))
	assert_eq(region.free["human"], 100)
	assert_false(region.known.has(0))


func test_they_are_saved() -> void:
	region.known[0] = 300
	region.comes[0] = 1
	region.struck[0] = 7
	var again: RegionMap.Region = Changing.region_of(GameState.from_dict(state.to_dict()), place)
	assert_eq(again.known, region.known)
	assert_eq(again.comes, region.comes)
	assert_eq(again.struck, region.struck)
	assert_eq(again.corruption, region.corruption)
	var command: ChangingCommand = CommandCodec.from_dict(ChangingCommand.create(0, ChangingCommand.SABOTAGE, place, 9).to_dict()) as ChangingCommand
	assert_eq(command.place, place)
	assert_eq(command.site_id, 9)

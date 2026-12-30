extends GutTest
## The stars ([Stars]), the Offering to the Cube and what the god answers ([Offering]).

var core: GameCore
var state: GameState
var content: ContentDB
var herald: ArmyState
var home: SiteState


func before_each() -> void:
	content = TestFixtures.content()
	var setup: GameSetup = GameSetup.create(5, content.world_order[0])
	setup.map_size = 64
	setup.regions = true
	setup.add_seat("A", "sunken_cult", false).add_seat("B", "dawn_covenant", false)
	core = GameCore.new_game(content, setup)
	state = core.state
	state.fog = false
	state.players[0].resources["blue_gems"] = 100
	home = state.get_site(state.players[0].home_site)
	herald = state.armies_of(0).filter(func(one: ArmyState) -> bool: return Cult.cube_of(content, state, one) != null)[0]
	herald.pos = home.pos.duplicate_pos()
	herald.rest(content)
	home.captives = {"human": 500}
	# The guard it starts with would be counted among those who join.
	for army: ArmyState in state.armies_of(0, true).duplicate():
		if army.leaderless():
			state.remove_army(army.id)


func _stars(kind: String) -> void:
	while Stars.phase(content, state).kind != kind:
		state.sky += 1


func _him() -> UnitState:
	return herald.commander()


func _cast(ritual: String) -> CommandResult:
	herald.rest(content)
	return core.submit(CastRitualCommand.create(0, herald.id, ritual))


func _of_kind(events: Array[GameEvent], kind: String) -> Array[GameEvent]:
	return events.filter(func(event: GameEvent) -> bool: return event.type == kind)


func _bless(trait_id: String, months: int = 0) -> void:
	Traits.grant_unit(content, herald, _him(), trait_id, months)


## The traits the god has given.
func _given() -> int:
	var rules: CultDef.Gifts = Cult.of_army(content, state, herald).offering
	return _him().traits.keys().filter(func(id: String) -> bool: return rules.blessings.has(id) or rules.curses.has(id)).size()


# --- The stars ---

func test_the_stars_go_round() -> void:
	var order: PackedStringArray = PackedStringArray()
	var months: PackedInt32Array = PackedInt32Array()
	for ahead: int in 60:
		var kind: String = Stars.phase(content, state, ahead).kind
		if order.is_empty() or order[order.size() - 1] != kind:
			order.append(kind)
			months.append(0)
		months[months.size() - 1] += 1
	# The first and the last one are cut off.
	for index: int in range(1, order.size() - 1):
		assert_eq(Stars.PHASES.find(order[index]), (Stars.PHASES.find(order[index - 1]) + 1) % 3)
		var lasts: Vector2i = Stars._months_of(content.stars, order[index])
		assert_between(months[index], lasts.x, lasts.y, order[index])
	var now: Stars.Phase = Stars.phase(content, state, 10)
	assert_between(state.turn + 10, now.since, now.until)
	assert_ne(Stars.phase(content, state, now.until - state.turn + 1).kind, now.kind, "the month after it is another phase")


func test_a_deep_one_reads_them() -> void:
	content.stars.fails = 0
	assert_false(Stars.known(content, state, 0))
	assert_false(_cast("read_the_stars").ok, "no Deep One is here")
	herald.units.append(UnitState.create(state.new_id(), content.get_unit("deep_one_ravager")))
	var result: CommandResult = _cast("read_the_stars")
	assert_true(result.ok, result.reason)
	assert_eq(Horde.count(home.captives), 490)
	var told: GameEvent = _of_kind(result.events, GameEvent.STARS_READ)[0]
	assert_eq(DictRead.get_string(told.data, "phase"), Stars.phase(content, state).kind)
	assert_true(Stars.known(content, state, 0))
	assert_false(_cast("read_the_stars").ok, "nobody pays twice")
	state.turn = Stars.phase(content, state).until + 1
	assert_false(Stars.known(content, state, 0), "they stand differently now")
	content.stars.fails = 100
	assert_true(_cast("read_the_stars").ok)
	assert_false(Stars.known(content, state, 0), "they told nothing")
	content.stars.fails = 12


# --- The Offering ---

func test_perfect_stars_bless_and_bad_ones_curse() -> void:
	var rules: CultDef.Gifts = Cult.of_army(content, state, herald).offering
	_stars(Stars.PERFECT)
	var result: CommandResult = _cast("offering_to_the_cube")
	assert_true(result.ok, result.reason)
	assert_eq(Horde.count(home.captives), 450)
	assert_eq(Cult.cube_of(content, state, herald).count, 50, "the Cube counts them")
	assert_eq(herald.points_left(), 0, "it takes the whole month")
	var given: String = DictRead.get_string(_of_kind(result.events, GameEvent.OFFERING_ANSWERED)[0].data, "trait")
	assert_true(rules.blessings.has(given) and _him().traits.has(given))
	for _more: int in 4:
		assert_true(_cast("offering_to_the_cube").ok)
	assert_eq(_given(), 4, "each blessing only once")
	_stars(Stars.BAD)
	for _more: int in 3:
		assert_true(_cast("offering_to_the_cube").ok)
	assert_gt(_given(), 5, "curses")


func test_when_nobody_can_read_them_chance_decides() -> void:
	_stars(Stars.UNREADABLE)
	var good: int = 0
	for _try: int in 40:
		_him().traits.clear()
		good += 1 if DictRead.get_bool(Offering.answer(content, state, herald).data, "good") else 0
	assert_between(good, 8, 32)


func test_it_is_held_at_a_dock_or_in_the_ruins() -> void:
	herald.captives = {"human": 60}
	herald.pos = state.get_site(state.players[1].home_site).pos.duplicate_pos()
	assert_false(_cast("offering_to_the_cube").ok)
	herald.pos = _in_the_ruins()
	var result: CommandResult = _cast("offering_to_the_cube")
	assert_true(result.ok, result.reason)
	assert_eq(Horde.count(herald.captives), 10)


func _in_the_ruins() -> WorldPos:
	var below: int = Depths.beneath(state, 0)
	for y: int in state.worlds[below].height:
		for x: int in state.worlds[below].width:
			var at: WorldPos = WorldPos.at(below, Vector2i(x, y))
			var biome: SeaDef.Biome = Depths.biome_at(content, state, at)
			if biome != null and biome.id == "drowned_ruins":
				return at
	return null


func test_the_god_hungers() -> void:
	_stars(Stars.PERFECT)
	_bless("eyes_of_the_deep")
	_bless("the_god_hungers", 1)
	var told: Array[GameEvent] = Offering.starve(content, state, Traits.month_passed(content, state))
	assert_eq(told.size(), 1)
	assert_eq(DictRead.get_string(told[0].data, "trait"), "eyes_of_the_deep")
	assert_eq(_given(), 0, "he took it back, and hungers no more")
	_bless("the_god_hungers", 3)
	var event: GameEvent = _of_kind(_cast("offering_to_the_cube").events, GameEvent.OFFERING_ANSWERED)[0]
	assert_true(DictRead.get_bool(event.data, "fed"))
	assert_false(_him().traits.has("the_god_hungers"))
	assert_eq(_given(), 1, "and the blessing stays")


# --- Blessings and curses ---

func test_eyes_and_tide_help_beneath_the_sea() -> void:
	var pace: int = herald.max_ap(content)
	_bless("eyes_of_the_deep")
	_bless("tides_favour")
	assert_eq(Depths.sight_of(content, state, herald), content.sight_army, "not on land")
	Offering.turn_tides(content, state)
	assert_eq(herald.max_ap(content), pace)
	herald.pos = _in_the_ruins()
	assert_eq(Depths.sight_of(content, state, herald), 8)
	Offering.turn_tides(content, state)
	herald.rest(content)
	assert_eq(herald.ap, pace + 2)
	assert_eq(ArmyState.from_dict(herald.to_dict()).tide, 2, "saved")


func test_the_water_changes_them_faster() -> void:
	_bless("quickened_change")
	assert_true(_cast("change_the_water").ok)
	assert_eq(home.water, 2)


func test_salt_blood_needs_the_sea() -> void:
	_bless("seawater_blood")
	assert_true(Offering.by_water(content, state, home.pos))
	assert_eq(Offering.wither(content, state).size(), 0)
	var seat: SiteState = state.get_site(state.players[1].home_site)
	herald.pos = _dry_place(seat.pos)
	var before: int = _him().hp
	for _month: int in 5:
		Offering.wither(content, state)
		Economy.heal_units(content, state)
		state.turn += 1
	assert_between(before - _him().hp, 7, 8, "10% of 15 in each of 5 months, and nothing heals")


func _dry_place(from: WorldPos) -> WorldPos:
	for ring: int in 30:
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				var at: WorldPos = WorldPos.at(from.world, from.cell + Vector2i(dx, dy))
				if state.worlds[at.world].in_bounds(at.cell) and not Offering.by_water(content, state, at) and state.armies_at(at).is_empty():
					return at
	return null


func test_whispers_let_nobody_rest() -> void:
	_him().hp = 5
	Economy.heal_units(content, state)
	assert_gt(_him().hp, 5)
	_him().hp = 5
	_bless("endless_whispers")
	Economy.heal_units(content, state)
	assert_eq(_him().hp, 5)


func test_the_naga_feel_him() -> void:
	var naga: PlayerState = NpcFactions.seat_of(state, "naga")
	assert_not_null(naga)
	var faction: FactionDef = content.get_faction("naga")
	var ids: Array[int] = naga.patrols.keys()
	var patrol: ArmyState = state.get_army(ids[0])
	var way: Vector2i = Vector2i(1 if patrol.pos.cell.x < 32 else -1, 0)
	herald.pos = WorldPos.at(patrol.pos.world, patrol.pos.cell + way * 12)
	assert_null(Offering.felt_by(content, state, faction, patrol))
	_bless("seen_from_afar")
	assert_eq(Offering.felt_by(content, state, faction, patrol), herald)
	assert_true(NpcFactions._hated(content, faction, herald))
	herald.pos = WorldPos.at(patrol.pos.world, patrol.pos.cell + way * 21)
	assert_null(Offering.felt_by(content, state, faction, patrol), "too far")
	assert_null(Offering.felt_by(content, state, content.get_faction("dawn_covenant"), patrol), "nobody else feels him")


# --- The Voice of the Sleeper ---

## A battle of the Herald with 40 of his own against 100 ancient Deep Ones, beside his dock.
func _against_the_ancients() -> ArmyState:
	var seat: PlayerState = NpcFactions.seat_of(state, content.madness_faction)
	for _one: int in 60:
		herald.units.append(UnitState.create(state.new_id(), content.get_unit("deep_one_reefguard")))
	var foe: ArmyState = ArmyState.new()
	foe.id = state.new_id()
	foe.owner = seat.id
	foe.pos = WorldPos.at(home.pos.world, home.pos.cell + Vector2i(1, 0))
	for _one: int in 100:
		foe.units.append(UnitState.create(state.new_id(), content.get_unit("deep_one_ravager")))
	state.armies[foe.id] = foe
	return foe


func test_ancient_deep_ones_change_sides() -> void:
	var foe: ArmyState = _against_the_ancients()
	_bless("voice_of_the_sleeper")
	var mine: Array = herald.units.map(func(unit: UnitState) -> int: return unit.id)
	var events: Array[GameEvent] = ConquestRules.attack(content, state, [herald], foe.pos)
	var battle: Dictionary = _of_kind(events, GameEvent.BATTLE)[0].data
	var joins: Array[Dictionary] = DictRead.get_dict_array(battle, "actions").filter(func(action: Dictionary) -> bool: return DictRead.get_string(action, "kind") == "join")
	assert_gt(joins.size(), 0)
	assert_true(joins.all(func(action: Dictionary) -> bool: return DictRead.get_int(action, "round") >= 3), "a few rounds into the battle")
	var first: int = joins.filter(func(action: Dictionary) -> bool: return DictRead.get_int(action, "round") == DictRead.get_int(joins[0], "round")).size()
	assert_between(first, 1, 10, "at most 10 of 100")
	var dead: Array = DictRead.get_array(battle, "dead")
	var alive: int = joins.filter(func(action: Dictionary) -> bool: return not dead.has(DictRead.get_int(action, "unit"))).size()
	var here: Array[ArmyState] = state.armies_of(0, true)
	var came: int = 0
	for army: ArmyState in here:
		came += army.units.filter(func(unit: UnitState) -> bool: return not mine.has(unit.id) and unit.def_id == "deep_one_ravager").size()
	assert_eq(came, alive, "the living belong to him now")
	if alive > 0:
		assert_eq(DictRead.get_int(_of_kind(events, GameEvent.ANCIENTS_JOINED)[0].data, "count"), alive)


func test_those_they_left_spare_them_for_a_while() -> void:
	var foe: ArmyState = _against_the_ancients()
	_bless("voice_of_the_sleeper")
	var spell: SpellDef = content.spells["voice_of_the_sleeper"]
	var report: Battle.Report = Battle.fight(content, GameRng.from_seed(3), [herald], [foe], Battle.Setting.at(content, state, foe.pos, [herald]))
	var since: Dictionary[int, int] = {}
	for action: Dictionary in report.actions:
		if DictRead.get_string(action, "kind") == "join":
			since[DictRead.get_int(action, "unit")] = DictRead.get_int(action, "round")
		elif DictRead.get_string(action, "kind") == "strike" and since.has(DictRead.get_int(action, "target")):
			assert_true(DictRead.get_int(action, "round") >= since[DictRead.get_int(action, "target")] + spell.calls_spared, "too early")
	assert_gt(since.size(), 0)
	# When nobody else is left to fight them, the battle still comes to its end.
	herald.units.resize(1)
	spell.calls_min = 50
	spell.calls_max = 50
	for number: int in 3:
		for unit: UnitState in herald.units + foe.units:
			unit.hp = 1 if unit == _him() else content.get_unit(unit.def_id).hp
		assert_gt(Battle.fight(content, GameRng.from_seed(number), [herald], [foe], Battle.Setting.at(content, state, foe.pos, [herald])).rounds, 3)
	spell.calls_min = 4
	spell.calls_max = 10


func test_nobody_joins_without_the_voice_or_for_others() -> void:
	var foe: ArmyState = _against_the_ancients()
	var plain: Battle.Report = Battle.fight(content, GameRng.from_seed(1), [herald], [foe], Battle.Setting.at(content, state, foe.pos, [herald]))
	assert_eq(plain.joined.size(), 0)
	_bless("voice_of_the_sleeper")
	foe.owner = 1
	assert_true(Battle.Setting.at(content, state, foe.pos, [herald]).ancients.is_empty(), "Deep Ones of a player do not listen")


func test_who_has_no_room_stands_guard() -> void:
	var others: int = herald.size()
	var joined: Dictionary[int, int] = {}
	for _one: int in 100:
		var unit: UnitState = UnitState.create(state.new_id(), content.get_unit("deep_one_ravager"))
		herald.units.append(unit)
		joined[unit.id] = herald.id
	Offering.settle(content, state, joined)
	assert_true(Leadership.used(content, herald) <= Leadership.of(content, herald))
	assert_eq(herald.size() - others + Leadership.guard_on(state, herald.pos, 0).size(), 100)


func test_it_is_all_saved() -> void:
	state.players[0].stars_until = 7
	state.sky = 3
	var again: GameState = GameState.from_dict(state.to_dict())
	assert_eq(again.players[0].stars_until, 7)
	assert_eq(again.sky, 3)

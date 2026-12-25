extends GutTest
## The Naga, an NPC faction beneath the sea: their gatherers ([Gatherers]), their grudge and their hate ([NpcFactions], [Relations]).

const SEA: int = 1
const HOME: Vector2i = Vector2i(3, 4)
const KELP: Vector2i = Vector2i(16, 4)
const KINDS: PackedStringArray = ["gatherer", "guard", "bladedancer", "tidehunter", "venomseer", "constrictor", "shellbreaker", "spearmaster", "queen", "elder"]

var core: GameCore
var naga: PlayerState
var faction: FactionDef
var palace: SiteState


## Sand beneath the sea, 24 x 9 tiles, with a Naga palace at the left and kelp beds at the right.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _y: int in 9:
		rows.append("~".repeat(24))
	core = TestFixtures.arena_worlds([rows, rows])
	var floor_map: WorldMap = WorldMap.create("underwater", 24, 9, "sand_shelf")
	floor_map.above = 0
	core.state.worlds[SEA] = floor_map
	core.state.armies.clear()
	faction = core.content.get_faction("naga")
	naga = PlayerState.new()
	naga.id = core.state.players.size()
	naga.name = faction.name
	naga.faction_id = "naga"
	naga.is_ai = true
	naga.npc = true
	naga.resources = {"gold": 1000, "food": 1000}
	core.state.players.append(naga)
	palace = TestFixtures.add_site(core, "naga_palace", HOME, naga.id, SEA)


func after_each() -> void:
	core.state.players.erase(naga)
	faction.gathering.count = 2


func _bands() -> Array[ArmyState]:
	return core.state.armies_of(naga.id, true).filter(func(army: ArmyState) -> bool: return army.band != null)


func _month() -> Array[GameEvent]:
	var events: Array[GameEvent] = Gatherers.month_passed(core.content, core.state)
	for army: ArmyState in core.state.armies.values():
		army.rest(core.content)
	core.state.turn += 1
	return events


func test_the_ten_live_beneath_the_sea_and_the_shooters_are_adapted_to_it() -> void:
	for kind: String in KINDS:
		var def: UnitDef = core.content.get_unit("naga_" + kind)
		assert_not_null(def, kind)
		assert_true(def.has_rule(TraitDef.MARINE), kind)
		assert_has(Array(def.tags), "naga")
		if def.shoots():
			assert_true(def.has_rule(TraitDef.AQUATIC_ADAPTED), "%s shoots down there" % kind)
	for kind: String in ["spearmaster", "queen", "elder"]:
		assert_true(core.content.get_unit("naga_" + kind).commander, kind)


func test_gatherers_go_out_block_a_site_and_bring_its_goods_home() -> void:
	faction.gathering.count = 1
	var kelp: SiteState = TestFixtures.add_site(core, "kelp_beds", KELP, 0, SEA)
	var full: int = WorldRules.site_income(core.content, core.state, kelp)["food"]
	var blocked: int = 0
	var told: int = 0
	var trips: int = 0
	var rested: Array[int] = []
	var resting: int = 0
	for _step: int in 80:
		for event: GameEvent in _month():
			if event.type == GameEvent.SITE_BLOCKED:
				told += 1
				assert_eq([DictRead.get_int(event.data, "owner"), DictRead.get_int(event.data, "by")], [0, naga.id])
				assert_between(DictRead.get_int(event.data, "months"), 3, 4)
		var at_work: bool = Gatherers.at_work(core.state, kelp)
		blocked += 1 if at_work else 0
		if at_work:
			assert_true(WorldRules.site_income(core.content, core.state, kelp).is_empty(), "it makes nothing for its holder")
			assert_eq(kelp.owner, 0, "but they do not take it")
		else:
			assert_eq(WorldRules.site_income(core.content, core.state, kelp)["food"], full)
		var band: BandState = _bands()[0].band
		if band.errand == BandState.REST:
			resting += 1
		elif resting > 0:
			rested.append(resting)
			resting = 0
			trips += 1
	assert_gt(trips, 1, "again and again")
	assert_between(blocked, told * 3 - 3, told * 4)
	for index: int in range(1, rested.size()):
		assert_between(rested[index], 1, 12, "%d months at home" % rested[index])
	assert_gt(naga.resources["food"], 1000 - 200, "the food reached the treasury")


func test_goods_reach_the_treasury() -> void:
	TestFixtures.add_site(core, "kelp_beds", KELP, GameState.NOBODY, SEA)
	faction = core.content.get_faction("naga")
	_month()
	var band: ArmyState = _bands()[0]
	var before: int = naga.resources["food"]
	band.pos = palace.pos.duplicate_pos()
	band.band.errand = BandState.HOME
	band.band.goods = {"food": 21, "green_gems": 2}
	var other: Array[ArmyState] = _bands()
	for army: ArmyState in other:
		if army != band:
			core.state.remove_army(army.id)
	naga.resources["gold"] = 0
	_month()
	assert_eq(naga.resources["food"], before + 21)
	assert_eq(naga.resources["green_gems"], 2)
	assert_true(band.band.goods.is_empty())
	assert_eq(band.band.errand, BandState.REST)
	assert_between(band.band.idle, 4, 12)
	var copy: BandState = BandState.from_dict({"def": "naga_gatherers", "home": 1, "errand": "home", "goods": {"food": 5}})
	assert_eq(copy.goods, {"food": 5} as Dictionary[String, int], "what they carry is saved")


func test_they_turn_home_when_somebody_stronger_comes() -> void:
	TestFixtures.add_site(core, "kelp_beds", KELP, GameState.NOBODY, SEA)
	_month()
	var band: ArmyState = _bands()[0]
	band.pos = WorldPos.at(SEA, Vector2i(12, 4))
	band.band.errand = BandState.GATHER
	band.band.goal = WorldPos.at(SEA, KELP)
	var serpent: ArmyState = Bands.spawn_animals(core.content, core.state, core.content.bands["sea_serpents"], WorldPos.at(SEA, Vector2i(14, 4)))
	_month()
	assert_eq(band.band.errand, BandState.HOME)
	assert_lt(band.pos.cell.x, 12)
	assert_not_null(serpent)


func test_whoever_attacks_them_once_is_their_enemy_for_good() -> void:
	Relations.set_level(core.content, core.state, 0, naga.id, Relations.NEUTRAL)
	assert_eq(Relations.level(core.content, core.state, 0, naga.id), Relations.NEUTRAL)
	_month()
	var band: ArmyState = _bands()[0]
	band.pos = WorldPos.at(SEA, Vector2i(12, 4))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(13, 4), {"captain": 1, "dawn_spearman": 20}, SEA)
	var events: Array[GameEvent] = ConquestRules.attack(core.content, core.state, [army] as Array[ArmyState], band.pos)
	assert_eq(Relations.level(core.content, core.state, 0, naga.id), Relations.IRREDEEMABLE)
	assert_true(events.any(func(event: GameEvent) -> bool: return event.type == GameEvent.RELATION_CHANGED))
	core.state.turn += 200
	for _step: int in 30:
		Relations.month_passed(core.content, core.state)
	assert_eq(Relations.level(core.content, core.state, 0, naga.id), Relations.IRREDEEMABLE, "the Naga never forget")


func test_patrols_leave_others_alone_but_go_for_enemies_and_deep_ones() -> void:
	naga.patrols.clear()
	Relations.set_level(core.content, core.state, 0, naga.id, Relations.NEUTRAL)
	var patrol: ArmyState = NpcFactions.raise(core.content, core.state, naga.id, WorldPos.at(SEA, Vector2i(10, 4)), faction.patrol_units)
	var stranger: ArmyState = TestFixtures.add_army(core, 0, Vector2i(12, 4), {"militia": 3}, SEA)
	var reach: Pathfinder.Reach = MovementRules.reach_of(core.content, core.state, patrol)
	var eyes: Eyes = Eyes.of_player(core.content, core.state, naga)
	assert_eq(NpcFactions._prey(core.content, core.state, naga, faction, patrol, reach, eyes), NpcFactions.NO_NODE, "nothing between them")
	core.content.get_unit("militia").tags.append("deep_one")
	assert_eq(NpcFactions._prey(core.content, core.state, naga, faction, patrol, reach, eyes), Vector3i(12, 4, SEA), "one Deep One is enough")
	core.content.get_unit("militia").tags.remove_at(core.content.get_unit("militia").tags.find("deep_one"))
	Relations.set_level(core.content, core.state, 0, naga.id, Relations.IRREDEEMABLE)
	assert_eq(NpcFactions._prey(core.content, core.state, naga, faction, patrol, reach, eyes), Vector3i(12, 4, SEA), "an enemy for good")
	core.state.remove_army(stranger.id)
	var kelp: SiteState = TestFixtures.add_site(core, "kelp_beds", Vector2i(12, 5), 0, SEA)
	NpcFactions._walk(core.content, core.state, naga, faction, patrol, Eyes.of_player(core.content, core.state, naga))
	assert_eq(kelp.owner, naga.id, "and their sites")


func test_the_guards_of_the_palace_and_its_gatherers_are_two_things() -> void:
	NpcFactions.month_passed(core.content, core.state)
	_month()
	NpcFactions.month_passed(core.content, core.state)
	for band: ArmyState in _bands():
		assert_eq(band.units.size(), 11, "no guard joins the gatherers")


func test_the_naga_live_in_a_new_world() -> void:
	var game: GameCore = TestFixtures.new_core(77)
	var seat: PlayerState = NpcFactions.seat_of(game.state, "naga")
	assert_not_null(seat)
	var kinds: PackedStringArray = PackedStringArray()
	for site: SiteState in game.state.sites_of(seat.id):
		kinds.append(site.def_id)
		assert_false(game.state.armies_at(site.pos).is_empty(), "%s is guarded" % site.def_id)
	assert_has(Array(kinds), "naga_palace")
	assert_eq(seat.patrols.size(), 2)


func test_bands_with_a_goal_hold_their_course_in_a_current() -> void:
	var lane: WorldMap.Current = WorldMap.Current.new()
	for x: int in range(14, 4, -1):
		lane.cells.append(Vector2i(x, 4))
	core.state.worlds[SEA].currents.append(lane)
	var kelp: SiteState = TestFixtures.add_site(core, "kelp_beds", KELP, GameState.NOBODY, SEA)
	_month()
	var band: ArmyState = _bands()[0]
	band.pos = WorldPos.at(SEA, Vector2i(5, 4))
	band.band.errand = BandState.GATHER
	band.band.goal = kelp.pos.duplicate_pos()
	for _step: int in 12:
		Gatherers._walk(core.content, core.state, band)
		Depths.flow(core.content, core.state)
		band.rest(core.content)
	assert_eq(band.pos.cell, KELP)
	band.pos = WorldPos.at(SEA, Vector2i(12, 4))
	band.band.goal = null
	Depths.flow(core.content, core.state)
	assert_lt(band.pos.cell.x, 12, "who only drifts is carried along")

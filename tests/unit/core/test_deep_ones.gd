extends GutTest
## The ancient Deep Ones, an NPC faction at war with everybody: their units, and the raids of the Naga against them ([Warbands]). How they live:
## test_horde.gd.

const SEA: int = 1
const CITY: Vector2i = Vector2i(18, 5)
const PALACE: Vector2i = Vector2i(2, 5)
const KINDS: PackedStringArray = ["deep_one_ravager", "deep_one_spearfisher", "deep_one_reefguard", "deep_one_lurker", "deep_one_tidecaller", "deep_one_devourer",
	"abyssal_behemoth", "deep_one_queen", "ancient_sentinel", "ancient_dreamseer"]

var core: GameCore
var deep: PlayerState
var naga: PlayerState
var city: SiteState


## Sand beneath the sea, 26 x 11 tiles; its right half are ruins with a Sunken City.
func before_each() -> void:
	var rows: PackedStringArray = PackedStringArray()
	for _y: int in 11:
		rows.append("~".repeat(26))
	core = TestFixtures.arena_worlds([rows, rows])
	var floor_map: WorldMap = WorldMap.create("underwater", 26, 11, "sand_shelf")
	for y: int in 11:
		for x: int in range(12, 26):
			floor_map.set_terrain(Vector2i(x, y), "ruin_streets")
	floor_map.above = 0
	core.state.worlds[SEA] = floor_map
	core.state.armies.clear()
	deep = _seat("deep_ones")
	naga = _seat("naga")
	Relations.start(core.content, core.state)
	city = TestFixtures.add_site(core, "sunken_city", CITY, deep.id, SEA)


func _seat(faction_id: String) -> PlayerState:
	var seat: PlayerState = PlayerState.new()
	seat.id = core.state.players.size()
	seat.name = faction_id
	seat.faction_id = faction_id
	seat.is_ai = true
	seat.npc = true
	seat.resources = {"gold": 2000, "food": 1000}
	core.state.players.append(seat)
	return seat


func _bands(holder: int) -> Array[ArmyState]:
	return core.state.armies_of(holder, true).filter(func(army: ArmyState) -> bool: return army.band != null)


func _month() -> Array[GameEvent]:
	var events: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, core.state)
	events.append_array(Warbands.month_passed(core.content, core.state))
	for army: ArmyState in core.state.armies.values():
		army.rest(core.content)
	core.state.turn += 1
	return events


func test_the_ten_live_in_the_water_and_know_no_pressure() -> void:
	for unit_id: String in KINDS:
		var def: UnitDef = core.content.get_unit(unit_id)
		assert_not_null(def, unit_id)
		assert_true(def.has_rule(TraitDef.AMPHIBIAN) and def.has_rule(TraitDef.PRESSURE_HARDY), unit_id)
		assert_has(Array(def.tags), "deep_one")
		if def.shoots():
			assert_true(def.has_rule(TraitDef.AQUATIC_ADAPTED), unit_id)
	for unit_id: String in ["deep_one_queen", "ancient_dreamseer", "deep_one_tidecaller"]:
		assert_true(core.content.get_unit(unit_id).commander, unit_id)


func test_they_are_at_war_with_everybody_for_good() -> void:
	for other: int in [0, 1, naga.id]:
		assert_eq(Relations.level(core.content, core.state, deep.id, other), Relations.IRREDEEMABLE)
	assert_eq(Relations.level(core.content, core.state, 0, naga.id), Relations.NEUTRAL, "but that is between them")


func test_the_naga_raid_the_ruins_and_go_home() -> void:
	TestFixtures.add_site(core, "naga_palace", PALACE, naga.id, SEA)
	deep.resources["gold"] = 0
	# Nobody looks for the Trident any more: only the raiders go.
	core.state.relics_home.append("naga")
	var kind: FactionDef.Warband = core.content.get_faction("naga").warbands.filter(func(given: FactionDef.Warband) -> bool: return given.band == "naga_raiders")[0]
	var there: bool = false
	var back: bool = false
	for _step: int in 60:
		_month()
		var raid: ArmyState = _bands(naga.id)[0]
		there = there or raid.pos.cell.x >= 12
		back = back or (there and raid.band.errand == BandState.REST)
		assert_eq(_bands(naga.id).size(), 1)
	assert_true(there and back)
	var party: ArmyState = _bands(naga.id)[0]
	party.pos = WorldPos.at(SEA, Vector2i(14, 5))
	TestFixtures.add_army(core, 0, Vector2i(15, 5), {"militia": 1}, SEA)
	assert_null(Warbands._prey(core.content, core.state, party, kind), "they came for nobody else")
	TestFixtures.add_army(core, deep.id, Vector2i(15, 6), {"deep_one_ravager": 1}, SEA)
	assert_not_null(Warbands._prey(core.content, core.state, party, kind))
	TestFixtures.add_army(core, deep.id, Vector2i(13, 5), {"abyssal_behemoth": 12}, SEA)
	assert_true(Warbands._outmatched(core.content, core.state, party), "then they flee")


func test_a_new_world_has_them_in_every_sunken_city() -> void:
	var game: GameCore = TestFixtures.new_core(77)
	var seat: PlayerState = NpcFactions.seat_of(game.state, "deep_ones")
	assert_not_null(seat)
	var cities: int = 0
	for site: SiteState in game.state.sites.values():
		if site.def_id == "sunken_city" or site.def_id == "drowned_palace":
			cities += 1
			assert_eq(site.owner, seat.id)
			assert_false(game.state.armies_at(site.pos).is_empty())
	assert_gt(cities, 0)

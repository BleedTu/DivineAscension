extends GutTest
## The ancient Deep Ones, an NPC faction at war with everybody: their units, their hunting packs in the Drowned Ruins and the raids of the
## Naga against them ([Warbands]).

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


## The pack of the city, out hunting on [param cell].
func _hunters(cell: Vector2i) -> ArmyState:
	_month()
	var pack: ArmyState = _bands(deep.id)[0]
	pack.pos = WorldPos.at(SEA, cell)
	pack.band.errand = BandState.PROWL
	pack.band.mark = city.id
	pack.band.idle = 50
	return pack


func test_the_ten_live_in_the_water_and_know_no_pressure() -> void:
	for unit_id: String in KINDS:
		var def: UnitDef = core.content.get_unit(unit_id)
		assert_not_null(def, unit_id)
		assert_true(def.has_rule(TraitDef.AMPHIBIAN) and def.has_rule(TraitDef.PRESSURE_HARDY), unit_id)
		assert_has(Array(def.tags), "deep_one")
		if def.shoots():
			assert_true(def.has_rule(TraitDef.AQUATIC_ADAPTED), unit_id)
	assert_true(core.content.get_unit("deep_one_queen").commander)


func test_they_are_at_war_with_everybody_for_good() -> void:
	for other: int in [0, 1, naga.id]:
		assert_eq(Relations.level(core.content, core.state, deep.id, other), Relations.IRREDEEMABLE)
	assert_eq(Relations.level(core.content, core.state, 0, naga.id), Relations.NEUTRAL, "but that is between them")


func test_a_pack_leaves_the_city_and_stays_in_the_ruins() -> void:
	var hunted: int = 0
	for _step: int in 60:
		_month()
		var packs: Array[ArmyState] = _bands(deep.id)
		assert_eq(packs.size(), 1, "one for every city")
		hunted += 1 if packs[0].band.errand == BandState.PROWL else 0
		assert_gte(packs[0].pos.cell.x, 12)
	assert_between(hunted, 25, 58, "mostly out")


func test_they_hunt_what_comes_into_the_ruins_and_nothing_outside() -> void:
	var pack: ArmyState = _hunters(Vector2i(13, 5))
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(11, 5), {"militia": 2}, SEA)
	for _step: int in 5:
		for event: GameEvent in _month():
			assert_ne(event.type, GameEvent.ATTACK_ORDERED, "outside they are safe")
	pack.pos = WorldPos.at(SEA, Vector2i(15, 5))
	army.pos = WorldPos.at(SEA, Vector2i(13, 5))
	for _step: int in 4:
		_month()
	assert_null(core.state.get_army(army.id))


func test_marine_life_is_hunted_too_but_not_what_is_too_strong() -> void:
	_hunters(Vector2i(16, 5))
	var shrimp: ArmyState = Bands.spawn_animals(core.content, core.state, core.content.bands["thunder_shrimps"], WorldPos.at(SEA, Vector2i(14, 5)))
	for _step: int in 5:
		_month()
	assert_null(core.state.get_army(shrimp.id))
	var pack: ArmyState = _bands(deep.id)[0]
	pack.pos = WorldPos.at(SEA, Vector2i(16, 5))
	var many: ArmyState = TestFixtures.add_army(core, 0, Vector2i(15, 5), {"carapace_juggernaut": 6}, SEA)
	assert_null(Warbands._prey(core.content, core.state, pack, core.content.get_faction("deep_ones").warbands[0]))
	assert_not_null(many)


func test_they_take_what_enemies_hold_in_the_ruins() -> void:
	_hunters(Vector2i(16, 5))
	var garden: SiteState = TestFixtures.add_site(core, "statue_garden", Vector2i(14, 5), 0, SEA)
	for _step: int in 5:
		_month()
	assert_eq(garden.owner, deep.id)


func test_a_beaten_pack_goes_home_and_is_filled_up() -> void:
	var pack: ArmyState = _hunters(Vector2i(20, 8))
	var full: int = pack.units.size()
	pack.units = pack.units.slice(0, 2)
	_month()
	assert_eq(pack.band.errand, BandState.HOME)
	for _step: int in 8:
		_month()
	assert_eq(pack.units.size(), full)
	deep.resources["gold"] = 0
	core.state.remove_army(pack.id)
	_month()
	assert_eq(_bands(deep.id).size(), 0, "without gold no pack")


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

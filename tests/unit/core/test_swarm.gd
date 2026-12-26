extends GutTest
## The Carapace Legion in the corals ([Swarm]): spires, patrols, pursuit and the alarm.

const PATROL: String = "carapace_patrol"
const MARCH: String = "carapace_march"

var core: GameCore
var state: GameState
var swarm: SwarmDef
var below: int


func before_each() -> void:
	var setup: GameSetup = TestFixtures.two_humans(5)
	setup.regions = true
	setup.map_size = 64
	core = GameCore.new_game(TestFixtures.content(), setup)
	state = core.state
	state.roaming = true
	swarm = Swarm.band_of(core.content).swarm
	below = state.world_index_of("underwater")


func _spires() -> Array[SiteState]:
	return Swarm.homes_of(state, swarm, below).filter(func(site: SiteState) -> bool: return site.def_id == swarm.spire)


func _bands(kind: String) -> Array[ArmyState]:
	return state.armies_of(GameState.NEUTRAL, true).filter(func(army: ArmyState) -> bool: return army.band != null and army.band.def_id == kind)


func _month(fought: Array[GameEvent] = []) -> Array[GameEvent]:
	var events: Array[GameEvent] = Swarm.month_passed(core.content, state, fought)
	for army: ArmyState in state.armies.values():
		army.rest(core.content)
	state.turn += 1
	return events


## A free tile of the Legion's land so many tiles from [param from].
func _spot(from: WorldPos, tiles: int) -> WorldPos:
	var homes: Array[SiteState] = Swarm.homes_of(state, swarm, below)
	for dy: int in range(-tiles, tiles + 1):
		for dx: int in range(-tiles, tiles + 1):
			var pos: WorldPos = WorldPos.at(below, from.cell + Vector2i(dx, dy))
			if maxi(absi(dx), absi(dy)) == tiles and state.worlds[below].in_bounds(pos.cell) and state.site_at(pos) == null and state.armies_at(pos).is_empty() \
					and Swarm.is_theirs(state, swarm, homes, pos):
				return pos
	return null


## A battle in which the alarm sounded at [param at].
func _alarm(at: WorldPos) -> Array[GameEvent]:
	return [GameEvent.make(GameEvent.BATTLE, {"alarm": 9, "pos": at.to_dict(), "owners": [0, GameState.NEUTRAL], "units": [], "attackers": []})]


func test_spires_full_of_carapace_stand_near_every_nest_and_each_other() -> void:
	var homes: Array[SiteState] = Swarm.homes_of(state, swarm, below)
	var spires: Array[SiteState] = _spires()
	assert_gt(spires.size(), 2)
	var heralds: int = 0
	for site: SiteState in homes:
		var near: int = 100
		for other: SiteState in spires:
			near = mini(near, Bands._gap(other.pos, site.pos)) if other != site else near
		assert_lte(near, 10, "%s at %s" % [site.def_id, site.pos.cell])
		var guard: ArmyState = Bands.guard_of(state, site)
		for unit: UnitState in guard.units:
			heralds += 1 if unit.def_id == swarm.herald else 0
		if site.def_id == swarm.spire:
			assert_gte(guard.units.size(), 95)
	assert_eq(heralds, 1)


func test_patrols_walk_from_spire_to_spire() -> void:
	var visited: Dictionary[int, Dictionary] = {}
	for _step: int in 40:
		_month()
		for army: ArmyState in _bands(PATROL):
			if not visited.has(army.id):
				visited[army.id] = {}
			visited[army.id][army.band.mark] = true
	assert_eq(visited.size(), _spires().size(), "one from each spire")
	for army_id: int in visited:
		assert_gt(visited[army_id].size(), 1)


func test_who_enters_is_attacked_and_who_leaves_is_let_go() -> void:
	var spire: SiteState = _spires()[0]
	var guard: ArmyState = Bands.guard_of(state, spire)
	var before: int = guard.units.size()
	var at: WorldPos = _spot(spire.pos, 3)
	var army: ArmyState = TestFixtures.add_army(core, 0, at.cell, {"naga_guard": 5}, below)
	var attacked: bool = false
	for _step: int in 4:
		_month()
		attacked = attacked or state.armies_of(GameState.NEUTRAL, true).any(func(other: ArmyState) -> bool:
			return other.attack_target != null and other.attack_target.equals(at))
	assert_true(attacked)
	assert_lt(guard.units.size(), before, "the spire sent some of its own")
	state.remove_army(army.id)
	for other: ArmyState in state.armies.values():
		other.attack_target = null
	for _step: int in 12:
		_month()
	assert_eq(_bands(MARCH).size(), 0, "home again")
	for other: ArmyState in _bands(PATROL):
		assert_ne(other.band.errand, BandState.RAID)


func test_the_alarm_calls_everybody_around_and_they_go_home_again() -> void:
	var spire: SiteState = _spires()[0]
	var at: WorldPos = _spot(spire.pos, 3)
	var events: Array[GameEvent] = _month(_alarm(at))
	assert_eq(events.filter(func(event: GameEvent) -> bool: return event.type == GameEvent.SWARM_CALLED).size(), 1)
	assert_eq(state.swarm_alarms.size(), 1)
	assert_gt(_bands(MARCH).size(), 1, "from more than one place")
	var count: int = 0
	for army: ArmyState in _bands(MARCH):
		count += army.units.size()
	assert_gt(count, 100)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(core.to_save_dict()))
	assert_eq(GameCore.from_save_dict(core.content, parsed).state.checksum(), state.checksum())
	for _step: int in 5:
		_month()
	assert_true(_bands(MARCH).any(func(army: ArmyState) -> bool: return Bands._gap(army.pos, at) <= 3), "they are there")
	for _step: int in swarm.months + 20:
		_month()
	assert_eq(state.swarm_alarms.size(), 0)
	assert_eq(_bands(MARCH).size(), 0)


func test_a_shell_sounds_only_in_a_long_battle() -> void:
	var sounded: int = 0
	for battle_seed: int in 12:
		var sides: Array[ArmyState] = []
		for side: int in 2:
			var army: ArmyState = ArmyState.new()
			army.id = side + 1
			army.owner = side - 1
			army.pos = WorldPos.at(0, Vector2i(side, 0))
			for index: int in 20:
				army.units.append(UnitState.create((side + 1) * 1000 + index, core.content.get_unit("carapace_scavenger" if side == 0 else "naga_guard")))
			sides.append(army)
		sides[0].traits[Swarm.SHELL] = Traits.FOREVER
		var report: Battle.Report = Battle.fight(core.content, GameRng.from_seed(battle_seed + 1), [sides[0]] as Array[ArmyState], [sides[1]] as Array[ArmyState],
			Battle.Setting.of("coral_reef", ""))
		assert_true(report.alarm == 0 or report.alarm >= core.content.alarm_from)
		sounded += 1 if report.alarm > 0 else 0
	assert_gt(sounded, 0)


func test_a_spire_sounds_the_alarm_too() -> void:
	var spire: SiteState = _spires()[0]
	assert_true(Battle.Setting.at(core.content, state, spire.pos).shell)
	assert_false(Battle.Setting.at(core.content, state, _spot(spire.pos, 3)).shell)
	spire.owner = 0
	assert_false(Battle.Setting.at(core.content, state, spire.pos).shell, "not when somebody else holds it")

extends GutTest
## The core loop on small hand-made maps: capture, income, healing, recruiting, attacks and lairs.

const ROWS: PackedStringArray = ["ppppp", "ppppp", "ppppp"]

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(ROWS)


func _move(army: ArmyState, cell: Vector2i) -> CommandResult:
	return core.submit(MoveCommand.create(army.owner, army.id, WorldPos.at(0, cell)))


## Moves and fights the month's battles at once.
func _attack(army: ArmyState, cell: Vector2i) -> CommandResult:
	return TestFixtures.move_and_fight(core, army, WorldPos.at(0, cell))


func _end_month() -> void:
	for _seat: int in core.state.players.size():
		core.submit(EndTurnCommand.create(core.state.current().id))


func _types(result: CommandResult) -> PackedStringArray:
	var types: PackedStringArray = PackedStringArray()
	for event: GameEvent in result.events:
		types.append(event.type)
	return types


func test_walking_onto_an_empty_site_captures_it() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(1, 0))
	var result: CommandResult = _move(army, Vector2i(1, 0))
	assert_true(result.ok, result.reason)
	assert_eq(village.owner, 0)
	assert_has(_types(result), GameEvent.SITE_CAPTURED)


func test_sites_pay_income_each_month() -> void:
	TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	TestFixtures.add_site(core, "mine", Vector2i(2, 0), 0)
	var gold: int = core.state.players[0].resources["gold"]
	var iron: int = core.state.players[0].resources["iron"]
	var dawn: FactionDef = core.content.get_faction(core.state.players[0].faction_id)
	var white_gems: int = dawn.gathered_at("citadel").get("white_gems", 0) + dawn.gathered_at("mine").get("white_gems", 0)
	var expected: Dictionary[String, int] = {"gold": 14, "food": 10, "wood": 3, "stone": 1, "iron": 6}
	if white_gems > 0:
		expected["white_gems"] = white_gems
	assert_eq(Economy.income_of(core.content, core.state, 0), expected, "site income plus the faction's own resource")
	_end_month()
	assert_eq(core.state.players[0].resources["gold"], gold + 14)
	assert_eq(core.state.players[0].resources["iron"], iron + 6)


func test_wounded_units_heal_over_months() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	army.units[0].hp = 1
	_end_month()
	assert_gt(army.units[0].hp, 1)
	for _month: int in 20:
		_end_month()
	assert_eq(army.units[0].hp, core.content.get_unit("dawn_herald").hp, "never heals past full")


func test_attacking_a_weak_guard_wins_and_takes_the_site() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 15})
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(2, 0))
	var guard: ArmyState = TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"militia": 2})
	assert_true(core.reach_of(army.id).can_attack(Vector3i(2, 0, 0)))
	var result: CommandResult = _attack(army, Vector2i(2, 0))
	assert_true(result.ok, result.reason)
	assert_has(_types(result), GameEvent.BATTLE)
	assert_null(core.state.get_army(guard.id), "the beaten guard is gone")
	assert_eq(army.pos.cell, Vector2i(2, 0))
	assert_eq(village.owner, 0)


func test_a_beaten_attacker_stays_where_it_attacked_from() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 2})
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(2, 0), {"brute": 6})
	_attack(army, Vector2i(2, 0))
	var survivor: ArmyState = core.state.get_army(army.id)
	assert_true(survivor == null or survivor.pos.cell != Vector2i(2, 0), "a beaten attacker never takes the tile")


func test_an_army_whose_commander_falls_holds_the_tile_it_won() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 10})
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), {"militia": 1})
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(1, 0))
	var target: WorldPos = WorldPos.at(0, Vector2i(1, 0))
	assert_true(core.submit(MoveCommand.create(0, army.id, target)).ok)
	# The commander is struck down before the battle: the troops win without it.
	army.units = army.units.filter(func(unit: UnitState) -> bool: return unit.id != army.leader_id)
	var events: Array[GameEvent] = ConquestRules.resolve_attacks(core.content, core.state)
	var types: PackedStringArray = PackedStringArray()
	for event: GameEvent in events:
		types.append(event.type)
	assert_has(types, GameEvent.ARMY_LEADERLESS)
	var band: ArmyState = core.state.get_army(army.id)
	assert_not_null(band, "the survivors stay")
	assert_true(band.leaderless())
	assert_true(band.pos.equals(target), "where the battle was")
	assert_eq(village.owner, 0, "and take the site")


func test_clearing_a_lair_pays_its_bounty_and_tames_the_world() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 20})
	var lair: SiteState = TestFixtures.add_site(core, "lair", Vector2i(1, 0))
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(1, 0), {"wolf": 1})
	assert_eq(ConquestRules.wild_left(core.content, core.state, 0), 2)
	var gold: int = core.state.players[0].resources["gold"]
	var result: CommandResult = _attack(army, Vector2i(1, 0))
	assert_true(result.ok, result.reason)
	assert_eq(lair.def_id, "lair", "a camp stays, held by whoever cleared it")
	assert_eq(lair.owner, 0)
	assert_eq(core.state.players[0].resources["gold"], gold + 40)
	assert_eq(ConquestRules.wild_left(core.content, core.state, 0), 0)
	assert_has(_types(result), GameEvent.LAIR_CLEARED)
	assert_has(_types(result), GameEvent.WORLD_TAMED)
	lair.owner = GameState.NOBODY
	assert_eq(ConquestRules.tame(core.content, core.state, 0, 0).size(), 0, "a camp fills again")
	lair.owner = 0
	assert_eq(ConquestRules.tame(core.content, core.state, 0, 0).size(), 0, "said once")
	assert_true(WorldMap.from_dict(core.state.worlds[0].to_dict()).tamed, "and remembered in a save")


func test_lairs_grow_over_time() -> void:
	var lair: SiteState = TestFixtures.add_site(core, "lair", Vector2i(4, 2))
	var def: SiteDef = core.content.get_site("lair")
	for _month: int in def.grow_every:
		_end_month()
	var guards: Array[ArmyState] = core.state.armies_at(lair.pos)
	assert_eq(guards.size(), 1, "an empty lair raises a guard")
	for _month: int in def.grow_every * (def.max_units + 2):
		_end_month()
	assert_eq(guards[0].units.size(), def.max_units, "growth stops at the maximum")


func test_recruit_troops_into_the_army_on_the_citadel() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var gold: int = core.state.players[0].resources["gold"]
	var result: CommandResult = core.submit(RecruitCommand.create(0, citadel.id, "dawn_archer"))
	assert_true(result.ok, result.reason)
	assert_eq(army.units.size(), 1 + core.content.get_unit("dawn_archer").recruit_count)
	assert_eq(core.state.players[0].resources["gold"], gold - core.content.get_unit("dawn_archer").cost["gold"])


func test_troops_without_a_commander_stand_guard() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	var result: CommandResult = core.submit(RecruitCommand.create(0, citadel.id, "dawn_archer"))
	assert_true(result.ok, result.reason)
	assert_true(core.submit(RecruitCommand.create(0, citadel.id, "dawn_archer")).ok)
	var guards: Array[ArmyState] = core.state.armies_at(citadel.pos)
	assert_eq(guards.size(), 1, "one guard, however often they come")
	assert_true(guards[0].leaderless())
	assert_eq(guards[0].units.size(), 2 * core.content.get_unit("dawn_archer").recruit_count)
	assert_true(core.state.armies_of(0).is_empty(), "no army, though")
	var herald: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var ids: Array[int] = []
	for unit: UnitState in guards[0].units:
		ids.append(unit.id)
	assert_true(core.submit(TransferUnitsCommand.create(0, guards[0].id, herald.id, ids)).ok)
	assert_eq(herald.ap, herald.max_ap(core.content), "taking them in costs no movement")


func test_recruiting_a_commander_starts_a_new_army_that_can_move_at_once() -> void:
	# The Dusk Conclave recruits its seers (the Dawn Covenant hires its commanders as mercenaries).
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 1)
	core.state.current_player = 1
	var result: CommandResult = core.submit(RecruitCommand.create(1, citadel.id, "dusk_seer"))
	assert_true(result.ok, result.reason)
	var armies: Array[ArmyState] = core.state.armies_of(1)
	assert_eq(armies.size(), 1)
	assert_gt(armies[0].ap, 0)
	assert_eq(armies[0].ap, armies[0].max_ap(core.content))
	assert_eq(armies[0].commander().def_id, "dusk_seer")


func test_recruitment_is_limited_by_slots_money_and_faction() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	for resource_id: String in core.state.players[0].resources:
		core.state.players[0].resources[resource_id] = 10000
	var slots: int = core.content.get_site("citadel").recruit_slots
	for _i: int in slots:
		assert_true(core.submit(RecruitCommand.create(0, citadel.id, "dawn_archer")).ok)
	assert_false(core.submit(RecruitCommand.create(0, citadel.id, "dawn_archer")).ok, "slots used up")
	_end_month()
	assert_true(core.submit(RecruitCommand.create(0, citadel.id, "dawn_archer")).ok, "slots refill each month")
	assert_false(core.submit(RecruitCommand.create(0, citadel.id, "dusk_shade")).ok, "other faction's unit")
	core.state.players[0].resources["gold"] = 0
	assert_false(core.submit(RecruitCommand.create(0, citadel.id, "dawn_archer")).ok, "too poor")


func test_a_unique_unit_is_recruited_only_while_its_player_has_none() -> void:
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	# No faction recruits a unique unit at the moment: this one does for the test, which puts the shared content back.
	var faction: FactionDef = core.content.get_faction(core.state.players[0].faction_id)
	var recruits: PackedStringArray = faction.recruits.duplicate()
	faction.recruits.append("chronomancer")
	assert_true(core.content.get_unit("chronomancer").tags.has(RecruitCommand.UNIQUE_TAG))
	var first: CommandResult = core.submit(RecruitCommand.create(0, citadel.id, "chronomancer"))
	var second: CommandResult = core.submit(RecruitCommand.create(0, citadel.id, "chronomancer"))
	for army: ArmyState in core.state.armies_of(0, true):
		army.units = army.units.filter(func(member: UnitState) -> bool: return member.def_id != "chronomancer")
	var third: CommandResult = core.submit(RecruitCommand.create(0, citadel.id, "chronomancer"))
	faction.recruits = recruits
	assert_true(first.ok, first.reason)
	assert_false(second.ok, "only one")
	assert_string_contains(second.reason, "only one")
	assert_true(third.ok, "again once they are gone")


func test_cannot_recruit_at_someone_elses_site() -> void:
	var village: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 1)
	assert_false(core.submit(RecruitCommand.create(0, village.id, "dawn_herald")).ok)


func test_recruit_commands_survive_saving_and_replay() -> void:
	var real: GameCore = TestFixtures.new_core(77)
	var citadel: SiteState = real.state.sites_of(0)[0]
	assert_true(real.submit(RecruitCommand.create(0, citadel.id, real.content.get_faction(real.state.players[0].faction_id).recruits[0])).ok)
	real.submit(EndTurnCommand.create(0))
	var loaded: GameCore = GameCore.from_save_dict(real.content, real.to_save_dict())
	assert_eq(loaded.state.checksum(), real.state.checksum())
	var replayed: GameCore = GameCore.replay(real.content, real.setup, real.command_log)
	assert_eq(replayed.state.checksum(), real.state.checksum())

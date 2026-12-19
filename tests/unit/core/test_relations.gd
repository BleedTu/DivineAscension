extends GutTest
## Relations between players ([Relations]): factions start as data/factions.json says; friends and allies cannot
## attack each other, do not block each other's way and cannot take each other's sites; battles and sites taken
## turn a pair hostile; grudges fade with time; irredeemable never changes; war can be declared.

const ROWS: PackedStringArray = ["ppppp", "ppppp", "ppppp"]

var core: GameCore


func before_each() -> void:
	core = TestFixtures.arena(ROWS)


func _army(owner_id: int, cell: Vector2i) -> ArmyState:
	return TestFixtures.add_army(core, owner_id, cell, {"dawn_herald": 1, "dawn_swordsman": 12} as Dictionary[String, int])


func test_factions_start_as_their_data_says() -> void:
	var fresh: GameCore = TestFixtures.new_core(3)
	assert_eq(Relations.level(fresh.content, fresh.state, 0, 1), Relations.HOSTILE, "Dawn and Dusk start hostile (placeholder)")
	var setup: GameSetup = GameSetup.create(3, fresh.content.world_order[0]).add_seat("A", "dawn_covenant", false) \
		.add_seat("B", "dawn_covenant", false)
	var twins: GameCore = GameCore.new_game(fresh.content, setup)
	assert_eq(Relations.level(twins.content, twins.state, 0, 1), Relations.NEUTRAL, "neutral when nothing is said")
	assert_eq(Relations.level(twins.content, twins.state, 0, GameState.NEUTRAL), Relations.HOSTILE, "independents are hostile")


func test_levels_follow_the_standing() -> void:
	var content: ContentDB = core.content
	assert_eq(Relations.level_of(content, content.relation_hostile_below - 1), Relations.HOSTILE)
	assert_eq(Relations.level_of(content, 0), Relations.NEUTRAL)
	assert_eq(Relations.level_of(content, content.relation_friendly_from), Relations.FRIENDLY)
	assert_eq(Relations.level_of(content, content.relation_allied_from), Relations.ALLIED)
	for shown: String in [Relations.HOSTILE, Relations.NEUTRAL, Relations.FRIENDLY, Relations.ALLIED]:
		Relations.set_level(content, core.state, 0, 1, shown)
		assert_eq(Relations.level(content, core.state, 1, 0), shown, "each level starts inside itself, either way round")


func test_allies_cannot_attack_and_do_not_block() -> void:
	Relations.set_level(core.content, core.state, 0, 1, Relations.ALLIED)
	var mine: ArmyState = _army(0, Vector2i(0, 1))
	var theirs: ArmyState = _army(1, Vector2i(1, 1))
	assert_false(Relations.can_attack(core.content, core.state, 0, 1))
	assert_true(ConquestRules.hostile_armies_at(core.content, core.state, theirs.pos, 0).is_empty())
	assert_false(MovementRules.blocked_for(core.content, core.state, 0).has(Pathfinder.node(theirs.pos)), "they do not block")
	var result: CommandResult = TestFixtures.move_and_fight(core, mine, WorldPos.at(0, Vector2i(2, 1)))
	assert_true(result.ok, "walks past them")
	assert_eq(mine.pos.cell, Vector2i(2, 1))
	assert_eq(core.state.armies.size(), 2, "nobody fought")


func test_an_allys_site_is_not_taken() -> void:
	Relations.set_level(core.content, core.state, 0, 1, Relations.FRIENDLY)
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(1, 1), 1)
	var mine: ArmyState = _army(0, Vector2i(0, 1))
	assert_true(TestFixtures.move_and_fight(core, mine, village.pos).ok)
	assert_eq(village.owner, 1, "still theirs")


func test_attacking_a_neutral_player_makes_them_hostile() -> void:
	Relations.set_level(core.content, core.state, 0, 1, Relations.NEUTRAL)
	var mine: ArmyState = _army(0, Vector2i(0, 1))
	_army(1, Vector2i(1, 1))
	var result: CommandResult = TestFixtures.move_and_fight(core, mine, WorldPos.at(0, Vector2i(1, 1)))
	assert_true(result.ok)
	var turned: bool = false
	for event: GameEvent in result.events:
		if event.type == GameEvent.RELATION_CHANGED:
			turned = DictRead.get_string(event.data, "to") == Relations.HOSTILE
	assert_true(turned, "the battle made them hostile")
	assert_eq(Relations.level(core.content, core.state, 0, 1), Relations.HOSTILE)


func test_taking_a_neutral_players_site_makes_them_hostile() -> void:
	Relations.set_level(core.content, core.state, 0, 1, Relations.NEUTRAL)
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(1, 1), 1)
	var mine: ArmyState = _army(0, Vector2i(0, 1))
	assert_true(TestFixtures.move_and_fight(core, mine, village.pos).ok)
	assert_eq(village.owner, 0)
	assert_eq(Relations.level(core.content, core.state, 0, 1), Relations.HOSTILE)


func test_grudges_fade_but_irredeemable_never_changes() -> void:
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)
	var before: int = Relations.standing(core.state, 0, 1)
	Relations.month_passed(core.content, core.state)
	assert_eq(Relations.standing(core.state, 0, 1), before + core.content.relation_recover)
	var events: Array[GameEvent] = []
	for _month: int in 100:
		core.state.turn += 1
		events.append_array(Relations.month_passed(core.content, core.state))
	assert_eq(Relations.level(core.content, core.state, 0, 1), Relations.NEUTRAL, "left alone, a war ends")
	assert_eq(Relations.standing(core.state, 0, 1), 0, "but never past 0")
	assert_eq(events.size(), 1)
	Relations.set_level(core.content, core.state, 0, 1, Relations.IRREDEEMABLE)
	for _month: int in 100:
		core.state.turn += 1
		Relations.month_passed(core.content, core.state)
	assert_eq(Relations.level(core.content, core.state, 0, 1), Relations.IRREDEEMABLE)
	assert_null(Relations.hostile_act(core.content, core.state, 0, 1, 50))


func test_a_hostile_act_this_month_stops_the_fading() -> void:
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)
	Relations.hostile_act(core.content, core.state, 0, 1, 10)
	var after_act: int = Relations.standing(core.state, 0, 1)
	Relations.month_passed(core.content, core.state)
	assert_eq(Relations.standing(core.state, 0, 1), after_act)


func test_declaring_war_breaks_an_alliance_and_is_saved() -> void:
	Relations.set_level(core.content, core.state, 0, 1, Relations.ALLIED)
	var war: DeclareWarCommand = DeclareWarCommand.create(0, 1)
	var result: CommandResult = core.submit(war)
	assert_true(result.ok)
	assert_eq(Relations.level(core.content, core.state, 0, 1), Relations.HOSTILE)
	assert_false(core.submit(DeclareWarCommand.create(0, 1)).ok, "already at war")
	assert_false(core.submit(DeclareWarCommand.create(0, 0)).ok, "not on oneself")
	var loaded: GameState = GameState.from_dict(core.state.to_dict())
	assert_eq(Relations.level(core.content, loaded, 0, 1), Relations.HOSTILE)
	Relations.set_level(core.content, core.state, 0, 1, Relations.IRREDEEMABLE)
	loaded = GameState.from_dict(core.state.to_dict())
	assert_eq(Relations.level(core.content, loaded, 0, 1), Relations.IRREDEEMABLE, "the lock is saved")
	assert_not_null(CommandCodec.from_dict(war.to_dict()), "the command can be replayed")

extends GutTest
## The Chaos level and random events (data/events.json): what each kind of effect does, and that events follow
## the game's random numbers so games replay exactly.

var core: GameCore


## Events and Chaos are switched off in the game for now; these tests check them switched on.
func before_each() -> void:
	TestFixtures.content().chaos_enabled = true
	core = TestFixtures.arena(PackedStringArray(["pppppppp", "pppppppp", "pppppppp", "pppppppp"]))


func after_all() -> void:
	TestFixtures.content().chaos_enabled = ContentDB.load_from_dir().chaos_enabled


func _event(id: String) -> EventDef:
	var def: EventDef = core.content.get_event(id)
	assert_not_null(def, "event '%s' exists" % id)
	return def


func _types(events: Array[GameEvent]) -> PackedStringArray:
	var types: PackedStringArray = PackedStringArray()
	for event: GameEvent in events:
		types.append(event.type)
	return types


func test_chaos_rises_each_month_within_its_limits() -> void:
	var start: int = core.state.chaos
	core.submit(EndTurnCommand.create(0))
	core.submit(EndTurnCommand.create(1))
	assert_eq(core.state.chaos, start + core.content.chaos_per_month)
	WorldEvents.add_chaos(core.content, core.state, 10000)
	assert_eq(core.state.chaos, core.content.chaos_max)
	WorldEvents.add_chaos(core.content, core.state, -10000)
	assert_eq(core.state.chaos, 0)


func test_events_grow_likelier_with_chaos() -> void:
	core.state.chaos = 0
	var calm: float = WorldEvents.event_chance(core.content, core.state)
	core.state.chaos = 80
	assert_gt(WorldEvents.event_chance(core.content, core.state), calm)


func test_an_event_without_a_target_does_nothing() -> void:
	assert_true(WorldEvents.happen(core.content, core.state, _event("plague"), 0).is_empty(), "no army to strike")
	assert_true(WorldEvents.happen(core.content, core.state, _event("bountiful_harvest"), 0).is_empty(), "no village")


func test_resources_are_gained_and_never_lost_below_zero() -> void:
	TestFixtures.add_site(core, "village", Vector2i(2, 2), 0)
	var gold: int = core.state.players[0].resources["gold"]
	var events: Array[GameEvent] = WorldEvents.happen(core.content, core.state, _event("bountiful_harvest"), 0)
	assert_eq(_types(events)[0], GameEvent.WORLD_EVENT)
	assert_string_contains(DictRead.get_string(events[0].data, "text"), "Village")
	assert_eq(core.state.players[0].resources["gold"], gold + _event("bountiful_harvest").effects[0].amount["gold"])
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	core.state.players[0].resources["gold"] = 5
	var size: int = army.units.size()
	WorldEvents.happen(core.content, core.state, _event("sellswords"), 0)
	assert_eq(core.state.players[0].resources["gold"], 0)
	assert_eq(army.units.size(), size + _event("sellswords").effects[0].count)


func test_sellswords_join_only_who_can_lead_them() -> void:
	core.state.players[0].resources["gold"] = 100
	var builder: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"builder": 1})
	var full: ArmyState = TestFixtures.add_army(core, 0, Vector2i(2, 0), {"dawn_herald": 1})
	while Leadership.room(core.content, full) > 2:
		full.units.append(UnitState.create(core.state.new_id(), core.content.get_unit("dawn_spearman")))
	assert_true(WorldEvents.happen(core.content, core.state, _event("sellswords"), 0).is_empty(), "a builder and a full army")
	assert_eq(core.state.players[0].resources["gold"], 100, "nothing is paid")
	assert_eq(core.state.armies_of(0, true).size(), 2, "nobody is left on the tile")
	var free: ArmyState = TestFixtures.add_army(core, 0, Vector2i(4, 0), {"dawn_herald": 1})
	for _count: int in 5:
		WorldEvents.happen(core.content, core.state, _event("sellswords"), 0)
	assert_eq([builder.units.size(), free.units.size()], [1, 16])
	assert_eq(free.units[15].def_id, "sellsword", "no bandits")
	assert_eq(core.state.armies_of(0, true).size(), 3)


func test_plague_hurts_but_never_kills_and_a_spring_heals() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 4})
	army.units[1].hp = 1
	WorldEvents.happen(core.content, core.state, _event("plague"), 0)
	assert_eq(army.units.size(), 5)
	assert_eq(army.units[1].hp, 1)
	assert_lt(army.units[0].hp, core.content.get_unit("dawn_herald").hp)
	WorldEvents.happen(core.content, core.state, _event("healing_spring"), 0)
	assert_eq(army.units[0].hp, core.content.get_unit("dawn_herald").hp)


func test_omens_raise_chaos() -> void:
	core.state.chaos = 20
	WorldEvents.happen(core.content, core.state, _event("omens"), 0)
	assert_eq(core.state.chaos, 20 + _event("omens").effects[0].chaos)


func test_a_revolt_takes_an_unguarded_site_but_not_a_guarded_one() -> void:
	var guarded: SiteState = TestFixtures.add_site(core, "village", Vector2i(1, 1), 0)
	TestFixtures.add_army(core, 0, Vector2i(1, 1), {"dawn_herald": 1})
	assert_true(WorldEvents.happen(core.content, core.state, _event("revolt"), 0).is_empty(), "the only village has an army on it")
	var open: SiteState = TestFixtures.add_site(core, "town", Vector2i(5, 2), 0)
	var events: Array[GameEvent] = WorldEvents.happen(core.content, core.state, _event("revolt"), 0)
	assert_has(_types(events), GameEvent.SITE_CAPTURED)
	assert_eq(open.owner, GameState.NOBODY)
	assert_eq(guarded.owner, 0)
	assert_eq(core.state.armies_at(open.pos)[0].owner, GameState.NEUTRAL, "the rebels hold it")


func test_citadels_never_revolt() -> void:
	TestFixtures.add_site(core, "citadel", Vector2i(1, 1), 0)
	var rift: EventDef = _event("chaos_rift")
	assert_true(WorldEvents.happen(core.content, core.state, rift, 0).is_empty())


func test_beasts_appear_near_the_players_lands() -> void:
	var site: SiteState = TestFixtures.add_site(core, "village", Vector2i(3, 2), 0)
	var events: Array[GameEvent] = WorldEvents.happen(core.content, core.state, _event("wandering_beasts"), 0)
	assert_eq(events.size(), 1)
	var beasts: Array[ArmyState] = core.state.armies_of(GameState.NEUTRAL)
	assert_eq(beasts.size(), 1)
	var gap: Vector2i = (beasts[0].pos.cell - site.pos.cell).abs()
	assert_true(maxi(gap.x, gap.y) <= 3 and gap != Vector2i.ZERO)


func test_a_cache_gives_an_item() -> void:
	var army: ArmyState = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1})
	var events: Array[GameEvent] = WorldEvents.happen(core.content, core.state, _event("buried_cache"), 0)
	assert_eq(army.items.size(), 1)
	assert_has(_types(events), GameEvent.ITEM_FOUND)
	assert_string_contains(DictRead.get_string(events[0].data, "text"), core.content.get_item(army.items[0].def_id).name)


func test_games_with_events_replay_exactly() -> void:
	var game: GameCore = TestFixtures.new_core(11)
	var happened: int = 0
	for _month: int in 50:
		for _seat: int in game.state.players.size():
			for event: GameEvent in game.submit(EndTurnCommand.create(game.state.current().id)).events:
				if event.type == GameEvent.WORLD_EVENT:
					happened += 1
	assert_gt(happened, 0, "events happened over 50 months")
	var replayed: GameCore = GameCore.replay(game.content, game.setup, game.command_log)
	assert_eq(replayed.state.checksum(), game.state.checksum())


func test_random_events_can_be_switched_off() -> void:
	var setup: GameSetup = TestFixtures.two_humans(3)
	setup.random_events = false
	var game: GameCore = GameCore.new_game(core.content, setup)
	for _month: int in 40:
		for _seat: int in game.state.players.size():
			for event: GameEvent in game.submit(EndTurnCommand.create(game.state.current().id)).events:
				assert_ne(event.type, GameEvent.WORLD_EVENT)
	assert_eq(GameSetup.from_dict(setup.to_dict()).random_events, false)


func test_everything_can_be_switched_off_by_the_rules() -> void:
	core.content.chaos_enabled = false
	var game: GameCore = TestFixtures.new_core(11)
	game.state.chaos = 60
	for _month: int in 50:
		for _seat: int in game.state.players.size():
			for event: GameEvent in game.submit(EndTurnCommand.create(game.state.current().id)).events:
				assert_ne(event.type, GameEvent.WORLD_EVENT, "also in a game that began with events")
	WorldEvents.add_chaos(core.content, game.state, 5)
	assert_eq(game.state.chaos, 60)

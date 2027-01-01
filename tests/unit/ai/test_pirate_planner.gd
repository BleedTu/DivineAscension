extends GutTest
## The AI player's deals with the pirates ([PiratePlanner]).

var core: GameCore
var seat: PlayerState


func before_each() -> void:
	core = TestFixtures.arena(PackedStringArray(["~~~~~~~~~~", "~p~~pppp~~", "~~~~~~~~~~"]))
	var content: ContentDB = core.content
	core.state.turn = 40
	core.state.worlds[0].def_id = content.pirates.worlds[0]
	seat = PlayerState.new()
	seat.id = core.state.players.size()
	seat.faction_id = content.pirates.id
	seat.npc = true
	core.state.players.append(seat)
	TestFixtures.add_site(core, "pirate_port", Vector2i(1, 1), seat.id)
	TestFixtures.add_army(core, seat.id, Vector2i(1, 1), {"pirate": 20})
	Pirates._growl(content, core.state, seat)


func test_it_pays_when_they_could_come() -> void:
	core.state.players[0].resources["gold"] = 1000
	assert_true(PiratePlanner.deal(core, 0).is_empty(), "nothing to lose")
	TestFixtures.add_site(core, "village", Vector2i(5, 1), 0)
	core.state.players[0].resources["gold"] = 200
	assert_true(PiratePlanner.deal(core, 0).is_empty(), "too poor")
	core.state.players[0].resources["gold"] = 1000
	assert_eq(PiratePlanner.deal(core, 0).size(), 1)
	assert_true(seat.tributes.has(0))


func test_it_sends_them_against_an_enemy() -> void:
	TestFixtures.add_site(core, "village", Vector2i(5, 1), 1)
	core.state.players[0].resources["gold"] = 1000
	Relations.set_level(core.content, core.state, 0, 1, Relations.NEUTRAL)
	assert_true(PiratePlanner.deal(core, 0).is_empty(), "no enemy")
	Relations.set_level(core.content, core.state, 0, 1, Relations.HOSTILE)
	assert_eq(PiratePlanner.deal(core, 0).size(), 1)
	assert_eq(seat.hired_against, 1)

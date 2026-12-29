extends GutTest
## The debug panel's cheats ([DebugCommand]): each does what it says, only for humans while debug tools are
## on, counts as a cheat, and survives saving and replaying like any other command.

const ROWS: PackedStringArray = ["ppppp", "ppppp", "ppppp"]

var core: GameCore
var army: ArmyState


func before_each() -> void:
	core = TestFixtures.arena(ROWS)
	core.content.debug_tools = true
	army = TestFixtures.add_army(core, 0, Vector2i(0, 0), {"dawn_herald": 1, "dawn_spearman": 2})


func _cheat(action: String) -> DebugCommand:
	var command: DebugCommand = DebugCommand.create(0, action)
	command.army_id = army.id
	return command


func test_resources_and_recruiting_again() -> void:
	var gold: int = core.state.players[0].resources["gold"]
	var command: DebugCommand = _cheat("resources")
	command.amount = 1000
	assert_true(core.submit(command).ok)
	assert_eq(core.state.players[0].resources["gold"], gold + 1000)
	var citadel: SiteState = TestFixtures.add_site(core, "citadel", Vector2i(0, 0), 0)
	citadel.recruited_turn = core.state.turn
	citadel.recruited_count = 3
	assert_true(core.submit(_cheat("refill_slots")).ok)
	assert_eq(citadel.slots_left(3, core.state.turn), 3)
	assert_eq(core.state.cheats, 2, "every cheat is counted")


func test_army_cheats() -> void:
	var add: DebugCommand = _cheat("add_units")
	add.def_id = "chronomancer"
	add.count = 2
	assert_true(core.submit(add).ok)
	assert_eq(army.units.size(), 3, "commanders do not join it")
	var beside: Array[ArmyState] = core.state.armies_at(army.pos).filter(func(other: ArmyState) -> bool: return other.id != army.id)
	assert_eq(beside.size(), 2, "each has an army of their own")
	for other: ArmyState in beside:
		assert_eq([other.owner, other.leaderless(), other.ap > 0], [0, false, true], "ready to move")
		core.state.remove_army(other.id)
	add.def_id = "dawn_archer"
	assert_true(core.submit(add).ok)
	assert_eq(army.units.size(), 5)
	army.units[1].hp = 1
	assert_true(core.submit(_cheat("heal")).ok)
	assert_eq(army.units[1].hp, core.content.get_unit(army.units[1].def_id).hp)
	army.ap = 0
	assert_true(core.submit(_cheat("refill")).ok)
	assert_eq(army.ap, army.max_ap(core.content))
	var item: DebugCommand = _cheat("give_item")
	item.def_id = "iron_helm"
	assert_true(core.submit(item).ok)
	assert_eq(army.items.size(), 1)
	var jump: DebugCommand = _cheat("teleport")
	jump.pos = WorldPos.at(0, Vector2i(4, 2))
	assert_true(core.submit(jump).ok)
	assert_eq(army.pos.cell, Vector2i(4, 2))
	assert_true(core.submit(_cheat("kill")).ok)
	assert_null(core.state.get_army(army.id))


func test_units_appear_on_a_tile_as_an_army_of_yours() -> void:
	var spawn: DebugCommand = _cheat("spawn_units")
	spawn.def_id = "immunis"
	spawn.count = 5
	assert_false(core.submit(spawn).ok, "no tile picked")
	spawn.pos = WorldPos.at(0, Vector2i(3, 1))
	assert_true(core.submit(spawn).ok)
	var made: ArmyState = core.state.armies_at(spawn.pos)[0]
	assert_eq([made.owner, made.units.size(), made.leaderless()], [0, 6, false], "five, and one to lead them")
	assert_gt(made.ap, 0, "ready to move")
	spawn.def_id = "void_regent"
	spawn.count = 1
	spawn.pos = WorldPos.at(0, Vector2i(3, 2))
	assert_true(core.submit(spawn).ok)
	assert_eq(core.state.armies_at(spawn.pos)[0].units.size(), 1, "a commander leads himself")
	spawn.count = 3
	spawn.pos = WorldPos.at(0, Vector2i(4, 2))
	assert_true(core.submit(spawn).ok)
	assert_eq(core.state.armies_at(spawn.pos).size(), 3, "three commanders are three armies")
	TestFixtures.add_army(core, GameState.NEUTRAL, Vector2i(4, 0), {"militia": 1})
	spawn.pos = WorldPos.at(0, Vector2i(4, 0))
	assert_false(core.submit(spawn).ok, "not among enemies")
	var again: DebugCommand = CommandCodec.from_dict(spawn.to_dict())
	assert_eq(again.to_dict(), spawn.to_dict())


func test_map_cheats() -> void:
	var village: SiteState = TestFixtures.add_site(core, "village", Vector2i(2, 1))
	var spawn: DebugCommand = _cheat("spawn_group")
	spawn.def_id = "village_militia"
	spawn.pos = village.pos
	assert_true(core.submit(spawn).ok)
	assert_eq(core.state.armies_at(village.pos).size(), 1)
	var take: DebugCommand = _cheat("take_site")
	take.pos = village.pos
	take.owner = 1
	assert_true(core.submit(take).ok)
	assert_eq(village.owner, 1, "it can go to another player")
	assert_eq(core.state.armies_at(village.pos).size(), 0, "its neutral guards leave")


func test_cheats_need_debug_tools_a_human_and_a_target() -> void:
	assert_false(core.submit(_cheat("nonsense")).ok)
	var nowhere: DebugCommand = _cheat("teleport")
	assert_false(core.submit(nowhere).ok, "no tile picked")
	var nobody: DebugCommand = _cheat("heal")
	nobody.army_id = 0
	assert_false(core.submit(nobody).ok, "no army selected")
	core.content.debug_tools = false
	assert_false(core.submit(_cheat("heal")).ok, "debug tools off")
	core.content.debug_tools = true
	core.state.players[0].is_ai = true
	assert_false(core.submit(_cheat("heal")).ok, "the AI never cheats")
	assert_eq(core.state.cheats, 0)


func test_cheats_survive_saving_and_replay() -> void:
	var real: GameCore = TestFixtures.new_core(77)
	real.content.debug_tools = true
	var gold: DebugCommand = DebugCommand.create(0, "resources")
	gold.amount = 500
	assert_true(real.submit(gold).ok)
	var add: DebugCommand = DebugCommand.create(0, "add_units")
	add.army_id = real.state.armies_of(0)[0].id
	add.def_id = "dawn_archer"
	add.count = 3
	assert_true(real.submit(add).ok)
	var jump: DebugCommand = DebugCommand.create(0, "teleport")
	jump.army_id = add.army_id
	jump.pos = WorldPos.at(0, Vector2i(1, 1))
	assert_true(real.submit(jump).ok)
	real.submit(EndTurnCommand.create(0))
	var loaded: GameCore = GameCore.from_save_dict(real.content, real.to_save_dict())
	assert_eq(loaded.state.checksum(), real.state.checksum())
	assert_eq(loaded.state.cheats, 3, "the save shows it was cheated")
	var replayed: GameCore = GameCore.replay(real.content, real.setup, real.command_log)
	assert_eq(replayed.state.checksum(), real.state.checksum())


func test_next_level_gives_every_unit_its_next_experience_level() -> void:
	assert_true(core.submit(_cheat("level_up")).ok)
	for unit: UnitState in army.units:
		assert_eq(Experience.level_of(core.content, unit), 1)
	assert_true(core.submit(_cheat("level_up")).ok)
	assert_eq(Experience.level_of(core.content, army.units[1]), 2)


func test_every_button_of_the_panel_sends_a_cheat_that_exists() -> void:
	var finder: RegEx = RegEx.create_from_string("_cheat\\(\"([a-z_]+)\"\\)")
	var sent: PackedStringArray = PackedStringArray()
	for found: RegExMatch in finder.search_all(FileAccess.get_file_as_string("res://game/ui/debug_panel.gd")):
		sent.append(found.get_string(1))
	assert_gt(sent.size(), 10)
	for action: String in sent:
		assert_true(DebugCommand.ACTIONS.has(action), action)

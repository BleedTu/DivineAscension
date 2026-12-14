class_name GameCore
extends RefCounted
## The rules engine of one game: its content, state, setup and the log of every accepted command.
##
## Responsible for: starting games, accepting or refusing commands, and saving, loading and replaying games.
## The presentation (game/) and the AI (ai/) talk to the game only through this class.
## Must never: draw, play sounds, read input or touch the scene tree. Nothing in core/ may refer to game/.

## Bump when the save layout changes in a way old saves cannot be read.
const SAVE_FORMAT: int = 1

var content: ContentDB
var setup: GameSetup
var state: GameState
## Every accepted command in order. Setup + log rebuild the game exactly (see [method replay]).
var command_log: Array[Command] = []


## Starts a new game. Returns null when the setup does not fit the content (see [method GameSetup.validate]).
static func new_game(game_content: ContentDB, game_setup: GameSetup) -> GameCore:
	if not game_content.errors.is_empty() or not game_setup.validate(game_content).is_empty():
		return null
	var core: GameCore = GameCore.new()
	core.content = game_content
	core.setup = game_setup
	core.state = _initial_state(game_content, game_setup)
	return core


static func _initial_state(game_content: ContentDB, game_setup: GameSetup) -> GameState:
	var initial: GameState = GameState.new()
	initial.rng = GameRng.from_seed(game_setup.game_seed)
	var world_def: WorldDef = game_content.get_world(game_setup.world_id)
	var generated: WorldGenerator.Result = WorldGenerator.generate(game_content, world_def, initial.rng, game_setup.seats.size())
	initial.worlds.append(generated.map)
	for seat_index: int in game_setup.seats.size():
		var seat: GameSetup.Seat = game_setup.seats[seat_index]
		var faction: FactionDef = game_content.get_faction(seat.faction_id)
		var player: PlayerState = PlayerState.new()
		player.id = seat_index
		player.name = seat.name
		player.faction_id = faction.id
		player.is_ai = seat.is_ai
		player.resources.assign(faction.start_resources)
		initial.players.append(player)
		var start: Vector2i = generated.starts[mini(seat_index, generated.starts.size() - 1)]
		var army: ArmyState = ArmyState.new()
		army.id = initial.new_id()
		army.owner = player.id
		army.pos = WorldPos.at(0, start)
		army.units.append(UnitState.create(initial.new_id(), game_content.get_unit(faction.commander)))
		for unit_id: String in faction.start_units:
			for _i: int in faction.start_units[unit_id]:
				army.units.append(UnitState.create(initial.new_id(), game_content.get_unit(unit_id)))
		army.ap = army.max_ap(game_content)
		initial.armies[army.id] = army
	return initial


## Checks [param command] against the rules and, when allowed, applies it and logs it.
func submit(command: Command) -> CommandResult:
	if command == null:
		return CommandResult.refused("No command.")
	if command.player != state.current().id:
		return CommandResult.refused("It is not your turn.")
	var check: CommandResult = command.validate(content, state)
	if not check.ok:
		return check
	var events: Array[GameEvent] = command.apply(content, state)
	command_log.append(command)
	return CommandResult.accepted(events)


## Where [param army_id] can move this month; null when there is no such army. For the UI and the AI.
func reach_of(army_id: int) -> Pathfinder.Reach:
	var army: ArmyState = state.get_army(army_id)
	if army == null:
		return null
	return MovementRules.reach_of(content, state, army)


## Everything needed to continue this game later, as JSON-ready data.
func to_save_dict() -> Dictionary:
	var log_list: Array[Dictionary] = []
	for command: Command in command_log:
		log_list.append(command.to_dict())
	return {"format": SAVE_FORMAT, "setup": setup.to_dict(), "state": state.to_dict(), "commands": log_list}


## Continues a saved game. Returns null when the save is damaged or from an incompatible version.
static func from_save_dict(game_content: ContentDB, data: Dictionary) -> GameCore:
	if DictRead.get_int(data, "format") != SAVE_FORMAT:
		return null
	var game_state: GameState = GameState.from_dict(DictRead.get_dict(data, "state"))
	if game_state == null:
		return null
	var core: GameCore = GameCore.new()
	core.content = game_content
	core.setup = GameSetup.from_dict(DictRead.get_dict(data, "setup"))
	core.state = game_state
	for entry: Dictionary in DictRead.get_dict_array(data, "commands"):
		var command: Command = CommandCodec.from_dict(entry)
		if command == null:
			return null
		core.command_log.append(command)
	return core


## Rebuilds a game from its setup by submitting [param commands] in order. Returns null when any command is
## refused, which means the commands do not belong to this setup (or the rules changed since they were made).
static func replay(game_content: ContentDB, game_setup: GameSetup, commands: Array[Command]) -> GameCore:
	var core: GameCore = new_game(game_content, game_setup)
	if core == null:
		return null
	for command: Command in commands:
		if not core.submit(command).ok:
			return null
	return core

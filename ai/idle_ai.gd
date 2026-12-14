class_name IdleAi
extends RefCounted
## Placeholder AI for Phase 0: it ends its turn without acting. The real AI arrives in Phase 3.
##
## Responsible for: showing the AI contract. An AI reads the game through [GameCore] and returns the
## commands it wants to give; it gets no special access and submits exactly what a human could.


## The commands [param player_id] gives this turn, in order.
static func choose_commands(_core: GameCore, player_id: int) -> Array[Command]:
	return [EndTurnCommand.create(player_id)]


## Plays every AI turn that is due, stopping at the next human player.
## Stops after one full round when every player is an AI, so an all-AI game cannot loop forever.
static func run_ai_turns(core: GameCore) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var turns_left: int = core.state.players.size()
	while core.state.current().is_ai and turns_left > 0:
		turns_left -= 1
		for command: Command in choose_commands(core, core.state.current().id):
			var result: CommandResult = core.submit(command)
			events.append_array(result.events)
	return events

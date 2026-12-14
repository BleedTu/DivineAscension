class_name TurnResolver
extends RefCounted
## The turn order: players act one after another; after the last one, the month is resolved for every world.
##
## Responsible for: passing the turn on and running the end-of-month steps. In Phase 0 a month only
## refreshes action points; income, spawning, healing and world effects join this list in later phases.
## Every step loops over ALL worlds, including ones no player is looking at.


static func end_player_turn(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = [GameEvent.make(GameEvent.TURN_ENDED, {"player": state.current().id})]
	state.current_player += 1
	if state.current_player >= state.players.size():
		state.current_player = 0
		events.append_array(resolve_month(content, state))
	events.append(GameEvent.make(GameEvent.PLAYER_TURN_STARTED, {"player": state.current().id}))
	return events


static func resolve_month(content: ContentDB, state: GameState) -> Array[GameEvent]:
	state.turn += 1
	for army_id: int in state.army_ids_sorted():
		var army: ArmyState = state.armies[army_id]
		army.ap = army.max_ap(content)
	return [GameEvent.make(GameEvent.MONTH_STARTED, {"turn": state.turn})]

class_name MovementRules
extends RefCounted
## Where armies may move: wraps the [Pathfinder] with the game's rules about who blocks whom.
## Enemy armies block their tile (fighting them comes in Phase 1); friendly armies may share a tile.


static func reach_of(content: ContentDB, state: GameState, army: ArmyState) -> Pathfinder.Reach:
	var blocked: Dictionary[Vector2i, bool] = {}
	for army_id: int in state.army_ids_sorted():
		var other: ArmyState = state.armies[army_id]
		if other.owner != army.owner and other.pos.world == army.pos.world:
			blocked[other.pos.cell] = true
	var map: WorldMap = state.worlds[army.pos.world]
	return Pathfinder.reachable(content, map, army.pos.world, army.pos.cell, army.ap, blocked)

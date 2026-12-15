class_name GameEvent
extends RefCounted
## Something that happened in the game, reported by the core so the presentation can show it
## (animate a move, play a battle, show a message). Events describe; they never change the state.

const ARMY_MOVED: String = "army_moved"
const TURN_ENDED: String = "turn_ended"
const PLAYER_TURN_STARTED: String = "player_turn_started"
const MONTH_STARTED: String = "month_started"
const BATTLE: String = "battle"
const SITE_CAPTURED: String = "site_captured"
const LAIR_CLEARED: String = "lair_cleared"
const LAIR_GREW: String = "lair_grew"
const ARMY_DESTROYED: String = "army_destroyed"
const INCOME: String = "income"
const RECRUITED: String = "recruited"
const WORLD_TAMED: String = "world_tamed"
## An army stepped through a gate: army, owner, from (world index), to (world index).
const GATE_CROSSED: String = "gate_crossed"

var type: String = ""
var data: Dictionary = {}


static func make(event_type: String, event_data: Dictionary = {}) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = event_type
	event.data = event_data
	return event


func _to_string() -> String:
	return "%s %s" % [type, data]

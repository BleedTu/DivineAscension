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
## A ritual was cast: player, army, ritual, and for summons unit and count.
const RITUAL_CAST: String = "ritual_cast"
## A Rite of Ascension began: player, months, shrines.
const ASCENSION_BEGUN: String = "ascension_begun"
## A running rite moved on a month: player, months_left.
const ASCENSION_PROGRESS: String = "ascension_progress"
## A running rite failed because its holy sites were lost: player.
const ASCENSION_BROKEN: String = "ascension_broken"
## A player has no army and no site to recruit one: player.
const PLAYER_ELIMINATED: String = "player_eliminated"
## The game is over: player, victory ("conquest" or "ascension").
const GAME_WON: String = "game_won"
## An army got an item: {player, army, item, def, source (site, event, ritual, loot)}.
const ITEM_FOUND: String = "item_found"
## An item was put on, taken off or handed to another army: {player, army, item, to_army?, bearer}.
const ITEM_MOVED: String = "item_moved"
## A random event happened: {event, player, text, army?, pos?}.
const WORLD_EVENT: String = "world_event"

var type: String = ""
var data: Dictionary = {}


static func make(event_type: String, event_data: Dictionary = {}) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = event_type
	event.data = event_data
	return event


func _to_string() -> String:
	return "%s %s" % [type, data]

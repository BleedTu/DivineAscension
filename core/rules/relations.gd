class_name Relations
extends RefCounted
## Relations between players ([member GameState.relations]): one standing for each pair, from -100 to 100, read
## as a level ([method level]): irredeemable, hostile, neutral, friendly or allied. The thresholds, the starting
## standing of each level and how acts move it are in data/rules.json "relations"; each faction's starting
## relations in data/factions.json "relations".
##
## - Who fights whom: a player may attack the armies, garrisons and sites of a player it is neutral, hostile or
##   irredeemable toward ([method can_attack]); friendly and allied players do not block each other's way, and
##   their sites cannot be taken. Independents (monsters, bandits) are hostile to everyone, always.
## - Acts: a battle, or a site taken, makes the pair at least hostile and lowers the standing further
##   ([method hostile_act]). A player may declare war on a friend or an ally ([DeclareWarCommand]).
## - Grudges fade: each month without a hostile act between them, a standing below 0 rises by
##   [member ContentDB.relation_recover] toward 0 ([method month_passed]), so a war left alone turns back to
##   neutral in time. An irredeemable pair never changes.

const IRREDEEMABLE: String = "irredeemable"
const HOSTILE: String = "hostile"
const NEUTRAL: String = "neutral"
const FRIENDLY: String = "friendly"
const ALLIED: String = "allied"
const LEVELS: PackedStringArray = [IRREDEEMABLE, HOSTILE, NEUTRAL, FRIENDLY, ALLIED]
const LOWEST: int = -100
const HIGHEST: int = 100


## The key of the pair [param a], [param b] in [member GameState.relations] (the same either way round).
static func key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


## Whether [param a] and [param b] are two different players (not independents, not nobody).
static func is_pair(state: GameState, a: int, b: int) -> bool:
	return a != b and a >= 0 and b >= 0 and a < state.players.size() and b < state.players.size()


## The standing between players [param a] and [param b] (0 when never set).
static func standing(state: GameState, a: int, b: int) -> int:
	var pair: String = key(a, b)
	return state.relations[pair] if state.relations.has(pair) else 0


## The level between [param a] and [param b]; players are allied with themselves, independents hostile to all.
static func level(content: ContentDB, state: GameState, a: int, b: int) -> String:
	if a == b:
		return ALLIED
	if not is_pair(state, a, b):
		return HOSTILE
	if state.locked_relations.has(key(a, b)):
		return IRREDEEMABLE
	return level_of(content, standing(state, a, b))


## The level a standing reads as (never irredeemable: that is a lock, not a number).
static func level_of(content: ContentDB, value: int) -> String:
	if value >= content.relation_allied_from:
		return ALLIED
	if value >= content.relation_friendly_from:
		return FRIENDLY
	if value < content.relation_hostile_below:
		return HOSTILE
	return NEUTRAL


## Whether [param attacker] may attack [param defender]'s armies, garrisons and sites (and so, whether they stand
## in its way). Never its own; always independents.
static func can_attack(content: ContentDB, state: GameState, attacker: int, defender: int) -> bool:
	if attacker == defender:
		return false
	if not is_pair(state, attacker, defender):
		return true
	var shown: String = level(content, state, attacker, defender)
	return shown != FRIENDLY and shown != ALLIED


## Whether [param a] and [param b] are at war (hostile or irredeemable; independents always).
static func at_war(content: ContentDB, state: GameState, a: int, b: int) -> bool:
	var shown: String = level(content, state, a, b)
	return a != b and (shown == HOSTILE or shown == IRREDEEMABLE)


## Sets every pair of players to the starting relations of their factions (data/factions.json "relations": the
## lower of what either faction says of the other wins; neutral when neither says anything).
static func start(content: ContentDB, state: GameState) -> void:
	for a: int in state.players.size():
		for b: int in range(a + 1, state.players.size()):
			var first: String = _start_level(content, state.players[a].faction_id, state.players[b].faction_id)
			var second: String = _start_level(content, state.players[b].faction_id, state.players[a].faction_id)
			var chosen: String = first if LEVELS.find(first) <= LEVELS.find(second) else second
			for side: int in [a, b]:
				var faction: FactionDef = content.get_faction(state.players[side].faction_id)
				if faction != null and faction.hostile_to_all:
					chosen = IRREDEEMABLE
			set_level(content, state, a, b, chosen)


static func _start_level(content: ContentDB, faction_id: String, other_id: String) -> String:
	var faction: FactionDef = content.get_faction(faction_id)
	if faction == null or not faction.relations.has(other_id):
		return NEUTRAL
	return faction.relations[other_id]


## Puts [param a] and [param b] at [param new_level]'s starting standing (irredeemable: locked for good).
static func set_level(content: ContentDB, state: GameState, a: int, b: int, new_level: String) -> void:
	if not is_pair(state, a, b) or not LEVELS.has(new_level):
		return
	var pair: String = key(a, b)
	if new_level == IRREDEEMABLE:
		state.locked_relations[pair] = true
		state.relations[pair] = LOWEST
		return
	state.locked_relations.erase(pair)
	state.relations[pair] = content.relation_start[new_level] if content.relation_start.has(new_level) else 0


## A hostile act between [param actor] and [param target] ([param amount]: how much it lowers the standing): the
## pair falls to at least hostile's starting standing. Returns the event when its level changed (or null).
static func hostile_act(content: ContentDB, state: GameState, actor: int, target: int, amount: int,
		why: String = "attack") -> GameEvent:
	if not is_pair(state, actor, target):
		return null
	var pair: String = key(actor, target)
	state.relation_acts[pair] = state.turn
	if state.locked_relations.has(pair):
		return null
	var before: String = level(content, state, actor, target)
	var war_line: int = mini(content.relation_start[HOSTILE] if content.relation_start.has(HOSTILE) else -50, content.relation_hostile_below - 1)
	var lowered: int = mini(standing(state, actor, target) - amount, war_line)
	state.relations[pair] = clampi(lowered, LOWEST, HIGHEST)
	for side: int in [actor, target]:
		var faction: FactionDef = content.get_faction(state.players[side].faction_id)
		if faction != null and faction.never_forgives:
			set_level(content, state, actor, target, IRREDEEMABLE)
	return changed(content, state, actor, target, before, why)


## The event for the relation of [param a] and [param b] having changed from [param before] ([param why]: what
## changed it), or null when its level is the same.
static func changed(content: ContentDB, state: GameState, a: int, b: int, before: String, why: String) -> GameEvent:
	var now: String = level(content, state, a, b)
	if now == before:
		return null
	return GameEvent.make(GameEvent.RELATION_CHANGED, {"players": [mini(a, b), maxi(a, b)], "from": before, "to": now,
		"standing": standing(state, a, b), "by": a, "why": why})


## The month passes: every standing below 0 between players who did nothing hostile to each other this month rises
## by [member ContentDB.relation_recover], up to 0. Returns the events of levels that changed.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if content.relation_recover <= 0:
		return events
	for pair: String in state.relations.keys():
		var value: int = state.relations[pair]
		if value >= 0 or state.locked_relations.has(pair):
			continue
		if state.relation_acts.has(pair) and state.relation_acts[pair] >= state.turn:
			continue
		var players: PackedStringArray = pair.split(":")
		var a: int = players[0].to_int()
		var b: int = players[1].to_int()
		if not is_pair(state, a, b):
			continue
		var before: String = level(content, state, a, b)
		state.relations[pair] = mini(value + content.relation_recover, 0)
		var event: GameEvent = changed(content, state, a, b, before, "time")
		if event != null:
			events.append(event)
	return events

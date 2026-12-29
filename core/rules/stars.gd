class_name Stars
extends RefCounted
## The alignment of the stars, which decides how rituals of the Void turn out ([StarsDef]): some months they stand badly, then perfectly for one,
## then nobody can read them, and so on from the start. It is the same for all the world and follows from the game's seed alone.
##
## No player sees it. A Deep One can read it for captives and gems ([constant RitualDef.READ]): who has read the stars knows how they stand
## until this phase is over ([member PlayerState.stars_until]). The sleepers of a Dream Cradle always know ([method Cult.reads_stars]).
## What follows them is the Offering to the Cube ([Offering]).

const BAD: String = "bad"
const PERFECT: String = "perfect"
const UNREADABLE: String = "unreadable"
## In the order they follow each other.
const PHASES: PackedStringArray = ["bad", "perfect", "unreadable"]

class Phase:
	## One of [constant PHASES].
	var kind: String = BAD
	## Its first and its last month ([member GameState.turn]).
	var since: int = 0
	var until: int = 0


## How the stars stand [param ahead] months from now.
static func phase(content: ContentDB, state: GameState, ahead: int = 0) -> Phase:
	var month: int = state.turn + state.sky + ahead
	var now: Phase = Phase.new()
	# Every game begins somewhere in the middle of it.
	var begins: int = -state.rng.derived(["sky"]).range_int(0, content.stars.bad.x + content.stars.perfect.x + content.stars.unreadable.x - 1)
	var round_number: int = 0
	while true:
		var rng: GameRng = state.rng.derived(["sky", round_number])
		for kind: String in PHASES:
			var lasts: Vector2i = _months_of(content.stars, kind)
			var after: int = begins + rng.range_int(lasts.x, lasts.y)
			if month < after:
				now.kind = kind
				now.since = begins - state.sky
				now.until = after - 1 - state.sky
				return now
			begins = after
		round_number += 1
	return now


static func _months_of(def: StarsDef, kind: String) -> Vector2i:
	match kind:
		PERFECT:
			return def.perfect
		UNREADABLE:
			return def.unreadable
	return def.bad


## Whether player [param viewer] knows how the stars stand this month.
static func known(content: ContentDB, state: GameState, viewer: int) -> bool:
	return state.players[viewer].stars_until >= state.turn or Cult.reads_stars(content, state, viewer)


## Why nobody in [param army] can read the stars with [param ritual]; "" when somebody can.
static func refusal(content: ContentDB, state: GameState, army: ArmyState, ritual: RitualDef) -> String:
	if not army.squads().any(func(squad: ArmyState.Squad) -> bool: return content.get_unit(squad.def_id).tags.has(content.madness_tag)):
		return Lang.t("Only a Deep One can read the stars; there is none in this army.")
	if known(content, state, army.owner):
		return Lang.t("You know how the stars stand.")
	var there: int = Cult.captives_at(content, state, army)
	return "" if there >= ritual.count else Lang.t("It takes %d captives; %d are here.") % [ritual.count, there]


## A Deep One of player [param viewer] looks up: now and then it tells nothing.
static func read(content: ContentDB, state: GameState, viewer: int) -> GameEvent:
	if state.rng.range_int(1, 100) <= content.stars.fails:
		return GameEvent.make(GameEvent.STARS_READ, {"player": viewer, "phase": "", "months": 0})
	state.players[viewer].stars_until = phase(content, state).until
	return _told(content, state, viewer)


static func _told(content: ContentDB, state: GameState, viewer: int) -> GameEvent:
	var now: Phase = phase(content, state)
	return GameEvent.make(GameEvent.STARS_READ, {"player": viewer, "phase": now.kind, "months": now.until - state.turn + 1})


## A new month: whoever has sleepers who dream of the stars hears when they stand differently.
static func month_begins(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		if not player.eliminated and Cult.of(content, player) != null and Cult.reads_stars(content, state, player.id) and phase(content, state).since == state.turn:
			events.append(_told(content, state, player.id))
	return events

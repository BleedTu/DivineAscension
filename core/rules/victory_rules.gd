class_name VictoryRules
extends RefCounted
## How the game ends.
##
## - Conquest: a player who loses an army or a site and is left with no army and no site to recruit one is
##   eliminated. When only one player of several is left, they win. (Only a loss counts, so a player set up
##   with nothing, as in test arenas, stays in.)
## - Ascension: a player who started the Rite of Ascension (see [CastRitualCommand]) and still holds the holy
##   sites it needs when its months run out ascends and wins. Losing them before then breaks the rite.


## Holy sites [param player_id] holds.
static func holy_sites_of(content: ContentDB, state: GameState, player_id: int) -> int:
	var held: int = 0
	for site: SiteState in state.sites_of(player_id):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and def.holy:
			held += 1
	return held


## Eliminates the players who lost their last army and recruit site in [param happened] (a command's events)
## and ends the game by conquest when one is left. Run after every command.
static func check(content: ContentDB, state: GameState, happened: Array[GameEvent]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if state.is_over():
		return events
	var losers: Dictionary[int, bool] = {}
	for event: GameEvent in happened:
		if event.type == GameEvent.ARMY_DESTROYED:
			losers[DictRead.get_int(event.data, "owner", -1)] = true
		elif event.type == GameEvent.SITE_CAPTURED:
			losers[DictRead.get_int(event.data, "from", -1)] = true
	for player: PlayerState in state.players:
		if player.eliminated or not losers.has(player.id) or not _beaten(content, state, player.id):
			continue
		player.eliminated = true
		player.ascension_left = 0
		events.append(GameEvent.make(GameEvent.PLAYER_ELIMINATED, {"player": player.id}))
	var alive: Array[PlayerState] = state.players_alive()
	if state.players.size() > 1 and alive.size() == 1:
		events.append(_win(state, alive[0].id, "conquest"))
	return events


## Moves every running Rite of Ascension on by a month. Run once at the end of each month.
static func advance_ascensions(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		if state.is_over() or player.ascension_left <= 0:
			continue
		if holy_sites_of(content, state, player.id) < player.ascension_shrines:
			player.ascension_left = 0
			events.append(GameEvent.make(GameEvent.ASCENSION_BROKEN, {"player": player.id}))
			continue
		player.ascension_left -= 1
		if player.ascension_left == 0:
			events.append(_win(state, player.id, "ascension"))
		else:
			events.append(GameEvent.make(GameEvent.ASCENSION_PROGRESS, {"player": player.id, "months_left": player.ascension_left}))
	return events


static func _beaten(content: ContentDB, state: GameState, player_id: int) -> bool:
	if not state.armies_of(player_id).is_empty():
		return false
	for site: SiteState in state.sites_of(player_id):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and def.recruit:
			return false
	return true


static func _win(state: GameState, player_id: int, how: String) -> GameEvent:
	state.winner = player_id
	state.victory = how
	return GameEvent.make(GameEvent.GAME_WON, {"player": player_id, "victory": how})

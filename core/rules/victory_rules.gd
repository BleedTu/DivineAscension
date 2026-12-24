class_name VictoryRules
extends RefCounted
## How the game ends.
##
## - Conquest: a player who loses an army or a site and is left with no army and no site to recruit one is
##   eliminated. When only one player of several is left, they win. (Only a loss counts, so a player set up
##   with nothing, as in test arenas, stays in.) Neutral forces never count. Leaders who rebel against them take over instead ([Usurpers]).
## - Ways to win in data/victory.json, global or a faction's own: a player who meets every requirement at the
##   end of a month counts one more month; reaching the way's months wins. Missing any requirement at a month's
##   end starts the count again. (The Heavenly Throne: hold the throne and all four Heavenly Gates.)

const CONQUEST: String = "conquest"


## Whether [param player_id] meets [param requirement] right now.
static func meets(_content: ContentDB, state: GameState, player_id: int, requirement: RequirementDef) -> bool:
	var player: PlayerState = state.players[player_id]
	match requirement.kind:
		RequirementDef.HOLD:
			var held: int = 0
			for site: SiteState in state.sites_of(player_id):
				if site.def_id == requirement.target:
					held += 1
			return held >= requirement.amount
		RequirementDef.RESOURCE:
			return player.resources.get(requirement.target, 0) >= requirement.amount
		RequirementDef.UNIT:
			var count: int = 0
			for army: ArmyState in state.armies_of(player_id):
				for unit: UnitState in army.units:
					if unit.def_id == requirement.target:
						count += 1
			return count >= requirement.amount
		RequirementDef.SECRET:
			return player.secrets.has(requirement.target)
		RequirementDef.WORLD:
			var world: int = state.world_index_of(requirement.target)
			for army: ArmyState in state.armies_of(player_id):
				if army.pos.world == world:
					return true
			return false
	return false


## Whether [param player_id] meets every requirement of [param victory] right now.
static func meets_all(content: ContentDB, state: GameState, player_id: int, victory: VictoryDef) -> bool:
	for requirement: RequirementDef in victory.requires:
		if not meets(content, state, player_id, requirement):
			return false
	return true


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
		if player.eliminated or player.npc or not losers.has(player.id) or not _beaten(content, state, player.id):
			continue
		var heir: PlayerState = Usurpers.heir(state, player.id)
		if heir != null:
			# Their own leaders go on in their place.
			events.append_array(Usurpers.crown(content, state, heir))
			continue
		player.eliminated = true
		player.goal_months.clear()
		events.append(GameEvent.make(GameEvent.PLAYER_ELIMINATED, {"player": player.id}))
	var alive: Array[PlayerState] = state.players_alive()
	if state.contestants() > 1 and alive.size() == 1:
		events.append(_win(state, alive[0].id, CONQUEST))
	return events


## Counts a month toward every way to win each player meets, and breaks the count for those they no longer
## meet. The first player (by seat) to reach a way's months wins. Run once at the end of each month.
static func advance_goals(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		if state.is_over() or player.eliminated or player.npc:
			continue
		for victory: VictoryDef in content.victories_for(player.faction_id):
			var held: int = player.goal_months.get(victory.id, 0)
			if not meets_all(content, state, player.id, victory):
				if held > 0:
					player.goal_months.erase(victory.id)
					events.append(GameEvent.make(GameEvent.GOAL_BROKEN, {"player": player.id, "goal": victory.id}))
				continue
			held += 1
			player.goal_months[victory.id] = held
			if held >= victory.months:
				events.append(_win(state, player.id, victory.id))
				break
			events.append(GameEvent.make(GameEvent.GOAL_PROGRESS, {"player": player.id, "goal": victory.id,
				"months": held, "needed": victory.months}))
	return events


static func _beaten(content: ContentDB, state: GameState, player_id: int) -> bool:
	for army: ArmyState in state.armies_of(player_id):
		if not Builders.leads(content, army):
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

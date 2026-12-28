class_name Dynasty
extends RefCounted
## Who rules an NPC faction that has a dynasty ([member FactionDef.dynasty]), as the Naga have: one queen, and heirs who wait.
##
## - There is only one queen, and nobody can buy another: when she dies her throne stands empty for some months. Meanwhile nobody
##   replaces the fallen at the faction's posts.
## - Then one of the heirs who still live is crowned: the one nearest to the palace. She becomes a queen like the one before, at the palace
##   when it is still theirs, else where she is.
## - When the queen married into a player's faction ([Marriage]) her line goes on there the same way, and an elder can raise new heirs.
## - When no heir is left either, the dynasty falls for good ([member PlayerState.fallen]): those who are left stand where they are, and
##   no patrols, bands or new soldiers come any more.


## The month passes for every dynasty. Returns the news.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var faction: FactionDef = content.get_faction(player.faction_id) if player.npc and not player.eliminated and not player.fallen else null
		if faction == null or faction.dynasty == null or not holders(state, player.id, faction.dynasty.queen).is_empty():
			continue
		var heirs: Array[ArmyState] = holders(state, player.id, faction.dynasty.heir)
		if heirs.is_empty():
			player.fallen = true
			player.crowned_at = 0
			events.append(GameEvent.make(GameEvent.DYNASTY_FELL, {"faction": player.id}))
		elif player.crowned_at <= 0:
			player.crowned_at = state.turn + state.rng.range_int(faction.dynasty.months.x, faction.dynasty.months.y)
			events.append(GameEvent.make(GameEvent.QUEEN_FELL, {"faction": player.id, "heirs": heirs.size()}))
		elif state.turn >= player.crowned_at:
			player.crowned_at = 0
			events.append(_crown(content, state, player, faction, heirs))
	for player: PlayerState in state.players:
		if not player.eliminated:
			for race: String in player.kin:
				_reign_on(content, state, player, content.get_faction(player.kin[race]), events)
	return events


## The line of a queen who married into [param player]'s faction ([Marriage]) goes on under their rule. With no heir the throne stays empty
## until there is one.
static func _reign_on(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, events: Array[GameEvent]) -> void:
	if faction == null or faction.dynasty == null or not holders(state, player.id, faction.dynasty.queen).is_empty():
		player.crowned_at = 0
		return
	var heirs: Array[ArmyState] = holders(state, player.id, faction.dynasty.heir)
	if heirs.is_empty():
		player.crowned_at = 0
	elif player.crowned_at <= 0:
		player.crowned_at = state.turn + state.rng.range_int(faction.dynasty.months.x, faction.dynasty.months.y)
		events.append(GameEvent.make(GameEvent.QUEEN_FELL, {"faction": player.id, "heirs": heirs.size()}))
	elif state.turn >= player.crowned_at:
		player.crowned_at = 0
		events.append(_crown(content, state, player, faction, heirs))


## Whether the throne of [param player] stands empty now.
static func empty(player: PlayerState) -> bool:
	return player.crowned_at > 0


## The armies of [param owner] with a unit of kind [param unit_id], in id order.
static func holders(state: GameState, owner: int, unit_id: String) -> Array[ArmyState]:
	return state.armies_of(owner, true).filter(func(army: ArmyState) -> bool:
		return army.has_kind(unit_id))


## One of [param heirs] becomes queen. Returns the event.
static func _crown(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, heirs: Array[ArmyState]) -> GameEvent:
	var palace: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		palace = site if site.def_id == faction.dynasty.palace else palace
	var chosen: ArmyState = heirs[0]
	if palace != null:
		for army: ArmyState in heirs:
			if army.pos.world == palace.pos.world and (chosen.pos.world != palace.pos.world or _gap(army.pos, palace.pos) < _gap(chosen.pos, palace.pos)):
				chosen = army
	var heir: UnitState = null
	for unit: UnitState in chosen.units:
		heir = unit if heir == null and unit.def_id == faction.dynasty.heir else heir
	var queen: UnitState = UnitState.create(state.new_id(), content.get_unit(faction.dynasty.queen))
	var court: ArmyState = null
	if palace != null and not palace.pos.equals(chosen.pos):
		for army: ArmyState in state.armies_at(palace.pos):
			court = army if court == null and army.owner == player.id and army.band == null and not player.patrols.has(army.id) else court
		if court == null:
			court = ArmyState.new()
			court.id = state.new_id()
			court.owner = player.id
			court.pos = palace.pos.duplicate_pos()
			state.armies[court.id] = court
	else:
		court = chosen
	chosen.units.erase(heir)
	court.units.push_front(queen)
	court.leader_id = queen.id
	court.rest(content)
	if chosen.is_empty():
		state.remove_army(chosen.id)
	elif chosen.leader_id == heir.id:
		chosen.leader_id = 0
		for unit: UnitState in chosen.units:
			if chosen.leader_id == 0 and content.get_unit(unit.def_id).commander:
				chosen.leader_id = unit.id
	return GameEvent.make(GameEvent.QUEEN_CROWNED, {"faction": player.id, "heirs": heirs.size() - 1, "pos": court.pos.to_dict()})


static func _gap(a: WorldPos, b: WorldPos) -> int:
	return maxi(absi(a.cell.x - b.cell.x), absi(a.cell.y - b.cell.y))

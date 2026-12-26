class_name RoyalJourney
extends RefCounted
## Every two years the queen of an NPC faction ([member RealmDef.journey]) leaves her palace for the temple, with most of its guard. She stays there for some
## months and comes home. While she is away the palace is guarded by those who stayed, and nobody is hired in the place of the others. She does not
## go while an enemy is near, and turns back when she meets one stronger than her escort.


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		var realm: RealmDef = Caravans.realm_of(content, player)
		if realm == null or realm.journey.is_empty():
			continue
		var travelling: ArmyState = of(state, player, realm)
		if travelling != null:
			events.append_array(_month(content, state, player, travelling))
		elif state.turn > 0 and state.turn % realm.journey_every == 0 and player.alarms.is_empty():
			events.append_array(_set_out(content, state, player, realm))
	return events


## The queen of [param player] and her escort while they are on their way; null when she is not travelling.
static func of(state: GameState, player: PlayerState, realm: RealmDef) -> ArmyState:
	for army: ArmyState in state.armies_of(player.id, true):
		if army.band != null and army.band.def_id == realm.journey:
			return army
	return null


## Whether part of the guard of [param site] is on the way with the queen.
static func guards_away(content: ContentDB, state: GameState, player: PlayerState, site: SiteState) -> bool:
	var realm: RealmDef = Caravans.realm_of(content, player)
	var faction: FactionDef = content.get_faction(player.faction_id)
	if realm == null or realm.journey.is_empty() or faction.dynasty == null or site.def_id != faction.dynasty.palace:
		return false
	var travelling: ArmyState = of(state, player, realm)
	return travelling != null and travelling.band.home == site.id


static func _set_out(content: ContentDB, state: GameState, player: PlayerState, realm: RealmDef) -> Array[GameEvent]:
	var line: FactionDef.Line = content.get_faction(player.faction_id).dynasty
	var palace: SiteState = null
	var temple: SiteState = null
	for site: SiteState in state.sites_of(player.id):
		palace = site if line != null and site.def_id == line.palace else palace
		temple = site if site.def_id == realm.journey_to else temple
	if palace == null or temple == null or palace.pos.world != temple.pos.world or not Economy.can_afford(player, realm.journey_cost):
		return []
	var court: ArmyState = null
	var queen: UnitState = null
	for army: ArmyState in state.armies_at(palace.pos):
		if army.owner == player.id and army.band == null and army.attack_target == null and not player.patrols.has(army.id):
			for unit: UnitState in army.units:
				if unit.def_id == line.queen:
					court = army
					queen = unit
	if court == null:
		return []
	Economy.pay(player, realm.journey_cost)
	var travelling: ArmyState = NpcFactions._new_army(state, player.id, palace.pos)
	travelling.units.append(queen)
	travelling.leader_id = queen.id
	# Of every kind of soldier its share goes along; the other commanders stay.
	var count: Dictionary[String, int] = {}
	var staying: Array[UnitState] = []
	for unit: UnitState in court.units:
		if unit == queen:
			continue
		count[unit.def_id] = (count[unit.def_id] if count.has(unit.def_id) else 0) + 1
		var goes: bool = not content.get_unit(unit.def_id).commander \
			and floori(count[unit.def_id] * realm.journey_share / 100.0) > floori((count[unit.def_id] - 1) * realm.journey_share / 100.0)
		(travelling.units if goes else staying).append(unit)
	court.units = staying
	for item: ItemState in court.items.duplicate():
		if item.bearer == queen.id:
			court.items.erase(item)
			travelling.items.append(item)
	if court.units.is_empty():
		state.remove_army(court.id)
	elif court.leader_id == queen.id:
		court.leader_id = 0
		for unit: UnitState in court.units:
			if court.leader_id == 0 and content.get_unit(unit.def_id).commander:
				court.leader_id = unit.id
	travelling.rest(content)
	travelling.band = BandState.create(realm.journey, palace.id, BandState.PATROL)
	travelling.band.mark = temple.id
	travelling.band.idle = realm.journey_stay
	return [GameEvent.make(GameEvent.QUEEN_TRAVELS, {"faction": player.id, "pos": palace.pos.to_dict(), "to": temple.id})]


static func _month(content: ContentDB, state: GameState, player: PlayerState, army: ArmyState) -> Array[GameEvent]:
	var band: BandState = army.band
	var home: SiteState = state.get_site(band.home)
	var temple: SiteState = state.get_site(band.mark)
	if army.attack_target != null:
		return []
	var lost: bool = home == null or home.owner != player.id
	if lost and temple != null and temple.owner == player.id:
		home = temple
	elif lost:
		# Nowhere to go back to: she stays where she is.
		army.band = null
		return []
	if band.errand == BandState.PATROL and (temple == null or temple.owner != player.id or Caravans._in_danger(content, state, army)):
		band.errand = BandState.HOME
	if band.errand == BandState.PATROL:
		if not army.pos.equals(temple.pos):
			return _walk_to(content, state, army, temple)
		band.idle -= 1
		if band.idle < 0:
			band.errand = BandState.HOME
		return []
	if not army.pos.equals(home.pos):
		return _walk_to(content, state, army, home)
	for other: ArmyState in state.armies_at(home.pos):
		if other != army and other.owner == player.id and other.band == null and not player.patrols.has(other.id):
			army.units.append_array(other.units)
			army.items.append_array(other.items)
			other.items = []
			state.remove_army(other.id)
			break
	army.band = null
	army.rest(content)
	return []


static func _walk_to(content: ContentDB, state: GameState, army: ArmyState, site: SiteState) -> Array[GameEvent]:
	if army.band.goal == null or not army.band.goal.equals(site.pos):
		army.band.goal = site.pos.duplicate_pos()
		army.band.lose_way()
	return Gatherers._walk(content, state, army)

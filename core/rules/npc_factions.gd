class_name NpcFactions
extends RefCounted
## NPC factions ([member FactionDef.npc]), such as the Empire: seats of their own ([member PlayerState.npc]) that
## join every game with one of their worlds. They play by the players' rules: they own sites and armies, earn
## income into a real treasury and pay for every unit they raise. They take no turns and do not play to win.
##
## For now an NPC faction holds its ground: each site that names it ([member SiteDef.faction]) starts with its
## post ([member SiteDef.post]) manned for free; each month, after income, it refills every post it still holds
## from its treasury, a commander first if the post has none, then troops in the post's order, as far as it can
## pay ([method FactionDef.price_of]). Its armies do not move yet.


## Adds a seat for every NPC faction that has one of [param world_ids] among its worlds, after the players' seats.
static func add_seats(content: ContentDB, state: GameState, world_ids: PackedStringArray) -> void:
	for faction_id: String in content.npc_faction_order:
		var faction: FactionDef = content.get_faction(faction_id)
		var present: bool = false
		for world_id: String in faction.worlds:
			present = present or world_ids.has(world_id)
		if not present:
			continue
		var seat: PlayerState = PlayerState.new()
		seat.id = state.players.size()
		seat.name = faction.name
		seat.faction_id = faction.id
		seat.is_ai = true
		seat.npc = true
		seat.resources.assign(faction.start_resources)
		state.players.append(seat)


## The seat of NPC faction [param faction_id], or null when it is not in this game.
static func seat_of(state: GameState, faction_id: String) -> PlayerState:
	for player: PlayerState in state.players:
		if player.npc and player.faction_id == faction_id:
			return player
	return null


## Gives every site that names an NPC faction in this game to that faction, its post manned for free.
static func take_posts(content: ContentDB, state: GameState) -> void:
	for site_id: int in state.site_ids_sorted():
		var site: SiteState = state.sites[site_id]
		var def: SiteDef = content.get_site(site.def_id)
		if def == null or def.faction.is_empty():
			continue
		var seat: PlayerState = seat_of(state, def.faction)
		if seat == null:
			continue
		site.owner = seat.id
		var army: ArmyState = _new_army(state, seat.id, site.pos)
		for unit_id: String in def.post:
			for _i: int in def.post[unit_id]:
				_enlist(content, state, army, content.get_unit(unit_id))


## The month passes for every NPC faction: it refills the posts it holds. Returns no events yet.
static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		if not player.npc or player.eliminated:
			continue
		var faction: FactionDef = content.get_faction(player.faction_id)
		if faction == null:
			continue
		for site: SiteState in state.sites_of(player.id):
			var def: SiteDef = content.get_site(site.def_id)
			if def != null and not def.post.is_empty():
				_refill(content, state, player, faction, site, def)
	return events


## Its army at [param site] (or a new one) gets what is missing of the post, as far as [param player] can pay.
static func _refill(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef, site: SiteState,
		def: SiteDef) -> void:
	var army: ArmyState = null
	for here: ArmyState in state.armies_at(site.pos):
		if here.owner == player.id:
			army = here
			break
	var counts: Dictionary[String, int] = {}
	if army != null:
		for unit: UnitState in army.units:
			counts[unit.def_id] = (counts[unit.def_id] if counts.has(unit.def_id) else 0) + 1
	for unit_id: String in def.post:
		var unit_def: UnitDef = content.get_unit(unit_id)
		if unit_def == null:
			continue
		var missing: int = def.post[unit_id] - (counts[unit_id] if counts.has(unit_id) else 0)
		# Troops follow a commander: none are bought while the post has no commander to lead them.
		if not unit_def.commander and (army == null or army.leaderless()):
			continue
		var price: Dictionary[String, int] = faction.price_of(unit_def)
		# A unit with no price (the Kaiser) cannot be bought: once lost, it is gone.
		if price.is_empty():
			continue
		for _i: int in missing:
			if not Economy.can_afford(player, price):
				return
			Economy.pay(player, price)
			if army == null:
				army = _new_army(state, player.id, site.pos)
			_enlist(content, state, army, unit_def)


static func _new_army(state: GameState, owner_id: int, pos: WorldPos) -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.id = state.new_id()
	army.owner = owner_id
	army.pos = pos.duplicate_pos()
	state.armies[army.id] = army
	return army


## Adds a unit of [param def] to [param army]; a commander leads it when it has no leader.
static func _enlist(content: ContentDB, state: GameState, army: ArmyState, def: UnitDef) -> void:
	if def == null:
		return
	var unit: UnitState = UnitState.create(state.new_id(), def)
	army.units.append(unit)
	if def.commander and army.leaderless():
		army.leader_id = unit.id
	army.ap = army.max_ap(content)

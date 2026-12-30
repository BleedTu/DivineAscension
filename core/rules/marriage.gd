class_name Marriage
extends RefCounted
## A marriage that joins an NPC faction with a dynasty ([member FactionDef.dynasty]) to a player: its queen brings all she has, land, people,
## armies and stores. Who may ask for her hand, and what it costs, comes with religion; so far only the debug panel makes one.
##
## - Her race is kin of the player from then on ([member PlayerState.kin]): no strangers any more, with every right, and nothing to forgive.
##   Their soldiers are recruited wherever they live, their commanders now and then offer themselves ([Mercenaries]).
## - Her line goes on under the player's rule ([Dynasty]): when she dies a princess follows her. An elder can raise a new princess
##   ([member RitualDef.kin]).
## - The faction is no player of its own any more.


## Why [param player] cannot marry the queen of [param seat]; "" when they can.
static func refusal(content: ContentDB, state: GameState, player: PlayerState, seat: PlayerState) -> String:
	var faction: FactionDef = content.get_faction(seat.faction_id) if seat != null else null
	if faction == null or not seat.npc or faction.dynasty == null or player.npc or player == seat:
		return Lang.t("There is nobody to marry.")
	if seat.eliminated or seat.fallen or Dynasty.holders(state, seat.id, faction.dynasty.queen).is_empty():
		return Lang.t("No queen reigns there.")
	return ""


## The queen of [param seat] marries into [param player]'s faction. Check [method refusal] first.
static func wed(content: ContentDB, state: GameState, player: PlayerState, seat: PlayerState) -> Array[GameEvent]:
	var race: String = Governance.race_of(content, seat)
	var faction: FactionDef = content.get_faction(seat.faction_id)
	player.kin[race] = seat.faction_id
	player.standings.erase(race)
	player.standings_set.erase(race)
	Economy.add(player, seat.resources)
	seat.resources.clear()
	for site: SiteState in state.sites_of(seat.id).duplicate():
		site.owner = player.id
	# The caravans swim on as before ([Caravans]); everybody else waits for orders.
	for army: ArmyState in state.armies_of(seat.id, true).duplicate():
		army.owner = player.id
		if army.band != null and (faction.realm == null or army.band.def_id != faction.realm.caravan):
			army.band = null
		army.attack_target = null
		army.goal = null
		if army.band == null:
			Leadership.take_lead(content, army)
	seat.patrols.clear()
	seat.crowned_at = 0
	seat.eliminated = true
	for world: int in state.worlds.size():
		var map: RegionMap = RegionControl.on(state, world)
		if map == null:
			continue
		var theirs: PackedByteArray = map.strength[seat.id].duplicate()
		var mine: PackedByteArray = map.strength[player.id].duplicate()
		for tile: int in theirs.size():
			mine[tile] = mini(mine[tile] + theirs[tile], 100)
		theirs.fill(0)
		map.set_strength(seat.id, theirs)
		map.set_strength(player.id, mine)
		for index: int in map.list.size() if map.peopled else 0:
			var region: RegionMap.Region = map.list[index]
			if region.obeys == seat.id:
				# They follow their queen: nobody has conquered them.
				region.obeys = player.id
			if region.obeys == player.id:
				Governance.settle(content, state, Vector2i(world, index), player)
	return [GameEvent.make(GameEvent.QUEEN_WED, {"player": player.id, "faction": seat.id, "race": race})]

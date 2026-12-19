class_name Mercenaries
extends RefCounted
## Mercenary offers (data/mercenaries.json). At the start of every month each player's offers are rolled
## afresh from their faction's list: each offer turns up with its own chance, at most once, and is gone once
## hired ([HireMercenaryCommand]). The AI gets offers too and hires commanders ([ConquestBot]).
##
## The rolls use their own generator, made from the game's seed, the month and the player, so they never move
## the game's main random numbers.


## Rolls every player's offers for the month that is starting; an event per player who got any.
static func roll_offers(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		player.offers.clear()
		if player.eliminated or player.npc:
			continue
		var rng: GameRng = state.rng.derived([state.turn, player.id, "mercenaries"])
		for offer: MercenaryDef in content.mercenaries_for(player.faction_id):
			if rng.range_int(1, 100) <= offer.chance:
				player.offers.append(offer.id)
		if not player.offers.is_empty():
			events.append(GameEvent.make(GameEvent.MERCENARIES_OFFERED, {"player": player.id, "offers": player.offers.duplicate()}))
	return events


## "2 x Silver Knight for 90 gold".
static func describe(content: ContentDB, offer: MercenaryDef) -> String:
	var unit: UnitDef = content.get_unit(offer.unit)
	return Lang.t("%d x %s for %s") % [offer.count, unit.name if unit != null else offer.unit, Economy.describe(offer.cost)]

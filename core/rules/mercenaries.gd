class_name Mercenaries
extends RefCounted
## Mercenary offers (data/mercenaries.json). At the start of every month each player's offers are rolled
## afresh from their faction's list: each offer turns up with its own chance, at most once, and is gone once
## hired ([HireMercenaryCommand]). The AI gets offers too and hires commanders ([ConquestBot]).
##
## Sites can help ([SiteTraitDef]): an inn makes every offer likelier for its holder, a hermit offers their service to
## whoever holds their tower until hired.
##
## The rolls use their own generator, made from the game's seed, the month and the player, so they never move
## the game's main random numbers.


## However many inns someone holds, offers turn up at most this many percent more often.
const MOST_PERCENT: int = 150


## Rolls every player's offers for the month that is starting; an event per player who got any.
static func roll_offers(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		player.offers.clear()
		if player.eliminated or player.npc:
			continue
		var rng: GameRng = state.rng.derived([state.turn, player.id, "mercenaries"])
		var held: Array[SiteState] = state.sites_of(player.id)
		var more: int = 0
		for site: SiteState in held:
			for site_trait: SiteTraitDef in content.traits_of_site(site.def_id):
				more += site_trait.offers_percent
		more = mini(more, MOST_PERCENT)
		for offer: MercenaryDef in content.mercenaries_for(player.faction_id):
			if rng.range_int(1, 100) <= floori(offer.chance * (100 + more) / 100.0):
				player.offers.append(offer.id)
		for site: SiteState in held:
			for site_trait: SiteTraitDef in content.traits_of_site(site.def_id):
				if not site_trait.offer.is_empty() and not site.offer_taken and not player.offers.has(site_trait.offer):
					player.offers.append(site_trait.offer)
		if not player.offers.is_empty():
			events.append(GameEvent.make(GameEvent.MERCENARIES_OFFERED, {"player": player.id, "offers": player.offers.duplicate()}))
	return events


## [param player_id] hired [param offer_id]: when it came from a site of theirs, nobody else can be hired there.
static func taken(content: ContentDB, state: GameState, player_id: int, offer_id: String) -> void:
	for site: SiteState in state.sites_of(player_id):
		for site_trait: SiteTraitDef in content.traits_of_site(site.def_id):
			if site_trait.offer == offer_id and not site.offer_taken:
				site.offer_taken = true
				return


## "2 x Silver Knight for 90 gold".
static func describe(content: ContentDB, offer: MercenaryDef) -> String:
	var unit: UnitDef = content.get_unit(offer.unit)
	return Lang.t("%d x %s for %s") % [offer.count, unit.name if unit != null else offer.unit, Economy.describe(offer.cost)]

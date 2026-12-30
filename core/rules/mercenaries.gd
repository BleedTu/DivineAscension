class_name Mercenaries
extends RefCounted
## Mercenary offers (data/mercenaries.json). At the start of every month each player's offers are rolled
## afresh from their faction's list: each offer turns up with its own chance, at most once, and is gone once
## hired ([HireMercenaryCommand]). The AI gets offers too and hires commanders ([ConquestBot]).
##
## Sites can help ([SiteTraitDef]): an inn makes every offer likelier for its holder, a hermit offers their service to
## whoever holds their tower until hired.
##
## They cost gold only, more a head than recruits; mages want gems too ([member MercenaryDef.goods]). How many of a band come, for how much and how experienced is rolled for the
## month too ([method terms]): some are battle-hardened or veterans, who say so in their name and cost more.
##
## The rolls use their own generator, made from the game's seed, the month and the player, so they never move
## the game's main random numbers.


## However many inns someone holds, offers turn up at most this many percent more often.
const MOST_PERCENT: int = 150
## Prices are rounded to this many gold.
const ROUND_TO: int = 5


## What an offer is this month.
class Terms:
	var count: int = 1
	var gold: int = 0
	## The level of experience they have (0: none).
	var level: int = 0
	## What they cost besides gold.
	var goods: Dictionary[String, int] = {}

	func cost() -> Dictionary[String, int]:
		var all: Dictionary[String, int] = {"gold": gold}
		all.merge(goods)
		return all


## What [param offer] is for [param player_id] this month: always the same until the next.
static func terms(content: ContentDB, state: GameState, player_id: int, offer: MercenaryDef) -> Terms:
	var rng: GameRng = state.rng.derived([state.turn, player_id, "mercenaries", offer.id])
	var found: Terms = Terms.new()
	found.count = rng.range_int(offer.count, offer.count_most)
	var percent: int = 100 + rng.range_int(-content.mercenary_spread, content.mercenary_spread)
	var roll: int = rng.range_int(1, 100)
	var factor: int = 100
	if offer.seasoned:
		for level: MercenaryDef.Level in content.mercenary_levels:
			if roll <= level.chance:
				found.level = content.experience_level_index(level.level)
				factor = level.percent
				break
			roll -= level.chance
	found.gold = maxi(roundi(offer.each * found.count * percent * factor / 10000.0 / ROUND_TO), 1) * ROUND_TO
	for good: String in offer.goods:
		found.goods[good] = offer.goods[good] * found.count
	return found


## "Veteran Captain": the unit's name with the experience of [param level] before it.
static func name_of(content: ContentDB, unit: UnitDef, level: int) -> String:
	var known: ContentDB.ExperienceLevel = Experience.level_def(content, level)
	return unit.name if known == null else Lang.t("%s %s") % [Lang.t(known.name), unit.name]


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
		_roll_races(content, state, player, more)
		for site: SiteState in held:
			for site_trait: SiteTraitDef in content.traits_of_site(site.def_id):
				if not site_trait.offer.is_empty() and not site.offer_taken and not player.offers.has(site_trait.offer):
					player.offers.append(site_trait.offer)
		if not player.offers.is_empty():
			events.append(GameEvent.make(GameEvent.MERCENARIES_OFFERED, {"player": player.id, "offers": player.offers.duplicate()}))
	return events


## Commanders of other races whose people [param player] rules: those of their kin, and of strangers those who may serve and are for sale at
## all ([MercenaryDef.kin_only]).
static func _roll_races(content: ContentDB, state: GameState, player: PlayerState, more: int) -> void:
	if not state.regions:
		return
	var rng: GameRng = state.rng.derived([state.turn, player.id, "mercenaries", "races"])
	var strangers: Dictionary[String, int] = {}
	var looked: bool = false
	for offer_id: String in content.mercenary_order:
		var offer: MercenaryDef = content.mercenaries[offer_id]
		if offer.race.is_empty() or rng.range_int(1, 100) > floori(offer.chance * (100 + more) / 100.0):
			continue
		if player.kin.has(offer.race):
			player.offers.append(offer.id)
			continue
		if not looked:
			looked = true
			strangers = Governance.strangers_of(content, state, player)
		if not offer.kin_only and strangers.has(offer.race) and Governance.may_fight(content, player, offer.race):
			player.offers.append(offer.id)


## Whether the band of [param offer] comes to [param site] of its player: those of another race to a town of their people that recruits, all
## others to a citadel.
static func come_to(content: ContentDB, state: GameState, offer: MercenaryDef, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null:
		return false
	return def.recruit if offer.race.is_empty() else def.race == offer.race and RecruitCommand.slots_at(content, state, site) > 0


## [param player_id] hired [param offer_id]: when it came from a site of theirs, nobody else can be hired there.
static func taken(content: ContentDB, state: GameState, player_id: int, offer_id: String) -> void:
	for site: SiteState in state.sites_of(player_id):
		for site_trait: SiteTraitDef in content.traits_of_site(site.def_id):
			if site_trait.offer == offer_id and not site.offer_taken:
				site.offer_taken = true
				return


## "2 x Veteran Silver Knight for 220 gold": [param offer] for [param player_id] this month.
static func describe(content: ContentDB, state: GameState, player_id: int, offer: MercenaryDef) -> String:
	var unit: UnitDef = content.get_unit(offer.unit)
	var now: Terms = terms(content, state, player_id, offer)
	return Lang.t("%d x %s for %s") % [now.count, name_of(content, unit, now.level) if unit != null else offer.unit, Economy.describe(now.cost())]

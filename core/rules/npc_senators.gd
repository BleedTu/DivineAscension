class_name NpcSenators
extends RefCounted
## The NPC senators ([member FactionDef.seat_site]: a seat per villa near the Capitolum) play the Senator's rules
## in a simple form. Taxes, decrees, the ledger, coalitions and the Senate apply to them as to a player
## ([Imperium], [Decrees], [Coalitions], [Senate]); each month, before its patrol moves ([NpcFactions]), each:
## - pays compensation it owes when it can;
## - gives half its gold above [constant RESERVE] to its overlord for favor, when it may and owes nothing;
## - now and then starts a feud: when its patrol is clearly stronger than what holds a fellow senator's home near
##   its own (not one of its coalition, nor one a decree says to keep the peace with), it turns hostile and its
##   patrol marches on that home. Taking it makes that senator submit; it gives up after some months.

const RESERVE: int = 300


static func month_passed(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player: PlayerState in state.players:
		if not player.npc or player.eliminated:
			continue
		var faction: FactionDef = content.get_faction(player.faction_id)
		var lord: PlayerState = Imperium.overlord(content, state, player)
		if faction == null or faction.subject == null or lord == null:
			continue
		if player.owed > 0 and Economy.can_afford(player, {"gold": player.owed} as Dictionary[String, int]):
			events.append_array(Imperium.pay_compensation(content, state, player))
		var gold: int = player.resources["gold"] if player.resources.has("gold") else 0
		var gift: int = floori((gold - RESERVE) / 200.0) * 100
		if player.owed <= 0 and gift >= faction.subject.gold_least and Imperium.ready(state, player, Imperium.GIVE_GOLD):
			events.append_array(Imperium.give_gold(content, state, player, gift))
		events.append_array(_feud(content, state, player, faction))
	return events


static func _feud(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if player.feud >= 0:
		var site: SiteState = state.sites[player.feud] if state.sites.has(player.feud) else null
		var mate: CoalitionState = Coalitions.of(state, player.id)
		if site == null or site.owner < 0 or state.turn >= player.feud_until or (mate != null and mate.has(site.owner)) \
				or site.owner == player.id:
			player.feud = -1
		return events
	if faction.feud_chance <= 0 or state.rng.range_int(1, 100) > faction.feud_chance:
		return events
	var target: SiteState = feud_target(content, state, player, faction)
	if target == null:
		return events
	player.feud = target.id
	player.feud_until = state.turn + faction.feud_months
	player.feud_against = target.owner
	player.feud_began = state.turn
	events.append(GameEvent.make(GameEvent.FEUD_STARTED, {"player": player.id, "against": target.owner, "site": target.id}))
	var turned: GameEvent = Relations.hostile_act(content, state, player.id, target.owner, content.relation_battle, "feud")
	if turned != null:
		events.append(turned)
	return events


## The fellow senator's home [param player] would march on: the nearest within reach whose defenders its patrol
## clearly outmatches; null when there is none.
static func feud_target(content: ContentDB, state: GameState, player: PlayerState, faction: FactionDef) -> SiteState:
	var home: SiteState = state.sites[player.home_site] if state.sites.has(player.home_site) else null
	if home == null:
		return null
	var own: float = 0.0
	for army_id: int in player.patrols:
		var patrol: ArmyState = state.get_army(army_id)
		own += NpcFactions.power_of(content, [patrol]) if patrol != null else 0.0
	var mates: CoalitionState = Coalitions.of(state, player.id)
	var best: SiteState = null
	var best_gap: int = 0
	for other: PlayerState in state.players:
		if other == player or other.eliminated or Imperium.overlord(content, state, other) == null \
				or not Imperium.is_fellow(content, state, player, other.id):
			continue
		if (mates != null and mates.has(other.id)) or Decrees.at_peace_with(content, state, player, other.id):
			continue
		var site: SiteState = state.sites[other.home_site] if state.sites.has(other.home_site) else null
		if site == null or site.owner != other.id or site.pos.world != home.pos.world:
			continue
		var gap: int = maxi(absi(site.pos.cell.x - home.pos.cell.x), absi(site.pos.cell.y - home.pos.cell.y))
		var held: float = (NpcFactions.power_of(content, state.armies_at(site.pos)) + ConquestRules.garrison_power(content, state, site, player.id)) \
			* ConquestRules.wall_factor(content, site)
		if gap > faction.feud_within or own < faction.feud_odds * held:
			continue
		if best == null or gap < best_gap:
			best = site
			best_gap = gap
	return best

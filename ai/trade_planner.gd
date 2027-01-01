class_name TradePlanner
extends RefCounted
## How the AI player trades ([Merchants]): once it has troops it has one market built near its home, and outfits caravans there while it has gold to
## spare.

## It wants a market with so many troops, within so many tiles of its home, once it has the wood and the stone and so much gold. What it is worth to its
## builders: more than one more farm.
const MARKET_TROOPS: int = 25
const NEAR: int = 5
const MARKET_WORTH: float = 500.0
const MARKET_GOLD: int = 150
## So much gold stays in its treasury when it pays for one more caravan than the first.
const KEPT: int = 150


## Adds to [param found] the place for its first market.
static func add_market(core: GameCore, player_id: int, found: Array[LandPlanner.Spot]) -> void:
	var state: GameState = core.state
	var home: SiteState = state.get_site(state.players[player_id].home_site)
	if core.content.guild == null or home == null or home.owner != player_id or home.pos.world != Merchants.world_of(core.content, state) \
			or LandPlanner._troops(core, player_id) < MARKET_TROOPS \
			or state.sites_of(player_id).any(func(site: SiteState) -> bool: return core.content.get_site(site.def_id).market):
		return
	for kind: SiteDef in core.content.sites.values():
		if not kind.market or kind.build == null or not LandPlanner._has_goods(state.players[player_id], kind.build.cost) \
				or (state.players[player_id].resources["gold"] if state.players[player_id].resources.has("gold") else 0) < MARKET_GOLD:
			continue
		var at: WorldPos = _place(core, player_id, home, kind)
		if at == null:
			continue
		var spot: LandPlanner.Spot = LandPlanner.Spot.new()
		spot.pos = at
		spot.building = kind
		spot.cost = kind.build.cost
		spot.months = maxi(kind.build.months, 1)
		spot.region = state.worlds[at.world].regions.region_at(at.cell)
		spot.value = MARKET_WORTH
		found.append(spot)
		return


static func _place(core: GameCore, player_id: int, home: SiteState, kind: SiteDef) -> WorldPos:
	var map: WorldMap = core.state.worlds[home.pos.world]
	for ring: int in range(1, NEAR + 1):
		for y: int in range(home.pos.cell.y - ring, home.pos.cell.y + ring + 1):
			for x: int in range(home.pos.cell.x - ring, home.pos.cell.x + ring + 1):
				var at: WorldPos = WorldPos.at(home.pos.world, Vector2i(x, y))
				if maxi(absi(x - home.pos.cell.x), absi(y - home.pos.cell.y)) == ring and map.in_bounds(at.cell) and kind.build.terrain.has(map.terrain_at(at.cell)) \
						and core.state.site_at(at) == null and Population.obey(core.content, core.state, player_id, at) and LandPlanner.can_spare(core, at, kind.workers):
					return at
	return null


## The price of the first caravan of a market of [param player_id] that has none: it saves for that.
static func saves_for(core: GameCore, player_id: int) -> Dictionary[String, int]:
	return core.content.guild.trade.cost if _idle_market(core, player_id) != null else ({} as Dictionary[String, int])


static func _idle_market(core: GameCore, player_id: int) -> SiteState:
	for site: SiteState in core.state.sites_of(player_id):
		if RaiseCaravanCommand.raises_at(core.content, site) and Merchants.caravans_of(core.content, core.state, site) == 0:
			return site
	return null


## A caravan where one of its markets has room and it can well afford one.
static func outfit(core: GameCore, player_id: int) -> Array[GameEvent]:
	if core.content.guild == null:
		return []
	var player: PlayerState = core.state.players[player_id]
	var price: int = core.content.guild.trade.cost["gold"] if core.content.guild.trade.cost.has("gold") else 0
	if (player.resources["gold"] if player.resources.has("gold") else 0) < price + (KEPT if _idle_market(core, player_id) == null else 0):
		return []
	for site: SiteState in core.state.sites_of(player_id):
		if RaiseCaravanCommand.raises_at(core.content, site):
			var order: RaiseCaravanCommand = RaiseCaravanCommand.create(player_id, site.id)
			if order.validate(core.content, core.state).ok:
				return core.submit(order).events
	return []

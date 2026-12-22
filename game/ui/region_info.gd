class_name RegionInfo
extends RefCounted
## What the player reads about regions and control ([RegionControl]), shown by [TileBar], and the news of a region
## entering another band.


## Goods made each month, and how much of them the current player gets.
class Goods:
	var made: Dictionary[String, int] = {}
	var got: Dictionary[String, int] = {}


static func name_of(world: int, region: int) -> String:
	return Game.content.regions.name_of(Game.core.state.worlds[world].regions.list[region].words)


## The goods of the held sites of [param region], as far as the current player knows.
static func goods(world: int, region: int) -> Goods:
	var sites: Array[SiteState] = []
	for site: SiteState in RegionControl.paying_sites(Game.content, Game.core.state, world, region):
		if Sight.known_owner(Game.content, Game.core.state, Game.core.state.current().id, site) >= 0:
			sites.append(site)
	return _goods_of(sites)


## The goods made on tile [param cell], as far as the current player knows. A site nobody holds pays nobody.
static func tile_goods(world: int, cell: Vector2i) -> Goods:
	var state: GameState = Game.core.state
	var site: SiteState = state.site_at(WorldPos.at(world, cell))
	var known: int = Sight.known_owner(Game.content, state, state.current().id, site) if site != null else Sight.UNKNOWN
	if known == Sight.UNKNOWN:
		return Goods.new()
	var sites: Array[SiteState] = [site]
	var found: Goods = _goods_of(sites)
	if known < 0:
		found.got.clear()
	return found


static func _goods_of(sites: Array[SiteState]) -> Goods:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var found: Goods = Goods.new()
	var shares: Dictionary[String, int] = {}
	for site: SiteState in sites:
		var paid: Dictionary[String, int] = WorldRules.site_income(Game.content, state, site)
		for resource_id: String in paid:
			found.made[resource_id] = (found.made[resource_id] if found.made.has(resource_id) else 0) + paid[resource_id]
			shares[resource_id] = (shares[resource_id] if shares.has(resource_id) else 0) + paid[resource_id] * RegionControl.goods_of(state, me, site)
	for resource_id: String in shares:
		if shares[resource_id] >= 100:
			found.got[resource_id] = floori(shares[resource_id] / 100.0)
	return found


## Who holds the main tile of [param region], as far as the current player knows: -1 for nobody (or no site there),
## [constant Sight.UNKNOWN] when they do not know.
static func main_holder(world: int, region: int) -> int:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var pos: WorldPos = WorldPos.at(world, state.worlds[world].regions.list[region].centre)
	if not Sight.explored(state, me, pos):
		return Sight.UNKNOWN
	var site: SiteState = state.site_at(pos)
	return Sight.known_owner(Game.content, state, me, site) if site != null else -1


static func band_name(band: String) -> String:
	match band:
		"wild":
			return Lang.t("wild")
		"contested":
			return Lang.t("contested")
		"held":
			return Lang.t("held")
		"core":
			return Lang.t("core")
	return band


## The news of a [constant GameEvent.CONTROL_CHANGED].
static func news(event: GameEvent) -> String:
	var map: RegionMap = Game.core.state.worlds[DictRead.get_int(event.data, "world")].regions
	var called: String = Game.content.regions.name_of(map.list[DictRead.get_int(event.data, "region")].words)
	var band: String = DictRead.get_string(event.data, "to")
	return (Lang.t("Your control of %s grows to %d: it is %s now.") if DictRead.get_bool(event.data, "up")
		else Lang.t("Your control of %s slips to %d: it is %s now.")) % [called, DictRead.get_int(event.data, "control"), band_name(band)]

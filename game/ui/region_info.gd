class_name RegionInfo
extends RefCounted
## What the player reads about regions and control ([RegionControl]), shown by [TileBar], and the news of a region
## entering another band.


## The region's name and the current player's control of it: "Oakwood   |   your control 60, held".
static func title(world: int, region: int) -> String:
	var state: GameState = Game.core.state
	var control: int = RegionControl.control_of(Game.content, state, state.current().id, world, region)
	var mine: String = Lang.t("your control %d, %s") % [control, band_name(Game.content.regions.band_of(control).id)]
	if state.worlds[world].regions.list[region].ocean:
		mine = Lang.t("open ocean: nobody controls it")
	elif control == 0:
		mine = Lang.t("you have no control here")
	return Game.content.regions.name_of(state.worlds[world].regions.list[region].words) + "   |   " + mine


## What the region's held sites make a month and how much of it the current player gets, as far as they know; empty
## when nothing is made there.
static func goods(world: int, region: int) -> String:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var made: Dictionary[String, int] = {}
	var shares: Dictionary[String, int] = {}
	for site: SiteState in RegionControl.paying_sites(Game.content, state, world, region):
		if Sight.known_owner(Game.content, state, me, site) < 0:
			continue
		var paid: Dictionary[String, int] = WorldRules.site_income(Game.content, state, site)
		for resource_id: String in paid:
			made[resource_id] = (made[resource_id] if made.has(resource_id) else 0) + paid[resource_id]
			shares[resource_id] = (shares[resource_id] if shares.has(resource_id) else 0) + paid[resource_id] * RegionControl.goods_of(state, me, site)
	if made.is_empty():
		return ""
	var got: Dictionary[String, int] = {}
	for resource_id: String in shares:
		if shares[resource_id] >= 100:
			got[resource_id] = floori(shares[resource_id] / 100.0)
	if got.is_empty():
		return Lang.t("Made here each month: %s. You get none of it.") % Economy.describe(made)
	return Lang.t("Made here each month: %s. You get %s.") % [Economy.describe(made), Economy.describe(got)]


## Who controls tile [param cell], as far as the current player knows, and what each gets of the goods made on it:
## "This tile: You 90 (36 iron), The Empire 10 (4 iron)"; empty when nobody does.
static func tile(world: int, cell: Vector2i) -> String:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var map: RegionMap = state.worlds[world].regions
	var site: SiteState = state.site_at(WorldPos.at(world, cell))
	var made: Dictionary[String, int] = {}
	if site != null and Sight.known_owner(Game.content, state, me, site) >= 0:
		made = WorldRules.site_income(Game.content, state, site)
	var told: PackedStringArray = PackedStringArray()
	for player: int in RegionControl.strongest_at(Game.content, state, me, world, cell):
		var share: int = map.share_at(player, map.tile_of(cell))
		var called: String = Lang.t("You") if player == me else state.players[player].name
		var got: Dictionary[String, int] = {}
		for resource_id: String in made:
			if made[resource_id] * share >= 100:
				got[resource_id] = floori(made[resource_id] * share / 100.0)
		told.append(Lang.t("%s %d") % [called, share] if got.is_empty() else Lang.t("%s %d (%s)") % [called, share, Economy.describe(got)])
	return Lang.t("This tile: %s") % ", ".join(told) if not told.is_empty() else ""


## The region's main tile, where it grew from, and the site on it, as far as the player knows.
static func main_tile(world: int, region: int) -> String:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var map: WorldMap = state.worlds[world]
	var cell: Vector2i = map.regions.list[region].centre
	var pos: WorldPos = WorldPos.at(world, cell)
	if not Sight.explored(state, me, pos):
		return Lang.t("Main tile: unexplored")
	var site: SiteState = state.site_at(pos)
	var known: int = Sight.known_owner(Game.content, state, me, site) if site != null else Sight.UNKNOWN
	if known == Sight.UNKNOWN:
		var terrain: TerrainDef = Game.content.get_terrain(map.terrain_at(cell))
		return Lang.t("Main tile: %s (%d, %d), no site") % [terrain.name, cell.x, cell.y]
	var called: String = Game.content.get_site(site.def_id).name
	if known < 0:
		return Lang.t("Main tile: %s (%d, %d), held by nobody") % [called, cell.x, cell.y]
	if known == me:
		return Lang.t("Main tile: %s (%d, %d), held by you") % [called, cell.x, cell.y]
	return Lang.t("Main tile: %s (%d, %d), held by %s") % [called, cell.x, cell.y, state.players[known].name]


## The current player's strength on tile [param cell], where it is going and why: "Your strength here 50, rising to 70:
## main tile +40, home or fort +30"; empty when they have none and get none.
static func reasons(world: int, cell: Vector2i) -> String:
	var state: GameState = Game.core.state
	var me: int = state.current().id
	var map: RegionMap = state.worlds[world].regions
	var now: int = map.strength_at(me, map.tile_of(cell))
	var parts: RegionControl.Parts = RegionControl.parts_at(Game.content, state, me, world, cell)
	var goal: int = parts.total()
	if now == 0 and goal == 0:
		return ""
	var text: String = Lang.t("Your strength here %d") % now
	if goal > now:
		text = Lang.t("Your strength here %d, rising to %d") % [now, goal]
	elif goal < now:
		text = Lang.t("Your strength here %d, falling to %d") % [now, goal]
	var told: PackedStringArray = PackedStringArray()
	if parts.centre > 0:
		told.append(Lang.t("main tile %+d") % parts.centre)
	if parts.fort > 0:
		told.append(Lang.t("home or fort %+d") % parts.fort)
	if parts.troops > 0:
		told.append(Lang.t("troops %+d") % parts.troops)
	if parts.held > 0:
		told.append(Lang.t("your site %+d") % parts.held)
	return text if told.is_empty() else "%s: %s" % [text, ", ".join(told)]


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

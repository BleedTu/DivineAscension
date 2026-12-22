class_name RegionInfo
extends RefCounted
## What the player reads about regions and control ([RegionControl]), shown by [TileBar], and the news of a region
## entering another band.


## What the current player's control of [param region] of world [param world] moves toward.
static func goal(world: int, region: int) -> RegionControl.Parts:
	var state: GameState = Game.core.state
	return RegionControl.goal(Game.content, state, state.current().id, world, region, RegionControl.troops_on(state, world))


## The region's name and the current player's control of it: "Oakwood   |   your control 60, held: ...".
static func title(world: int, region: int, parts: RegionControl.Parts) -> String:
	var state: GameState = Game.core.state
	var map: RegionMap = state.worlds[world].regions
	var control: int = map.control_of(state.current().id, region)
	var mine: String = Lang.t("your control %d, %s: %d%% of its goods reach you") % [control, band_name(Game.content.regions.band_of(control).id),
		Game.content.regions.band_of(control).goods]
	if control == 0 and not parts.present:
		mine = Lang.t("you have no control here")
	elif parts.total() > control:
		mine += Lang.t(", rising to %d") % parts.total()
	elif parts.total() < control:
		mine += Lang.t(", falling to %d") % parts.total()
	return Game.content.regions.name_of(map.list[region].words) + "   |   " + mine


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


## What a goal is made of: "Sites +25, centre +15, home +30, near your home or a fort +25, troops +8".
static func reasons(parts: RegionControl.Parts) -> String:
	var told: PackedStringArray = PackedStringArray([Lang.t("Sites %+d") % parts.sites])
	if parts.centre > 0:
		told.append(Lang.t("centre %+d") % parts.centre)
	if parts.seat > 0:
		told.append(Lang.t("home or fort here %+d") % parts.seat)
	told.append((Lang.t("near your home or forts %+d") if parts.near >= 0 else Lang.t("far from your home and forts %+d")) % parts.near)
	if parts.troops > 0:
		told.append(Lang.t("troops %+d") % parts.troops)
	if parts.enemies > 0:
		told.append(Lang.t("enemy troops %+d") % -parts.enemies)
	return ", ".join(told)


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
	var goods: int = 0
	for known: RegionsDef.Band in Game.content.regions.bands:
		if known.id == band:
			goods = known.goods
	return (Lang.t("Your control of %s grows: it is %s now, %d%% of its goods reach you.") if DictRead.get_bool(event.data, "up")
		else Lang.t("Your control of %s slips: it is %s now, %d%% of its goods reach you.")) % [called, band_name(band), goods]

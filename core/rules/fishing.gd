class_name Fishing
extends RefCounted
## What lies beneath the sea shows above it, and boats fish there.
##
## - Signs ([constant SIGNS]): water bubbles above vents, birds circle above shoals, pearl beds glimmer and a Sunken City glows green. Of
##   sites: [member SiteDef.above] in data/sites.json, of ground: [member TerrainDef.sign_above] in data/terrain.json.
## - Grounds: the sea above shoals and pearl beds. The boats of docks ([member SiteDef.fishing]: how many tiles away they go) fish them
##   without orders, as long as the dock has its workers; what they catch is part of what the dock makes ([WorldRules]). All docks that
##   reach a ground share it equally.
## - Who holds the site beneath lowers what the boats of others get ([member ContentDB.fishing_held]), but never takes all of it.

const BIRDS: String = "birds"
const GLIMMER: String = "glimmer"
const GLOW: String = "glow"
const BUBBLES: String = "bubbles"
const SIGNS: PackedStringArray = [BIRDS, GLIMMER, GLOW, BUBBLES]


## A ground on the sea.
class Ground:
	var pos: WorldPos
	## The site beneath, and what shows above it.
	var beneath: SiteState
	var above: SiteDef.Above


## The grounds on the sea of world [param world], in the order of their sites; with [param viewer], only those that player has explored.
static func grounds_on(content: ContentDB, state: GameState, world: int, viewer: int = GameState.NOBODY) -> Array[Ground]:
	var found: Array[Ground] = []
	var below: int = Depths.beneath(state, world)
	if below < 0 or content.fishing_grounds.is_empty():
		return found
	var sea: SeaDef = Depths.sea_of(content, state, below)
	for site: SiteState in state.sites_of_kinds(content.fishing_grounds):
		if site.pos.world != below or sea == null or not state.worlds[world].in_bounds(site.pos.cell) or not sea.is_sea(state.worlds[world].terrain_at(site.pos.cell)):
			continue
		var ground: Ground = Ground.new()
		ground.pos = WorldPos.at(world, site.pos.cell)
		if viewer >= 0 and not Sight.explored(state, viewer, ground.pos):
			continue
		ground.beneath = site
		ground.above = content.get_site(site.def_id).above
		found.append(ground)
	return found


## The ground on tile [param pos]; null for none.
static func ground_at(content: ContentDB, state: GameState, pos: WorldPos) -> Ground:
	for ground: Ground in grounds_on(content, state, pos.world):
		if ground.pos.equals(pos):
			return ground
	return null


## The grounds boats from [param pos] reach that go [param reach] tiles far.
static func in_reach(content: ContentDB, state: GameState, pos: WorldPos, reach: int, viewer: int = GameState.NOBODY) -> Array[Ground]:
	return grounds_on(content, state, pos.world, viewer).filter(func(ground: Ground) -> bool: return Bands._gap(ground.pos, pos) <= reach)


## The docks whose boats fish [param ground], in id order; with [param viewer], only those on tiles that player has explored.
static func fished_by(content: ContentDB, state: GameState, ground: Ground, viewer: int = GameState.NOBODY) -> Array[SiteState]:
	var found: Array[SiteState] = []
	for dock: SiteState in state.sites_of_kinds(content.fishing_docks):
		if dock.pos.world == ground.pos.world and dock.owner >= 0 and Bands._gap(dock.pos, ground.pos) <= content.get_site(dock.def_id).fishing \
				and Population.works(content, state, dock) and (viewer < 0 or Sight.explored(state, viewer, dock.pos)):
			found.append(dock)
	return found


## Whether [param ground] lies above a site held by somebody else than [param player].
static func is_held(ground: Ground, player: int) -> bool:
	return ground.beneath.owner >= 0 and ground.beneath.owner != player


## What a dock of kind [param def] catches each month at [param pos], with its boats out. Before it is built for [param viewer], as far as
## that player knows the sea and the docks there.
static func catch_of(content: ContentDB, state: GameState, pos: WorldPos, def: SiteDef, viewer: int = GameState.NOBODY) -> Dictionary[String, int]:
	var here: SiteState = state.site_at(pos)
	var fisher: int = here.owner if here != null else viewer
	# In hundredths, divided by the docks: rounded down once added up.
	var shares: Dictionary[String, float] = {}
	for ground: Ground in in_reach(content, state, pos, def.fishing, viewer):
		var docks: int = 1
		for dock: SiteState in fished_by(content, state, ground, viewer):
			docks += 1 if not dock.pos.equals(pos) else 0
		var percent: int = content.fishing_held if is_held(ground, fisher) else 100
		for resource_id: String in ground.above.catch_each:
			shares[resource_id] = (shares[resource_id] if shares.has(resource_id) else 0.0) + ground.above.catch_each[resource_id] * percent / 100.0 / docks
	var caught: Dictionary[String, int] = {}
	for resource_id: String in shares:
		var whole: int = floori(shares[resource_id] + 0.001)
		if whole > 0:
			caught[resource_id] = whole
	return caught


## What shows on the sea at [param pos] for [param viewer]: one of [constant SIGNS], "" for nothing.
static func sign_at(content: ContentDB, state: GameState, viewer: int, pos: WorldPos) -> String:
	if Depths.beneath(state, pos.world) < 0:
		return ""
	var below: WorldPos = Depths.other_side(content, state, pos)
	if below == null or not Depths.sea_of(content, state, below.world).is_sea(state.worlds[pos.world].terrain_at(pos.cell)):
		return ""
	var site: SiteState = state.site_at(below)
	var def: SiteDef = content.get_site(Leviathan.seen_as(content, state, viewer, site)) if site != null and not site.hidden else null
	if def != null and def.above != null:
		return def.above.shows
	var ground: TerrainDef = content.get_terrain(state.worlds[below.world].terrain_at(below.cell))
	return ground.sign_above if ground != null else ""


## Everything that shows on the sea of world [param world] for [param viewer], by tile.
static func signs_on(content: ContentDB, state: GameState, viewer: int, world: int) -> Dictionary[Vector2i, String]:
	var found: Dictionary[Vector2i, String] = {}
	var below: int = Depths.beneath(state, world)
	if below < 0:
		return found
	var map: WorldMap = state.worlds[below]
	for index: int in map.palette.size():
		var ground: TerrainDef = content.get_terrain(map.palette[index])
		if ground == null or ground.sign_above.is_empty():
			continue
		var at: int = map.tiles.find(index)
		while at >= 0:
			found[Vector2i(at % map.width, floori(float(at) / map.width))] = ground.sign_above
			at = map.tiles.find(index, at + 1)
	for site: SiteState in state.sites_on(below):
		var def: SiteDef = content.get_site(Leviathan.seen_as(content, state, viewer, site))
		if def != null and def.above != null:
			found[site.pos.cell] = def.above.shows
	var sea: SeaDef = Depths.sea_of(content, state, below)
	for cell: Vector2i in found.keys():
		if sea == null or not state.worlds[world].in_bounds(cell) or not sea.is_sea(state.worlds[world].terrain_at(cell)):
			found.erase(cell)
	return found

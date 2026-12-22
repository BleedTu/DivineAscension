class_name MapVision
extends RefCounted
## The map views: ways to colour the map by some data instead of only showing the land (the "Map view" button, C).
## [RegionLayer] draws the chosen one between the land and the army cards.
##
## Adding a view: an id here, in [method ids] with its name and legend, and its picture in [method picture_job] (a
## pixel a tile, made on another thread from data gathered before).

## The land as it is.
const LAND: String = "land"
## Every faction's control, in its colour: the hotter, the stronger.
const CONTROL: String = "control"
## The current player's control, from cold to hot.
const MINE: String = "my_control"

## The heat scale, evenly spaced from no control to 100.
const HEAT: PackedColorArray = [Color(0.06, 0.07, 0.2, 0.5), Color(0.13, 0.27, 0.78, 0.55), Color(0.1, 0.62, 0.5, 0.55),
	Color(0.93, 0.84, 0.25, 0.58), Color(0.95, 0.48, 0.1, 0.62), Color(0.84, 0.1, 0.07, 0.68)]
## How much of a region's control shows everywhere in it; the rest only close to where it comes from: the sites and
## armies of whoever holds it.
const SPREAD: float = 0.55
## The strongest colour of a faction, where its control is 100.
const DENSEST: float = 0.78


## The views in the order C steps through them.
static func ids() -> PackedStringArray:
	return PackedStringArray([LAND, CONTROL, MINE])


static func name_of(id: String) -> String:
	match id:
		CONTROL:
			return Lang.t("Control of all")
		MINE:
			return Lang.t("Your control")
	return Lang.t("Land")


static func legend_of(id: String) -> String:
	match id:
		CONTROL:
			return Lang.t("Each faction's control in its colour: the stronger the colour, the more control, strongest around its sites and armies.")
		MINE:
			return Lang.t("Your control of each region, from none (dark) to 100 (red).")
	return ""


## Gathers what view [param id] of world [param world] shows and returns the work that paints it, an [Image] with a
## pixel a tile, to be called on any thread; an invalid Callable when there is nothing to show. Only what the current
## player knows goes in.
static func picture_job(id: String, world: int) -> Callable:
	var state: GameState = Game.core.state
	var map: RegionMap = RegionControl.on(state, world)
	if map == null or id == LAND:
		return Callable()
	var me: int = state.current().id
	# By player shown: their colour, their control of each region (0 to 1) and where it comes from (x, y, how far).
	var colors: PackedColorArray = PackedColorArray()
	var control: Array[PackedFloat32Array] = []
	var sources: Array[Array] = []
	var known: Array[bool] = []
	for region: int in map.list.size():
		known.append(id == CONTROL and RegionControl.known_to(Game.content, state, me, world, region))
	for player: PlayerState in state.players:
		if id == MINE and player.id != me:
			continue
		var levels: PackedFloat32Array = PackedFloat32Array()
		for region: int in map.list.size():
			levels.append(map.control_of(player.id, region) / 100.0 if player.id == me or known[region] else 0.0)
		if id == CONTROL and levels.count(0.0) == levels.size():
			continue
		colors.append(MapView.owner_color(player.id))
		control.append(levels)
		var from: Array[Vector3i] = []
		for site: SiteState in state.sites_of(player.id):
			var weight: int = Game.content.regions.weight_of(Game.content.get_site(site.def_id))
			if site.pos.world == world and weight > 0 and Sight.known_owner(Game.content, state, me, site) == player.id:
				from.append(Vector3i(site.pos.cell.x, site.pos.cell.y, mini(3 + weight, 8)))
		for army: ArmyState in state.armies_of(player.id, true):
			if army.pos.world == world and not Stealth.hidden_from(Game.content, state, me, army):
				from.append(Vector3i(army.pos.cell.x, army.pos.cell.y, 4))
		sources.append(from)
	return _paint.bind(id, map.tiles, map.width, colors, control, sources)


static func _paint(id: String, tiles: PackedInt32Array, width: int, colors: PackedColorArray, control: Array[PackedFloat32Array],
		sources: Array[Array]) -> Image:
	var height: int = floori(float(tiles.size()) / width)
	var glows: Array[PackedFloat32Array] = []
	for shown: int in colors.size():
		glows.append(_glow(tiles.size(), width, height, sources[shown]))
	var pixels: PackedByteArray = PackedByteArray()
	pixels.resize(tiles.size() * 4)
	for tile: int in tiles.size():
		var color: Color = Color(0.0, 0.0, 0.0, 0.0)
		if id == MINE:
			color = heat_color(control[0][tiles[tile]] * (SPREAD + (1.0 - SPREAD) * glows[0][tile]))
		else:
			var most: float = 0.0
			var sum: float = 0.0
			for shown: int in colors.size():
				var level: float = control[shown][tiles[tile]]
				if level <= 0.0:
					continue
				var heat: float = level * (SPREAD + (1.0 - SPREAD) * glows[shown][tile])
				most = maxf(most, heat)
				# The stronger one's colour wins clearly, but another strong one shows.
				var part: float = heat * heat
				sum += part
				color.r += colors[shown].r * part
				color.g += colors[shown].g * part
				color.b += colors[shown].b * part
			if sum > 0.0:
				color = Color(color.r / sum, color.g / sum, color.b / sum, most * DENSEST)
		pixels[tile * 4] = color.r8
		pixels[tile * 4 + 1] = color.g8
		pixels[tile * 4 + 2] = color.b8
		pixels[tile * 4 + 3] = color.a8
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, pixels)


## How close each tile is to the nearest of [param sources]: 1 on it, 0 past its reach.
static func _glow(count: int, width: int, height: int, sources: Array) -> PackedFloat32Array:
	var glow: PackedFloat32Array = PackedFloat32Array()
	glow.resize(count)
	for source: Vector3i in sources:
		for y: int in range(maxi(source.y - source.z, 0), mini(source.y + source.z + 1, height)):
			for x: int in range(maxi(source.x - source.z, 0), mini(source.x + source.z + 1, width)):
				var near: float = 1.0 - Vector2(x - source.x, y - source.y).length() / (source.z + 1.0)
				if near > glow[y * width + x]:
					glow[y * width + x] = near
	return glow


## The colour of [param level] (0 to 1) on the heat scale.
static func heat_color(level: float) -> Color:
	var along: float = clampf(level, 0.0, 1.0) * (HEAT.size() - 1)
	var step: int = mini(floori(along), HEAT.size() - 2)
	return HEAT[step].lerp(HEAT[step + 1], along - step)

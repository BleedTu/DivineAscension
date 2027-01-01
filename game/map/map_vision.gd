class_name MapVision
extends RefCounted
## The map views: ways to colour the map by some data instead of only showing the land (the "Map view" button, C).
## [RegionLayer] draws the chosen one between the land and the army cards.
##
## Adding a view: an id here, in [method ids] with its name and legend, and its [Picture] in [method picture_job]
## (a colour and a number a tile, made on another thread from data gathered before).

## What a view shows: a pixel a tile, and the number written on each land tile (0: none).
class Picture:
	var colors: Image
	var numbers: PackedByteArray = PackedByteArray()

## The land as it is.
const LAND: String = "land"
## Every faction's control, in its colour: the hotter, the stronger.
const CONTROL: String = "control"
## The current player's control, from cold to hot.
const MINE: String = "my_control"
## Where each building could stand ([BuildCommand]), strong where the people obey the current player.
const GROUND: String = "ground"

## The colours of the buildings in that view, in the order of data/sites.json.
const KINDS: PackedColorArray = [Color(0.95, 0.8, 0.25), Color(0.62, 0.45, 0.95), Color(0.3, 0.78, 0.35), Color(0.95, 0.5, 0.25),
	Color(0.3, 0.75, 0.9), Color(0.9, 0.35, 0.55)]

## The heat scale, evenly spaced from no control to 100.
const HEAT: PackedColorArray = [Color(0.06, 0.07, 0.2, 0.0), Color(0.13, 0.27, 0.78, 0.66), Color(0.1, 0.62, 0.5, 0.68),
	Color(0.93, 0.84, 0.25, 0.7), Color(0.95, 0.48, 0.1, 0.74), Color(0.84, 0.1, 0.07, 0.8)]
## The strongest colour of a faction, where its control is 100.
const DENSEST: float = 0.85


## The views in the order C steps through them.
static func ids() -> PackedStringArray:
	return PackedStringArray([LAND, CONTROL, MINE, GROUND])


static func name_of(id: String) -> String:
	match id:
		CONTROL:
			return Lang.t("Control of all")
		MINE:
			return Lang.t("Your control")
		GROUND:
			return Lang.t("Building ground")
	return Lang.t("Land")


static func legend_of(id: String) -> String:
	match id:
		CONTROL:
			return Lang.t("The strongest faction's colour. On each tile: its control there, in percent: that much of the goods made on the tile goes to it. By the region's name: its control of the whole region.")
		MINE:
			return Lang.t("From weak (blue) to strong (red). On each tile: your control there, in percent: that much of the goods made on the tile reaches you. By the region's name: your control of the whole region.")
		GROUND:
			return Lang.t("What can be built where. Bright: the people there obey you. On each tile: your control there, in percent: that much of what a building makes there would reach you.")
	return ""


## The colour of each building, by site id; towers, docks and what a cult builds fit almost any ground and are left out, and what the builders
## of the player in turn do not know.
static func building_colors() -> Dictionary[String, Color]:
	var colors: Dictionary[String, Color] = {}
	for building: SiteDef in Game.content.sites.values():
		if building.build != null and building.thralls == null and building.crew == 0 and building.build.water == 0 and not building.market \
				and (Game.core == null or Cult.can_build(Game.content, Game.core.state.current(), building)):
			colors[building.id] = KINDS[colors.size() % KINDS.size()]
	return colors


## Gathers what view [param id] of world [param world] shows and returns the work that paints it, giving a
## [Picture], to be called on any thread; an invalid Callable when there is nothing to show. Only what the current
## player knows goes in.
static func picture_job(id: String, world: int) -> Callable:
	var state: GameState = Game.core.state
	var map: RegionMap = RegionControl.on(state, world)
	if map == null or id == LAND:
		return Callable()
	var me: int = state.current().id
	if id == GROUND:
		return _ground_job(state, map, world, me)
	# By player: their colour and strength; whether they are shown everywhere or only where the player knows.
	var colors: PackedColorArray = PackedColorArray()
	for player: PlayerState in state.players:
		colors.append(MapView.owner_color(player.id))
	var known: PackedByteArray = PackedByteArray()
	for region: int in map.list.size():
		known.append(1 if id == CONTROL and RegionControl.known_to(Game.content, state, me, world, region) else 0)
	var strength: Array[PackedByteArray] = map.strength.duplicate()
	for region: int in map.list.size() if id == CONTROL else 0:
		# Of whom nobody knows ([Veil]) the map does not tell.
		for player: int in map.list[region].masked:
			if player != me:
				var levels: PackedByteArray = strength[player].duplicate()
				for tile: int in map.tiles_of(region):
					levels[tile] = 0
				strength[player] = levels
	return _paint.bind(id, map.tiles, map.width, RegionMaker.land_of(Game.content, state.worlds[world]), me, known, colors, strength)


## The work that paints [constant GROUND].
static func _ground_job(state: GameState, map: RegionMap, world: int, me: int) -> Callable:
	if not map.peopled:
		return Callable()
	var kinds: Dictionary[String, Color] = building_colors()
	var by_terrain: Dictionary[String, int] = {}
	for id: String in kinds:
		for terrain_id: String in Game.content.get_site(id).build.terrain:
			by_terrain[terrain_id] = kinds.keys().find(id) + 1
	# Where nobody commands a region, single tiles may obey: few, and only where the player has strength.
	var obeyed: PackedByteArray = PackedByteArray()
	obeyed.resize(map.tiles.size())
	# Which building each free tile suits, counted from 1; 0: none.
	var suits: PackedByteArray = PackedByteArray()
	suits.resize(map.tiles.size())
	for region: int in map.list.size():
		if map.list[region].ocean:
			continue
		var commander: int = Population.commander_of(Game.content, state, world, region)
		for tile: int in map.tiles_of(region):
			var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
			var pos: WorldPos = WorldPos.at(world, cell)
			var terrain_id: String = state.worlds[world].terrain_at(cell)
			if not by_terrain.has(terrain_id) or state.site_at(pos) != null:
				continue
			suits[tile] = by_terrain[terrain_id]
			obeyed[tile] = 1 if commander == me or (commander == GameState.NOBODY and map.strength_at(me, tile) > 0
				and Population.obey(Game.content, state, me, pos)) else 0
	return _paint_ground.bind(suits, map.width, PackedColorArray(kinds.values()), obeyed, me, map.strength.duplicate())


static func _paint_ground(suits: PackedByteArray, width: int, colors: PackedColorArray, obeyed: PackedByteArray,
		me: int, strength: Array[PackedByteArray]) -> Picture:
	var picture: Picture = Picture.new()
	picture.numbers.resize(suits.size())
	picture.colors = Image.create_empty(width, floori(float(suits.size()) / width), false, Image.FORMAT_RGBA8)
	for tile: int in suits.size():
		if suits[tile] == 0:
			continue
		var color: Color = colors[suits[tile] - 1]
		color.a = 0.72 if obeyed[tile] == 1 else 0.16
		picture.colors.set_pixel(tile % width, floori(float(tile) / width), color)
		if obeyed[tile] == 1:
			var together: int = 0
			for levels: PackedByteArray in strength:
				together += levels[tile]
			picture.numbers[tile] = floori(strength[me][tile] * 100.0 / maxi(together, 100))
	return picture


static func _paint(id: String, tiles: PackedInt32Array, width: int, land: PackedByteArray, me: int, known: PackedByteArray,
		colors: PackedColorArray, strength: Array[PackedByteArray]) -> Picture:
	var picture: Picture = Picture.new()
	picture.numbers.resize(tiles.size())
	var pixels: PackedByteArray = PackedByteArray()
	pixels.resize(tiles.size() * 4)
	var players: int = mini(strength.size(), colors.size())
	for tile: int in tiles.size():
		var together: int = 0
		for player: int in players:
			together += strength[player][tile]
		if together == 0:
			continue
		var whole: float = maxi(together, 100)
		var color: Color = Color(0.0, 0.0, 0.0, 0.0)
		if id == MINE:
			var mine: float = strength[me][tile] / whole
			color = heat_color(mine)
			picture.numbers[tile] = floori(mine * 100.0)
		else:
			var most: float = 0.0
			var sum: float = 0.0
			for player: int in players:
				var level: float = strength[player][tile] / whole
				if level <= 0.0 or (known[tiles[tile]] == 0 and player != me):
					continue
				most = maxf(most, level)
				# The stronger one's colour wins clearly, but another strong one shows.
				var part: float = level * level
				sum += part
				color.r += colors[player].r * part
				color.g += colors[player].g * part
				color.b += colors[player].b * part
			if sum > 0.0:
				color = Color(color.r / sum, color.g / sum, color.b / sum, 0.25 + most * (DENSEST - 0.25))
			picture.numbers[tile] = floori(most * 100.0)
		if land[tile] == 0:
			# The sea belongs to its region, but nothing is made there: paler, and no number.
			color.a *= 0.55
			picture.numbers[tile] = 0
		pixels[tile * 4] = color.r8
		pixels[tile * 4 + 1] = color.g8
		pixels[tile * 4 + 2] = color.b8
		pixels[tile * 4 + 3] = color.a8
	picture.colors = Image.create_from_data(width, floori(float(tiles.size()) / width), false, Image.FORMAT_RGBA8, pixels)
	return picture


## The colour of [param level] (0 to 1) on the heat scale.
static func heat_color(level: float) -> Color:
	var along: float = clampf(level, 0.0, 1.0) * (HEAT.size() - 1)
	var step: int = mini(floori(along), HEAT.size() - 2)
	return HEAT[step].lerp(HEAT[step + 1], along - step)

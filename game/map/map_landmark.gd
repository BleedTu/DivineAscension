class_name MapLandmark
extends RefCounted
## A landmark on the world map: a rare, named shape among a terrain's decorations (a crater among mountains,
## data/terrain.json "landmarks"), drawn by [DecorLayer] in place of an ordinary piece, its name floating above
## it ([MapView]). Like the decorations, what stands where is picked by the tile, not the game's dice: a map
## always shows the same landmarks with the same names.

var cell: Vector2i = Vector2i.ZERO
var kind: TerrainDef.LandmarkKind
var art: Texture2D
var name: String = ""

static var _tops: Dictionary[Texture2D, float] = {}


## The landmarks of world [param world] (map [param map]), by tile. A tile of a terrain with landmarks shows
## one at its landmark_percent, never next to another (diagonals included); only kinds with art are placed, and
## no two landmarks on a map share a name while another is free. None on the tiles in [param taken] (sites drawn as
## landmarks of their own, [method site_cells]).
static func of_map(content: ContentDB, map: WorldMap, world: int, taken: Dictionary[Vector2i, bool] = {}) -> Dictionary[Vector2i, MapLandmark]:
	var found: Dictionary[Vector2i, MapLandmark] = {}
	var used: Dictionary[String, bool] = {}
	var arts: Dictionary[String, Texture2D] = arts_of(content, map)
	for y: int in map.height:
		fill_row(content, map, world, y, taken, found, used, arts)
	return found


## The art of every landmark kind of the terrains on [param map] that has art, by "terrain_kind" (for [method
## fill_row], which may run on another thread).
static func arts_of(content: ContentDB, map: WorldMap) -> Dictionary[String, Texture2D]:
	var arts: Dictionary[String, Texture2D] = {}
	for terrain_id: String in map.palette:
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		if terrain == null:
			continue
		for option: TerrainDef.LandmarkKind in terrain.landmarks:
			var picture: Texture2D = PlaceholderArt.texture("decor", "%s_%s" % [terrain_id, option.id])
			if picture != null:
				arts["%s_%s" % [terrain_id, option.id]] = picture
	return arts


## Loads the pictures of [param terrain_id]'s landmarks that are not loaded yet.
static func load_pictures(content: ContentDB, terrain_id: String) -> void:
	var terrain: TerrainDef = content.get_terrain(terrain_id)
	if terrain != null:
		for option: TerrainDef.LandmarkKind in terrain.landmarks:
			PlaceholderArt.texture("decor", "%s_%s" % [terrain_id, option.id])


## The landmarks of row [param y] of [method of_map], added to [param found]; the rows above must be done, and
## [param used] holds the names given so far. [param arts]: [method arts_of]. Reads nothing else that may change,
## so it can run on another thread.
static func fill_row(content: ContentDB, map: WorldMap, world: int, y: int, taken: Dictionary[Vector2i, bool],
		found: Dictionary[Vector2i, MapLandmark], used: Dictionary[String, bool], arts: Dictionary[String, Texture2D]) -> void:
	for x: int in map.width:
		var at: Vector2i = Vector2i(x, y)
		var terrain_id: String = map.palette[map.tiles[y * map.width + x]]
		var terrain: TerrainDef = content.get_terrain(terrain_id)
		if terrain == null or terrain.landmark_percent <= 0 or terrain.landmarks.is_empty():
			continue
		if (hash([world, x, y, "landmark"]) & 0x7fffffff) % 100 >= terrain.landmark_percent:
			continue
		if _beside_one(found, at) or taken.has(at):
			continue
		var kinds: Array[TerrainDef.LandmarkKind] = []
		for option: TerrainDef.LandmarkKind in terrain.landmarks:
			if arts.has("%s_%s" % [terrain_id, option.id]):
				kinds.append(option)
		if kinds.is_empty():
			continue
		var landmark: MapLandmark = MapLandmark.new()
		landmark.cell = at
		landmark.kind = kinds[(hash([world, x, y, "kind"]) & 0x7fffffff) % kinds.size()]
		landmark.art = arts["%s_%s" % [terrain_id, landmark.kind.id]]
		landmark.name = _free_name(landmark.kind, hash([world, x, y, "name"]) & 0x7fffffff, used)
		used[landmark.name] = true
		found[at] = landmark


## The tiles of world [param world] where a site stands that is drawn as a landmark ([member SiteDef.landmark]).
static func site_cells(content: ContentDB, state: GameState, world: int) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for site: SiteState in state.sites.values():
		var def: SiteDef = content.get_site(site.def_id)
		if site.pos.world == world and def != null and not def.landmark.is_empty():
			cells[site.pos.cell] = true
	return cells


## Whether a landmark already stands on a tile next to [param spot] (those before it in reading order are
## placed first: left, and the row above).
static func _beside_one(found: Dictionary[Vector2i, MapLandmark], spot: Vector2i) -> bool:
	for step: Vector2i in [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
		if found.has(spot + step):
			return true
	return false


## How far below the top of [param picture] its picture starts, as a share of its height (cached).
static func top_share(picture: Texture2D) -> float:
	if _tops.has(picture):
		return _tops[picture]
	var image: Image = picture.get_image()
	if image.is_compressed():
		image.decompress()
	var top: int = 0
	var found: bool = false
	for y: int in range(0, image.get_height(), 2):
		for x: int in range(0, image.get_width(), 2):
			if image.get_pixel(x, y).a > 0.5:
				top = y
				found = true
				break
		if found:
			break
	_tops[picture] = float(top) / image.get_height()
	return _tops[picture]


## A name for [param of_kind] picked by [param roll]: one entry from each of its lists, the first such name not
## in [param used] (or the picked one if all are used).
static func _free_name(of_kind: TerrainDef.LandmarkKind, roll: int, used: Dictionary[String, bool]) -> String:
	var total: int = 1
	for list: PackedStringArray in of_kind.names:
		total *= maxi(list.size(), 1)
	var first: String = ""
	for offset: int in total:
		var rest: int = (roll + offset) % total
		var words: PackedStringArray = PackedStringArray()
		for list: PackedStringArray in of_kind.names:
			if list.is_empty():
				continue
			words.append(list[rest % list.size()])
			@warning_ignore("integer_division")
			rest = rest / list.size()
		var named: String = " ".join(words)
		if offset == 0:
			first = named
		if not used.has(named):
			return named
	return first

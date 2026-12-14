class_name ContentDB
extends RefCounted
## All game content read from the data/ folder: terrain, worlds, units, factions and general rules.
##
## Responsible for: loading the JSON files (terrain, worlds, units, factions, sites, independents, rules),
## turning them into typed defs and checking that every reference
## resolves (a faction's commander exists, a world's bands name real terrain...).
## Must never: hold game state. Content is read-only once loaded; the same content is shared by every game.

## One month of the calendar.
class Month:
	var name: String = ""
	var season: String = ""

const DEFAULT_DIR: String = "res://data"

## Problems found while loading; empty when the content is usable.
var errors: PackedStringArray = PackedStringArray()
var terrain: Dictionary[String, TerrainDef] = {}
## Terrain ids in file order: the order the map view lists them in and saves use for their palette.
var terrain_order: PackedStringArray = PackedStringArray()
var worlds: Dictionary[String, WorldDef] = {}
var world_order: PackedStringArray = PackedStringArray()
var units: Dictionary[String, UnitDef] = {}
var factions: Dictionary[String, FactionDef] = {}
var faction_order: PackedStringArray = PackedStringArray()
var sites: Dictionary[String, SiteDef] = {}
var groups: Dictionary[String, GroupDef] = {}
var diagonal_movement: bool = true
## Battle length in rounds; the defender holds when time runs out.
var max_rounds: int = 20
## Share of a side lost before its units start to flee.
var rout_losses: float = 0.5
## Hit points units regain each month, as a percentage of their maximum.
var heal_percent: int = 10
var calendar: Array[Month] = []


## Loads every content file from [param dir]. Check [member errors] before using the result.
static func load_from_dir(dir: String = DEFAULT_DIR) -> ContentDB:
	var db: ContentDB = ContentDB.new()
	for entry: Dictionary in db._read_list(dir, "terrain.json", "terrain"):
		var def: TerrainDef = TerrainDef.from_dict(entry, db.errors)
		db._add(db.terrain, def.id, def, "terrain")
		db.terrain_order.append(def.id)
	for entry: Dictionary in db._read_list(dir, "worlds.json", "worlds"):
		var def: WorldDef = WorldDef.from_dict(entry, db.errors)
		db._add(db.worlds, def.id, def, "world")
		db.world_order.append(def.id)
	for entry: Dictionary in db._read_list(dir, "units.json", "units"):
		var def: UnitDef = UnitDef.from_dict(entry, db.errors)
		db._add(db.units, def.id, def, "unit")
	for entry: Dictionary in db._read_list(dir, "factions.json", "factions"):
		var def: FactionDef = FactionDef.from_dict(entry, db.errors)
		db._add(db.factions, def.id, def, "faction")
		db.faction_order.append(def.id)
	for entry: Dictionary in db._read_list(dir, "sites.json", "sites"):
		var def: SiteDef = SiteDef.from_dict(entry, db.errors)
		db._add(db.sites, def.id, def, "site")
	for entry: Dictionary in db._read_list(dir, "independents.json", "groups"):
		var def: GroupDef = GroupDef.from_dict(entry, db.errors)
		db._add(db.groups, def.id, def, "independent group")
	db._read_rules(dir)
	db._check_references()
	return db


func get_terrain(id: String) -> TerrainDef:
	if not terrain.has(id):
		return null
	return terrain[id]


func get_unit(id: String) -> UnitDef:
	if not units.has(id):
		return null
	return units[id]


func get_faction(id: String) -> FactionDef:
	if not factions.has(id):
		return null
	return factions[id]


func get_site(id: String) -> SiteDef:
	if not sites.has(id):
		return null
	return sites[id]


func get_group(id: String) -> GroupDef:
	if not groups.has(id):
		return null
	return groups[id]


func get_world(id: String) -> WorldDef:
	if not worlds.has(id):
		return null
	return worlds[id]


## The calendar month for a turn number (turn 0 is the first month).
func month_for_turn(turn: int) -> Month:
	if calendar.is_empty():
		var fallback: Month = Month.new()
		fallback.name = "Month %d" % (turn + 1)
		return fallback
	return calendar[turn % calendar.size()]


## The year (starting at 1) a turn number falls in.
func year_for_turn(turn: int) -> int:
	return floori(float(turn) / float(maxi(calendar.size(), 1))) + 1


func _read_list(dir: String, file_name: String, key: String) -> Array[Dictionary]:
	var path: String = dir.path_join(file_name)
	if not FileAccess.file_exists(path):
		errors.append("missing content file %s" % path)
		return []
	var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		errors.append("%s is not a JSON object" % path)
		return []
	var data: Dictionary = parsed
	return DictRead.get_dict_array(data, key)


func _read_rules(dir: String) -> void:
	var path: String = dir.path_join("rules.json")
	if not FileAccess.file_exists(path):
		errors.append("missing content file %s" % path)
		return
	var parsed: Variant = DictRead.parse_json(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		errors.append("%s is not a JSON object" % path)
		return
	var data: Dictionary = parsed
	diagonal_movement = DictRead.get_bool(data, "diagonal_movement", true)
	var combat: Dictionary = DictRead.get_dict(data, "combat")
	max_rounds = maxi(DictRead.get_int(combat, "max_rounds", 20), 1)
	rout_losses = clampf(DictRead.get_float(combat, "rout_losses", 0.5), 0.0, 1.0)
	heal_percent = clampi(DictRead.get_int(combat, "heal_percent", 10), 0, 100)
	for entry: Dictionary in DictRead.get_dict_array(data, "calendar"):
		var month: Month = Month.new()
		month.name = DictRead.get_string(entry, "name")
		month.season = DictRead.get_string(entry, "season")
		calendar.append(month)


func _add(into: Dictionary, id: String, def: RefCounted, kind: String) -> void:
	if id.is_empty():
		return
	if into.has(id):
		errors.append("duplicate %s id '%s'" % [kind, id])
		return
	into[id] = def


func _check_references() -> void:
	for world: WorldDef in worlds.values():
		for terrain_id: String in world.referenced_terrain():
			if not terrain.has(terrain_id):
				errors.append("world '%s' names unknown terrain '%s'" % [world.id, terrain_id])
	for world: WorldDef in worlds.values():
		for site_id: String in world.referenced_sites():
			if not sites.has(site_id):
				errors.append("world '%s' names unknown site '%s'" % [world.id, site_id])
	for site: SiteDef in sites.values():
		if not site.guard.is_empty() and not groups.has(site.guard):
			errors.append("site '%s' names unknown group '%s'" % [site.id, site.guard])
		if site.is_lair and not units.has(site.grow_unit):
			errors.append("site '%s' grows unknown unit '%s'" % [site.id, site.grow_unit])
		if site.is_lair and not site.cleared_into.is_empty() and not sites.has(site.cleared_into):
			errors.append("site '%s' clears into unknown site '%s'" % [site.id, site.cleared_into])
	for group: GroupDef in groups.values():
		for entry: GroupDef.Entry in group.entries:
			if not units.has(entry.unit):
				errors.append("group '%s' names unknown unit '%s'" % [group.id, entry.unit])
	for faction: FactionDef in factions.values():
		for unit_id: String in faction.recruits:
			if not units.has(unit_id):
				errors.append("faction '%s' recruits unknown unit '%s'" % [faction.id, unit_id])
		var commander: UnitDef = get_unit(faction.commander)
		if commander == null:
			errors.append("faction '%s' names unknown commander '%s'" % [faction.id, faction.commander])
		elif not commander.commander:
			errors.append("faction '%s': unit '%s' is not a commander" % [faction.id, faction.commander])
		for unit_id: String in faction.start_units:
			if not units.has(unit_id):
				errors.append("faction '%s' names unknown unit '%s'" % [faction.id, unit_id])
	if terrain.is_empty():
		errors.append("no terrain defined")
	if worlds.is_empty():
		errors.append("no worlds defined")
	if factions.is_empty():
		errors.append("no factions defined")

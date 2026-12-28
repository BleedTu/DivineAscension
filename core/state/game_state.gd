class_name GameState
extends RefCounted
## Everything that changes during a game: the worlds, players, armies, sites, the calendar and the random generator.
##
## Responsible for: holding the game's facts and turning them into a dictionary and back. Saving is
## [method to_dict]; loading is [method from_dict]; [method checksum] tells whether two states are identical.
## Must never: contain rules (those live in core/rules and core/commands) or anything visual.

## Marks a dict as a game state. Changes to the saved layout no longer change it: they are steps in
## [SaveUpgrades], so older saves are brought up to date instead of refused.
const FORMAT: int = 2
## Owner id of independent (neutral) armies.
const NEUTRAL: int = -1
## Owner id of a site nobody holds.
const NOBODY: int = -2

## Months played; 0 is the first month.
var turn: int = 0
## Index into [member players] of the player whose turn it is.
var current_player: int = 0
var players: Array[PlayerState] = []
var worlds: Array[WorldMap] = []
## Armies by id. Iterate [method army_ids_sorted] when order matters, so every run sees the same order.
var armies: Dictionary[int, ArmyState] = {}
## Sites by id. Iterate [method site_ids_sorted] when order matters.
var sites: Dictionary[int, SiteState] = {}
## Items lying on the ground, by tile (x, y, world): left by armies nobody beat, or for want of room ([Items]).
var ground: Dictionary[Vector3i, Array] = {}
var rng: GameRng = GameRng.new()
## Units moved between armies that can still be taken back, the last one last ([Swaps]). Not saved.
var swaps: Array[Dictionary] = []
## Next free id for armies and units.
var next_id: int = 1
## The player who won, or -1 while the game goes on.
var winner: int = -1
## How they won: "conquest", or the id of the way to win in data/victory.json; "" while the game goes on.
var victory: String = ""
## The Chaos level: how far the world has come apart since the Creator vanished (see [WorldEvents]).
var chaos: int = 0
## Whether random events happen (from [member GameSetup.random_events]).
var random_events: bool = true
## Whether the fog of war hides what human players have not explored or do not see (from [member GameSetup.fog]).
var fog: bool = false
## Whether control of regions counts ([RegionControl], from [member GameSetup.regions]).
var regions: bool = false
## Whether independents move over the map and wild animals appear ([Bands], from [member GameSetup.roaming]), and for how
## many months yet none appear on each world.
var roaming: bool = false
## The Leviathan ([Leviathan]); null in games without one.
var leviathan: LeviathanState = null
## So many months the stars are ahead of their course (a cheat: [DebugCommand]).
var sky: int = 0
var wildlife_rest: Dictionary[int, int] = {}
## Tiles beneath the sea (x, y, world) where players killed something, and the month from which new life may come near again ([SeaLife]).
var quiet_grounds: Dictionary[Vector3i, int] = {}
## What lies buried, by tile (x, y, world): the kind of site ([member SiteDef.buried], [Treasures]). Nobody is ever told.
var buried: Dictionary[Vector3i, String] = {}
## Unique items (data/items.json) already found this game; they never appear again.
var uniques_found: PackedStringArray = PackedStringArray()
## The NPC factions (ids) whose lost treasure is back in its temple ([Relics]).
var relics_home: PackedStringArray = PackedStringArray()
## The alarms that call swarms of independents together ([Swarm]).
var swarm_alarms: Array[SwarmAlarm] = []
## Cheats used from the debug panel ([DebugCommand]); 0 in a fair game.
var cheats: int = 0
## Relations between players ([Relations]): the standing of each pair ("a:b", lower id first), the pairs locked
## as irredeemable, and the month of each pair's last hostile act.
var relations: Dictionary[String, int] = {}
var locked_relations: Dictionary[String, bool] = {}
## The coalitions of subjects ([Coalitions]).
var coalitions: Array[CoalitionState] = []
var relation_acts: Dictionary[String, int] = {}


func is_over() -> bool:
	return winner >= 0


## Players still in the game, in seat order (NPC factions do not play to win and are not counted).
func players_alive() -> Array[PlayerState]:
	var alive: Array[PlayerState] = []
	for player: PlayerState in players:
		if not player.eliminated and not player.npc:
			alive.append(player)
	return alive


## How many seats play to win (every player but NPC factions).
func contestants() -> int:
	var count: int = 0
	for player: PlayerState in players:
		if not player.npc:
			count += 1
	return count


func new_id() -> int:
	next_id += 1
	return next_id - 1


## The first of [param count] new ids that follow each other.
func new_ids(count: int) -> int:
	next_id += maxi(count, 0)
	return next_id - maxi(count, 0)


func current() -> PlayerState:
	return players[current_player]


## The index of the world made from [param world_def_id] in this game, or -1 when it is not part of it.
func world_index_of(world_def_id: String) -> int:
	for index: int in worlds.size():
		if worlds[index].def_id == world_def_id:
			return index
	return -1


func get_army(army_id: int) -> ArmyState:
	if not armies.has(army_id):
		return null
	return armies[army_id]


## Every army in the game, in id order.
func all_armies() -> Array[ArmyState]:
	_index_armies()
	return _all.duplicate()


func army_ids_sorted() -> Array[int]:
	_index_armies()
	return _army_ids.duplicate()


func site_ids_sorted() -> Array[int]:
	_index_sites()
	return _site_ids.duplicate()


func get_site(site_id: int) -> SiteState:
	if not sites.has(site_id):
		return null
	return sites[site_id]


## The site on a tile, or null.
func site_at(pos: WorldPos) -> SiteState:
	_index_sites()
	var node: Vector3i = Vector3i(pos.cell.x, pos.cell.y, pos.world)
	return sites[_site_at[node]] if _site_at.has(node) else null


## Every gate's end and the one it leads to, for finding ways: read only.
func gates() -> Dictionary[Vector3i, Vector3i]:
	_index_sites()
	return _gates


## The sites of the kinds [param kinds] (data/sites.json ids) whoever holds them, in id order: for what only a few kinds of places do.
func sites_of_kinds(kinds: PackedStringArray) -> Array[SiteState]:
	_index_sites()
	var ids: Array[int] = []
	for kind: String in kinds:
		if _sites_by_kind.has(kind):
			for site: SiteState in _sites_by_kind[kind]:
				ids.append(site.id)
	ids.sort()
	var found: Array[SiteState] = []
	for site_id: int in ids:
		found.append(sites[site_id])
	return found


## [param player_id]'s sites, in id order.
func sites_of(player_id: int) -> Array[SiteState]:
	_index_sites()
	var found: Array[SiteState] = []
	if _sites_by_owner.has(player_id):
		found.assign(_sites_by_owner[player_id])
	return found


## Every army of a player or a faction (leaderless troops too), in id order: all but the independents, who are most.
func owned_armies() -> Array[ArmyState]:
	_index_armies()
	if _owned_key != _army_key:
		_owned_key = _army_key
		var ids: Array[int] = []
		for owner: int in _armies_by_owner:
			if owner >= 0:
				for army: ArmyState in _armies_by_owner[owner]:
					ids.append(army.id)
		ids.sort()
		_owned.clear()
		for army_id: int in ids:
			_owned.append(armies[army_id])
	return _owned.duplicate()


## The independents who move over the map ([member ArmyState.band]), in id order: all but the guards.
func roaming_armies() -> Array[ArmyState]:
	_index_armies()
	return _roaming.duplicate()


## The armies standing on world [param world] (leaderless troops too), in id order.
func armies_on(world: int) -> Array[ArmyState]:
	_index_armies()
	var found: Array[ArmyState] = []
	if _armies_by_world.has(world):
		found.assign(_armies_by_world[world])
	return found


## The armies with an attack order ([member ArmyState.attack_target]), in id order.
func attacking_armies() -> Array[ArmyState]:
	_index_armies()
	return _attacking.duplicate()


## The sites on world [param world], in id order.
## Without the hidden ones ([Infiltration]), of which no rule may know, unless [param all].
func sites_on(world: int, all: bool = false) -> Array[SiteState]:
	_index_sites()
	var found: Array[SiteState] = []
	if _sites_by_world.has(world):
		found.assign(_sites_by_world[world])
	return found if all or not SiteState.any_hidden else found.filter(func(site: SiteState) -> bool: return not site.hidden)


## The sites on the tiles [param tiles] of world [param world]. Looks through the tiles or through the world's
## sites, whichever are fewer.
func sites_within(world: int, tiles: Rect2i) -> Array[SiteState]:
	_index_sites()
	var found: Array[SiteState] = []
	if not _sites_by_world.has(world):
		return found
	var there: Array = _sites_by_world[world]
	if there.size() <= tiles.get_area():
		for site: SiteState in there:
			if tiles.has_point(site.pos.cell):
				found.append(site)
		return found
	for y: int in range(tiles.position.y, tiles.end.y):
		for x: int in range(tiles.position.x, tiles.end.x):
			var node: Vector3i = Vector3i(x, y, world)
			if _site_at.has(node):
				found.append(sites[_site_at[node]])
	return found


## The armies on the tiles [param tiles] of world [param world] (see [method sites_within]).
func armies_within(world: int, tiles: Rect2i) -> Array[ArmyState]:
	_index_armies()
	var found: Array[ArmyState] = []
	if not _armies_by_world.has(world):
		return found
	var there: Array = _armies_by_world[world]
	if there.size() <= tiles.get_area():
		for army: ArmyState in there:
			if tiles.has_point(army.pos.cell):
				found.append(army)
		return found
	for y: int in range(tiles.position.y, tiles.end.y):
		for x: int in range(tiles.position.x, tiles.end.x):
			var node: Vector3i = Vector3i(x, y, world)
			if _armies_at.has(node):
				found.append_array(_armies_at[node])
	return found


## Takes the army out of the game. What it still carries stays on the ground: whoever takes it over takes its items first.
func remove_army(army_id: int) -> void:
	var gone: ArmyState = get_army(army_id)
	armies.erase(army_id)
	if gone != null:
		gone.gone()
	if gone != null and not gone.items.is_empty():
		drop(gone.pos, gone.items)
		gone.items = []


## Takes the site out of the game.
func remove_site(site_id: int) -> void:
	var gone: SiteState = get_site(site_id)
	sites.erase(site_id)
	if gone != null:
		gone.gone()


## Leaves [param items] on the ground at [param pos]; bound ones are gone.
func drop(pos: WorldPos, items: Array[ItemState]) -> void:
	var node: Vector3i = Vector3i(pos.cell.x, pos.cell.y, pos.world)
	for item: ItemState in items:
		if item.bound:
			continue
		item.bearer = ItemState.BAGGAGE
		item.place = 0
		if not ground.has(node):
			ground[node] = []
		ground[node].append(item)


## Armies on one tile, in id order.
func armies_at(pos: WorldPos) -> Array[ArmyState]:
	_index_armies()
	var found: Array[ArmyState] = []
	var node: Vector3i = Vector3i(pos.cell.x, pos.cell.y, pos.world)
	if _armies_at.has(node):
		found.assign(_armies_at[node])
	return found


# Indexes for the lookups above, which big maps make often: rebuilt whenever a site or army was added, removed,
# moved or (sites) changed hands since, anywhere ([member SiteState.changes], [member ArmyState.moves]).
var _site_key: Vector2i = Vector2i(-1, -1)
var _site_ids: Array[int] = []
var _site_at: Dictionary[Vector3i, int] = {}
var _sites_by_owner: Dictionary[int, Array] = {}
var _sites_by_world: Dictionary[int, Array] = {}
var _sites_by_kind: Dictionary[String, Array] = {}
## How each site is filed, by its id; whether two share a tile (then the next index is made whole); and those seen that are not in the game yet.
var _filed_sites: Dictionary[int, FiledSite] = {}
var _sites_unsure: bool = false
var _sites_waiting: Array[SiteState] = []
var _gates: Dictionary[Vector3i, Vector3i] = {}
var _armies_by_owner: Dictionary[int, Array] = {}
var _armies_by_world: Dictionary[int, Array] = {}
var _attacking: Array[ArmyState] = []
var _roaming: Array[ArmyState] = []
var _owned: Array[ArmyState] = []
var _owned_key: Vector2i = Vector2i(-1, -1)
var _army_key: Vector2i = Vector2i(-1, -1)
var _army_ids: Array[int] = []
## The armies of [member _army_ids], in the same order.
var _all: Array[ArmyState] = []
var _armies_at: Dictionary[Vector3i, Array] = {}
## How each army is filed, by its id. And the armies seen that are not in the game (yet): the next time it is looked whether they are.
var _filed: Dictionary[int, Filed] = {}
var _waiting: Array[ArmyState] = []
## So many are waited for at most; with more the next index is made whole.
const WAITING_MOST: int = 64


class Filed:
	var army: ArmyState
	var node: Vector3i
	var owner: int
	var attacking: bool
	var roaming: bool


class FiledSite:
	var site: SiteState
	var node: Vector3i
	var owner: int
	var kind: String


func _index_sites() -> void:
	var key: Vector2i = Vector2i(SiteState.changes, sites.size())
	if key == _site_key:
		return
	if not _sites_unsure and _sites_waiting.size() <= WAITING_MOST and _site_key.x >= 0 and _refile_sites(_site_key.x):
		_site_key = key
		return
	_sites_unsure = false
	_sites_waiting = []
	_site_key = key
	_filed_sites.clear()
	_site_ids.assign(sites.keys())
	_site_ids.sort()
	_site_at.clear()
	_sites_by_owner.clear()
	_sites_by_world.clear()
	_sites_by_kind.clear()
	_gates.clear()
	for site_id: int in _site_ids:
		var site: SiteState = sites[site_id]
		var node: Vector3i = Vector3i(site.pos.cell.x, site.pos.cell.y, site.pos.world)
		if not _site_at.has(node):
			_site_at[node] = site_id
		else:
			_sites_unsure = true
		if site.link != null:
			_gates[node] = Vector3i(site.link.cell.x, site.link.cell.y, site.link.world)
		_put_last(_sites_by_owner, site.owner, site)
		_put_last(_sites_by_world, site.pos.world, site)
		_put_last(_sites_by_kind, site.def_id, site)
		var file: FiledSite = FiledSite.new()
		file.site = site
		file.node = node
		file.owner = site.owner
		file.kind = site.def_id
		_filed_sites[site_id] = file


## Files only the sites anew that changed since change number [param since] ([method SiteState.changed_since]), new ones too. False when that is not
## enough: then everything is indexed anew.
func _refile_sites(since: int) -> bool:
	var told: Variant = SiteState.changed_since(since)
	if told == null:
		return false
	var changed: Array[SiteState] = told
	if not _sites_waiting.is_empty():
		changed = _sites_waiting + changed
		_sites_waiting = []
	for site: SiteState in changed:
		if not sites.has(site.id) or sites[site.id] != site:
			if not sites.has(site.id) and _filed_sites.has(site.id) and _filed_sites[site.id].site == site:
				if _gates.has(_filed_sites[site.id].node):
					return false
				_take_site_out(site.id)
			elif not _sites_waiting.has(site):
				_sites_waiting.append(site)
			continue
		var node: Vector3i = Vector3i(site.pos.cell.x, site.pos.cell.y, site.pos.world)
		var file: FiledSite = _filed_sites[site.id] if _filed_sites.has(site.id) else null
		if file != null and file.site != site:
			return false
		if file == null or file.node != node:
			# Only gates and sites that share a tile need more than this: they are rare.
			if _site_at.has(node) or site.link != null or (file != null and _gates.has(file.node)):
				return false
			if file != null:
				_site_at.erase(file.node)
				if file.node.z != node.z:
					_sites_by_world[file.node.z].erase(site)
			_site_at[node] = site.id
		if file == null:
			_site_ids.insert(_site_ids.bsearch(site.id), site.id)
		if file == null or file.node.z != node.z:
			_file_site_in(_sites_by_world, node.z, site)
		if file == null or file.owner != site.owner:
			if file != null:
				_sites_by_owner[file.owner].erase(site)
			_file_site_in(_sites_by_owner, site.owner, site)
		if file == null or file.kind != site.def_id:
			if file != null:
				_sites_by_kind[file.kind].erase(site)
			_file_site_in(_sites_by_kind, site.def_id, site)
		if file == null:
			file = FiledSite.new()
			file.site = site
			_filed_sites[site.id] = file
		file.node = node
		file.owner = site.owner
		file.kind = site.def_id
	# Somebody is gone: nobody says who.
	return _filed_sites.size() == sites.size()


func _take_site_out(site_id: int) -> void:
	var file: FiledSite = _filed_sites[site_id]
	_filed_sites.erase(site_id)
	_site_ids.remove_at(_site_ids.bsearch(site_id))
	_site_at.erase(file.node)
	_sites_by_world[file.node.z].erase(file.site)
	_sites_by_owner[file.owner].erase(file.site)
	_sites_by_kind[file.kind].erase(file.site)


static func _put_last(index: Dictionary, key: Variant, site: SiteState) -> void:
	if not index.has(key):
		index[key] = []
	var there: Array = index[key]
	there.append(site)


## Puts [param site] where it belongs in the list [param key] of [param index], which is in id order.
static func _file_site_in(index: Dictionary, key: Variant, site: SiteState) -> void:
	if not index.has(key):
		index[key] = []
	var there: Array = index[key]
	var low: int = 0
	var high: int = there.size()
	while low < high:
		var middle: int = (low + high) >> 1
		var other: SiteState = there[middle]
		if other.id < site.id:
			low = middle + 1
		else:
			high = middle
	there.insert(low, site)


func _index_armies() -> void:
	var key: Vector2i = Vector2i(ArmyState.moves, armies.size())
	if key == _army_key:
		return
	if _waiting.size() <= WAITING_MOST and _army_key.x >= 0 and _refile(_army_key.x):
		_army_key = key
		return
	_waiting.clear()
	_army_key = key
	_filed.clear()
	_army_ids.assign(armies.keys())
	_army_ids.sort()
	_all.clear()
	_armies_at.clear()
	_armies_by_owner.clear()
	_armies_by_world.clear()
	_attacking.clear()
	_roaming.clear()
	for army_id: int in _army_ids:
		var army: ArmyState = armies[army_id]
		_all.append(army)
		var node: Vector3i = Vector3i(army.pos.cell.x, army.pos.cell.y, army.pos.world)
		var file: Filed = Filed.new()
		file.army = army
		file.node = node
		file.owner = army.owner
		file.attacking = army.attack_target != null
		file.roaming = army.owner == NEUTRAL and army.band != null
		if file.roaming:
			_roaming.append(army)
		_filed[army_id] = file
		if not _armies_at.has(node):
			_armies_at[node] = []
		_armies_at[node].append(army)
		if not _armies_by_owner.has(army.owner):
			_armies_by_owner[army.owner] = []
		_armies_by_owner[army.owner].append(army)
		if not _armies_by_world.has(army.pos.world):
			_armies_by_world[army.pos.world] = []
		_armies_by_world[army.pos.world].append(army)
		if army.attack_target != null:
			_attacking.append(army)


## Files only the armies anew that changed since change number [param since] ([method ArmyState.changed_since]), new ones too. False when that
## is not enough: then everything is indexed anew.
func _refile(since: int) -> bool:
	var told: Variant = ArmyState.changed_since(since)
	if told == null:
		return false
	var changed: Array[ArmyState] = told
	if not _waiting.is_empty():
		changed = _waiting + changed
		_waiting = []
	for army: ArmyState in changed:
		if not armies.has(army.id) or armies[army.id] != army:
			if not armies.has(army.id) and _filed.has(army.id) and _filed[army.id].army == army:
				_take_out(army.id)
			else:
				if not _waiting.has(army):
					_waiting.append(army)
			continue
		var node: Vector3i = Vector3i(army.pos.cell.x, army.pos.cell.y, army.pos.world)
		var attacking: bool = army.attack_target != null
		var roams: bool = army.owner == NEUTRAL and army.band != null
		var file: Filed = null
		if _filed.has(army.id):
			file = _filed[army.id]
			if file.army != army:
				return false
			if file.node != node:
				_armies_at[file.node].erase(army)
				if _armies_at[file.node].is_empty():
					_armies_at.erase(file.node)
				if file.node.z != node.z:
					_armies_by_world[file.node.z].erase(army)
			if file.owner != army.owner:
				_armies_by_owner[file.owner].erase(army)
			if file.attacking and not attacking:
				_attacking.erase(army)
			if file.roaming and not roams:
				_roaming.erase(army)
		else:
			var place: int = _army_ids.bsearch(army.id)
			_army_ids.insert(place, army.id)
			_all.insert(place, army)
		if file == null or file.node != node:
			_file_in(_armies_at, node, army)
		if file == null or file.node.z != node.z:
			_file_in(_armies_by_world, node.z, army)
		if file == null or file.owner != army.owner:
			_file_in(_armies_by_owner, army.owner, army)
		if attacking and (file == null or not file.attacking):
			_attacking.insert(_place_of(_attacking, army), army)
		if roams and (file == null or not file.roaming):
			_roaming.insert(_place_of(_roaming, army), army)
		if file == null:
			file = Filed.new()
			file.army = army
			_filed[army.id] = file
		file.node = node
		file.owner = army.owner
		file.attacking = attacking
		file.roaming = roams
	# Somebody is gone: nobody says who.
	return _filed.size() == armies.size()


func _take_out(army_id: int) -> void:
	var file: Filed = _filed[army_id]
	_filed.erase(army_id)
	var place: int = _army_ids.bsearch(army_id)
	_army_ids.remove_at(place)
	_all.remove_at(place)
	_armies_at[file.node].erase(file.army)
	if _armies_at[file.node].is_empty():
		_armies_at.erase(file.node)
	_armies_by_world[file.node.z].erase(file.army)
	_armies_by_owner[file.owner].erase(file.army)
	if file.attacking:
		_attacking.erase(file.army)
	if file.roaming:
		_roaming.erase(file.army)


static func _file_in(index: Dictionary, key: Variant, army: ArmyState) -> void:
	if not index.has(key):
		index[key] = []
	var there: Array = index[key]
	there.insert(_place_of(there, army), army)


## Where [param army] belongs in [param there], a list in id order.
static func _place_of(there: Array, army: ArmyState) -> int:
	var low: int = 0
	var high: int = there.size()
	while low < high:
		var middle: int = (low + high) >> 1
		var other: ArmyState = there[middle]
		if other.id < army.id:
			low = middle + 1
		else:
			high = middle
	return low


## [param player_id]'s armies led by a commander, in id order; with [param with_leaderless] also their
## leaderless troops ([method ArmyState.leaderless]), which do not count as armies for anything else.
func armies_of(player_id: int, with_leaderless: bool = false) -> Array[ArmyState]:
	_index_armies()
	var found: Array[ArmyState] = []
	if not _armies_by_owner.has(player_id):
		return found
	for army: ArmyState in _armies_by_owner[player_id]:
		if with_leaderless or not army.leaderless():
			found.append(army)
	return found


func to_dict() -> Dictionary:
	var player_list: Array[Dictionary] = []
	for player: PlayerState in players:
		player_list.append(player.to_dict())
	var world_list: Array[Dictionary] = []
	for world: WorldMap in worlds:
		world_list.append(world.to_dict())
	var army_list: Array[Dictionary] = []
	for army_id: int in army_ids_sorted():
		army_list.append(armies[army_id].to_dict())
	var site_list: Array[Dictionary] = []
	for site_id: int in site_ids_sorted():
		site_list.append(sites[site_id].to_dict())
	var data: Dictionary = {
		"format": FORMAT,
		"turn": turn,
		"current_player": current_player,
		"next_id": next_id,
		"winner": winner,
		"victory": victory,
		"chaos": chaos,
		"random_events": random_events,
		"fog": fog,
		"uniques_found": Array(uniques_found),
		"relics_home": Array(relics_home), "swarm_alarms": swarm_alarms.map(func(alarm: SwarmAlarm) -> Dictionary: return alarm.to_dict()),
		"cheats": cheats,
		"relations": relations.duplicate(),
		"locked_relations": locked_relations.keys(),
		"coalitions": coalitions.map(func(coalition: CoalitionState) -> Dictionary: return coalition.to_dict()),
		"relation_acts": relation_acts.duplicate(),
		"rng": rng.to_dict(),
		"players": player_list,
		"worlds": world_list,
		"armies": army_list,
		"sites": site_list,
	}
	if not ground.is_empty():
		var lying: Array[Dictionary] = []
		var nodes: Array[Vector3i] = ground.keys()
		nodes.sort()
		for node: Vector3i in nodes:
			var items: Array[Dictionary] = []
			for item: ItemState in ground[node]:
				items.append(item.to_dict())
			lying.append({"x": node.x, "y": node.y, "world": node.z, "items": items})
		data["ground"] = lying
	if regions:
		data["regions"] = true
	if roaming:
		data["roaming"] = true
		data["wildlife_rest"] = wildlife_rest.duplicate()
	if sky != 0:
		data["sky"] = sky
	if leviathan != null:
		data["leviathan"] = leviathan.to_dict()
	if not buried.is_empty():
		var graves: Array[Array] = []
		for at: Vector3i in buried:
			graves.append([at.x, at.y, at.z, buried[at]])
		data["buried"] = graves
	if not quiet_grounds.is_empty():
		var grounds: Array[Array] = []
		for at: Vector3i in quiet_grounds:
			grounds.append([at.x, at.y, at.z, quiet_grounds[at]])
		data["quiet_grounds"] = grounds
	return data


## Rebuilds a state from [method to_dict] output. Returns null when the data is not a usable state.
static func from_dict(data: Dictionary) -> GameState:
	if DictRead.get_int(data, "format") != FORMAT:
		return null
	var state: GameState = GameState.new()
	state.turn = DictRead.get_int(data, "turn")
	state.current_player = DictRead.get_int(data, "current_player")
	state.next_id = DictRead.get_int(data, "next_id", 1)
	state.winner = DictRead.get_int(data, "winner", -1)
	state.victory = DictRead.get_string(data, "victory")
	state.chaos = DictRead.get_int(data, "chaos")
	state.random_events = DictRead.get_bool(data, "random_events", true)
	state.fog = DictRead.get_bool(data, "fog", false)
	state.regions = DictRead.get_bool(data, "regions", false)
	state.roaming = DictRead.get_bool(data, "roaming", false)
	state.sky = maxi(DictRead.get_int(data, "sky"), 0)
	if data.has("leviathan"):
		state.leviathan = LeviathanState.from_dict(DictRead.get_dict(data, "leviathan"))
	for entry: Dictionary in DictRead.get_dict_array(data, "ground"):
		var items: Array = []
		for item: Dictionary in DictRead.get_dict_array(entry, "items"):
			items.append(ItemState.from_dict(item))
		state.ground[Vector3i(DictRead.get_int(entry, "x"), DictRead.get_int(entry, "y"), DictRead.get_int(entry, "world"))] = items
	var resting: Dictionary = DictRead.get_dict(data, "wildlife_rest")
	for world: Variant in resting:
		state.wildlife_rest[str(world).to_int()] = DictRead.get_int(resting, str(world))
	for entry: Variant in DictRead.get_array(data, "buried"):
		var grave: Array = entry if entry is Array else []
		if grave.size() == 4:
			state.buried[Vector3i(roundi(DictRead.to_float(grave[0])), roundi(DictRead.to_float(grave[1])), roundi(DictRead.to_float(grave[2])))] = str(grave[3])
	for entry: Variant in DictRead.get_array(data, "quiet_grounds"):
		var spot: Array = entry if entry is Array else []
		if spot.size() == 4:
			state.quiet_grounds[Vector3i(roundi(DictRead.to_float(spot[0])), roundi(DictRead.to_float(spot[1])), roundi(DictRead.to_float(spot[2])))] = roundi(DictRead.to_float(spot[3]))
	state.uniques_found = DictRead.get_string_array(data, "uniques_found")
	state.relics_home = DictRead.get_string_array(data, "relics_home")
	for alarm: Dictionary in DictRead.get_dict_array(data, "swarm_alarms"):
		state.swarm_alarms.append(SwarmAlarm.from_dict(alarm))
	state.cheats = DictRead.get_int(data, "cheats")
	var standings: Dictionary = DictRead.get_dict(data, "relations")
	for pair: Variant in standings:
		state.relations[str(pair)] = DictRead.get_int(standings, str(pair))
	for pair: String in DictRead.get_string_array(data, "locked_relations"):
		state.locked_relations[pair] = true
	for coalition: Dictionary in DictRead.get_dict_array(data, "coalitions"):
		state.coalitions.append(CoalitionState.from_dict(coalition))
	var acts: Dictionary = DictRead.get_dict(data, "relation_acts")
	for pair: Variant in acts:
		state.relation_acts[str(pair)] = DictRead.get_int(acts, str(pair))
	state.rng = GameRng.from_dict(DictRead.get_dict(data, "rng"))
	for entry: Dictionary in DictRead.get_dict_array(data, "players"):
		state.players.append(PlayerState.from_dict(entry))
	for entry: Dictionary in DictRead.get_dict_array(data, "worlds"):
		var world: WorldMap = WorldMap.from_dict(entry)
		if not world.is_valid():
			return null
		state.worlds.append(world)
	for entry: Dictionary in DictRead.get_dict_array(data, "armies"):
		var army: ArmyState = ArmyState.from_dict(entry)
		state.armies[army.id] = army
	for entry: Dictionary in DictRead.get_dict_array(data, "sites"):
		var site: SiteState = SiteState.from_dict(entry)
		state.sites[site.id] = site
	if state.players.is_empty() or state.worlds.is_empty():
		return null
	if state.current_player < 0 or state.current_player >= state.players.size():
		return null
	return state


## A fingerprint of the whole state. Two states with the same checksum are the same game.
func checksum() -> String:
	return JSON.stringify(to_dict(), "", true).sha256_text()

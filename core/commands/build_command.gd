class_name BuildCommand
extends Command
## A builder ([Builders]) puts up a building on the free tile they stand on ([member SiteDef.build]): hamlets, farms,
## woodcutters' huts, quarries and mines, each on its own ground. The price is paid and the workers leave the region's free
## people at once ([Population]); they build first and work there afterwards. The builder has walked enough for this month,
## and must stay until it is finished: in months that end without a builder there the work stands still. The building is a
## site like any other, taken by whoever stands on it, finished or not.
##
## The buildings of a cult ([member SiteDef.thralls]) take captives instead of people, from the nearest docks and pens. Beneath the sea they
## need no control of the region and nobody who lives there; on land they do like all others, but for what is built in secret ([Infiltration]).
## The builders of a cult put up hardly anything else ([method Cult.can_build]).
## In the Leviathan nothing needs control, but it must obey nobody else.

const TYPE: String = "build"

var army_id: int = 0
var def_id: String = ""


static func create(player_id: int, army: int, building: String) -> BuildCommand:
	var command: BuildCommand = BuildCommand.new()
	command.player = player_id
	command.army_id = army
	command.def_id = building
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var army: ArmyState = state.get_army(army_id)
	if army == null or army.owner != player:
		return CommandResult.refused(Lang.t("That army is not yours."))
	if not Builders.leads(content, army):
		return CommandResult.refused(Lang.t("Only a builder can build."))
	var refusal: String = refusal_at(content, state, player, army.pos, content.get_site(def_id))
	if not refusal.is_empty():
		return CommandResult.refused(refusal)
	return CommandResult.accepted()


## Why [param player_id] cannot have [param building] put up at [param pos], whoever stands there; "" when they can.
static func refusal_at(content: ContentDB, state: GameState, player_id: int, pos: WorldPos, building: SiteDef) -> String:
	if building == null or building.build == null:
		return Lang.t("That cannot be built.")
	var refused: String = _cult_refusal(content, state, player_id, building)
	if not refused.is_empty():
		return refused
	var sea: bool = _free_at_sea(content, state, pos.world, building)
	if _in_leviathan(state, pos.world) and state.leviathan.owner >= 0 and state.leviathan.owner != player_id:
		return Lang.t("It obeys somebody else.")
	var region: RegionMap.Region = Population.region_at(state, pos)
	if region == null and not sea:
		return Lang.t("Nobody lives here who could build.")
	if not building.build.terrain.has(state.worlds[pos.world].terrain_at(pos.cell)):
		return Lang.t("Only on: %s.") % ", ".join(ground_names(content, building))
	if not sea and Ships.wet_sides(content, state, pos) < building.build.water:
		return Lang.t("Only beside the sea.")
	if state.site_at(pos) != null:
		return Lang.t("There is a site on this tile already.")
	if not sea and not building.secret and not Population.obey(content, state, player_id, pos):
		return Population.not_obeyed(content)
	if region != null and building.build.full > 0:
		var full: int = Housing.of(content, state, Vector2i(pos.world, state.worlds[pos.world].regions.region_at(pos.cell))).percent_later()
		if full < building.build.full:
			return Lang.t("There is room left: people found it when the region is %d%% full, now it is %d%%.") % [building.build.full, full]
	if region != null and region.free_people() < building.workers:
		return Lang.t("It takes %d free people; the region has %d.") % [building.workers, region.free_people()]
	if not Economy.can_afford(state.players[player_id], building.build.cost):
		return Lang.t("Not enough resources (%s).") % Economy.describe(building.build.cost)
	return ""


## Whether [param building] stands on the ground of world [param world] without control: that of a cult beneath the sea, or in the Leviathan.
static func _free_at_sea(content: ContentDB, state: GameState, world: int, building: SiteDef) -> bool:
	return _in_leviathan(state, world) or (building.thralls != null and Depths.sea_of(content, state, world) != null)


static func _in_leviathan(state: GameState, world: int) -> bool:
	return state.leviathan != null and world == state.leviathan.world


## Why [param player_id] can have [param building] nowhere, because its builders do not know it or it lacks the captives; "" when they can.
static func _cult_refusal(content: ContentDB, state: GameState, player_id: int, building: SiteDef) -> String:
	if not known_to(content, state, player_id, building):
		return Lang.t("Your builders do not know how to build that.")
	if building.thralls == null:
		return ""
	var held: int = Cult.held_by(content, state, player_id)
	return "" if held >= building.thralls.build else Lang.t("It takes %d captives; your docks and pens hold %d.") % [building.thralls.build, held]


## Whether [param player_id] knows how to put up [param building] ([method Cult.can_build]).
static func known_to(content: ContentDB, state: GameState, player_id: int, building: SiteDef) -> bool:
	return building.build != null and Cult.can_build(content, state.players[player_id], building)


## [method places] for a building that needs no control: beneath the sea, in the Leviathan and in secret.
static func _places_at_sea(content: ContentDB, state: GameState, player_id: int, world: int, building: SiteDef) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var secret: bool = building.secret and not _free_at_sea(content, state, world, building)
	if (_in_leviathan(state, world) and state.leviathan.owner >= 0 and state.leviathan.owner != player_id) or (secret and Population.on(state, world) == null):
		return found
	if not _cult_refusal(content, state, player_id, building).is_empty() or not Economy.can_afford(state.players[player_id], building.build.cost):
		return found
	var map: WorldMap = state.worlds[world]
	var fits: PackedByteArray = PackedByteArray()
	for terrain_id: String in map.palette:
		fits.append(1 if building.build.terrain.has(terrain_id) else 0)
	var known: PackedByteArray = Sight.explored_mask(state, player_id, world) if Sight.fogged(state, player_id) else PackedByteArray()
	for tile: int in map.tiles.size():
		if fits[map.tiles[tile]] == 0 or (not known.is_empty() and known[tile] == 0):
			continue
		var cell: Vector2i = Vector2i(tile % map.width, floori(float(tile) / map.width))
		var pos: WorldPos = WorldPos.at(world, cell)
		if state.site_at(pos) != null or (secret and (Population.region_at(state, pos) == null or Ships.wet_sides(content, state, pos) < building.build.water)):
			continue
		found.append(cell)
	return found


## The explored tiles of world [param world] where [param player_id] can have [param building] put up now; empty when a whole region has too few
## people or too much room, or it cannot be paid.
static func places(content: ContentDB, state: GameState, player_id: int, world: int, building: SiteDef) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	if building == null or not known_to(content, state, player_id, building):
		return found
	if building.secret or _free_at_sea(content, state, world, building):
		return _places_at_sea(content, state, player_id, world, building)
	var map: RegionMap = Population.on(state, world)
	if map == null:
		return found
	for region: int in map.list.size():
		if map.list[region].ocean or not map.is_present(player_id, region):
			continue
		var commander: int = Population.commander_of(content, state, world, region)
		if commander != player_id and commander != GameState.NOBODY:
			continue
		# In a region that obeys, only the ground and other sites differ from tile to tile.
		var asked: bool = false
		for tile: int in map.tiles_of(region):
			var pos: WorldPos = WorldPos.at(world, Vector2i(tile % map.width, floori(float(tile) / map.width)))
			if not building.build.terrain.has(state.worlds[world].terrain_at(pos.cell)) or not Sight.explored(state, player_id, pos) or state.site_at(pos) != null \
					or Ships.wet_sides(content, state, pos) < building.build.water:
				continue
			if not asked or commander == GameState.NOBODY:
				if not refusal_at(content, state, player_id, pos, building).is_empty():
					if commander == player_id:
						break
					continue
				asked = true
			found.append(pos.cell)
	return found


## The names of the land [param building] stands on.
static func ground_names(content: ContentDB, building: SiteDef) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for terrain_id: String in building.build.terrain:
		names.append(content.get_terrain(terrain_id).name)
	return names


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var army: ArmyState = state.get_army(army_id)
	var building: SiteDef = content.get_site(def_id)
	Economy.pay(state.players[player], building.build.cost)
	var site: SiteState = SiteState.create(state.new_id(), building, army.pos.duplicate_pos())
	site.owner = player
	site.building = building.build.months
	if building.secret:
		site.hidden = true
	state.sites[site.id] = site
	Population.hire(content, state, site)
	if building.thralls != null:
		Cult.bring(content, state, site, building.thralls.build)
		if building.thralls.spent:
			site.captives.clear()
	army.spend_all()
	return [GameEvent.make(GameEvent.BUILDING_STARTED, {"player": player, "site": site.id, "army": army_id, "months": site.building})]


func _fields() -> Dictionary:
	return {"army": army_id, "def": def_id}


static func from_fields(data: Dictionary) -> BuildCommand:
	return BuildCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_string(data, "def"))

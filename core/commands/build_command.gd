class_name BuildCommand
extends Command
## A builder ([Builders]) puts up a building on the free tile they stand on ([member SiteDef.build]): hamlets, farms,
## woodcutters' huts, quarries and mines, each on its own ground. The price is paid and the workers leave the region's free
## people at once ([Population]); they build first and work there afterwards. The builder has walked enough for this month,
## and must stay until it is finished: in months that end without a builder there the work stands still. The building is a
## site like any other, taken by whoever stands on it, finished or not.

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
	var region: RegionMap.Region = Population.region_at(state, pos)
	if region == null:
		return Lang.t("Nobody lives here who could build.")
	if not building.build.terrain.has(state.worlds[pos.world].terrain_at(pos.cell)):
		return Lang.t("Only on: %s.") % ", ".join(ground_names(content, building))
	if Ships.wet_sides(content, state, pos) < building.build.water:
		return Lang.t("Only beside the sea.")
	if state.site_at(pos) != null:
		return Lang.t("There is a site on this tile already.")
	if not Population.obey(content, state, player_id, pos):
		return Population.not_obeyed(content)
	if building.build.full > 0:
		var full: int = Housing.of(content, state, Vector2i(pos.world, state.worlds[pos.world].regions.region_at(pos.cell))).percent_later()
		if full < building.build.full:
			return Lang.t("There is room left: people found it when the region is %d%% full, now it is %d%%.") % [building.build.full, full]
	if region.free_people() < building.workers:
		return Lang.t("It takes %d free people; the region has %d.") % [building.workers, region.free_people()]
	if not Economy.can_afford(state.players[player_id], building.build.cost):
		return Lang.t("Not enough resources (%s).") % Economy.describe(building.build.cost)
	return ""


## The explored tiles of world [param world] where [param player_id] can have [param building] put up now; empty when a whole region has too few
## people or too much room, or it cannot be paid.
static func places(content: ContentDB, state: GameState, player_id: int, world: int, building: SiteDef) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var map: RegionMap = Population.on(state, world)
	if map == null or building == null or building.build == null:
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
	state.sites[site.id] = site
	Population.hire(content, state, site)
	army.spend_all()
	return [GameEvent.make(GameEvent.BUILDING_STARTED, {"player": player, "site": site.id, "army": army_id, "months": site.building})]


func _fields() -> Dictionary:
	return {"army": army_id, "def": def_id}


static func from_fields(data: Dictionary) -> BuildCommand:
	return BuildCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "army"), DictRead.get_string(data, "def"))

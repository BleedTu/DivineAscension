class_name BuildShipCommand
extends Command
## Builds a ship ([Ships]) at a dock its player holds ([member SiteDef.ships]), one a month at each. Smaller docks need a builder on the
## spot, whose month it takes. The ship lies on the water beside the dock at once.

const TYPE: String = "build_ship"

var site_id: int = 0
var unit_id: String = ""


static func create(player_id: int, site: int, unit: String) -> BuildShipCommand:
	var command: BuildShipCommand = BuildShipCommand.new()
	command.player = player_id
	command.site_id = site
	command.unit_id = unit
	return command


func type_name() -> String:
	return TYPE


## Whether ships are built at [param site] at all.
static func builds_at(content: ContentDB, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	return def != null and def.ships != null and site.building == 0


## Whether [param player_id] builds ships of kind [param def] at all: only a cult has some for captives.
static func known_to(content: ContentDB, state: GameState, player_id: int, def: UnitDef) -> bool:
	return def.holds == 0 or Cult.of(content, state.players[player_id]) != null


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var site: SiteState = state.get_site(site_id)
	if site == null or site.owner != player:
		return CommandResult.refused(Lang.t("You do not hold that site."))
	var def: UnitDef = content.get_unit(unit_id)
	if not builds_at(content, site) or def == null or def.carries == 0 or not content.get_site(site.def_id).ships.kinds.has(unit_id):
		return CommandResult.refused(Lang.t("That ship cannot be built here."))
	if not known_to(content, state, player, def):
		return CommandResult.refused(Lang.t("That ship cannot be built here."))
	if site.ship_turn == state.turn:
		return CommandResult.refused(Lang.t("One ship a month is built here."))
	var builder: ArmyState = Builders.at(content, state, site)
	if content.get_site(site.def_id).ships.builder and builder == null:
		return CommandResult.refused(Lang.t("A builder must stand there."))
	if content.get_site(site.def_id).ships.builder and builder.points_left() <= 0:
		return CommandResult.refused(Lang.t("The builder has done enough this month."))
	if Ships.slipway(content, state, site) == null:
		return CommandResult.refused(Lang.t("There is no open water beside it."))
	if not Economy.can_afford(state.players[player], def.cost):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(def.cost))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var site: SiteState = state.get_site(site_id)
	var def: UnitDef = content.get_unit(unit_id)
	Economy.pay(state.players[player], def.cost)
	site.ship_turn = state.turn
	if content.get_site(site.def_id).ships.builder:
		Builders.at(content, state, site).spend_all()
	var army: ArmyState = Ships.launch(content, state, site, def)
	return [GameEvent.make(GameEvent.SHIP_BUILT, {"player": player, "site": site_id, "unit": unit_id, "army": army.id, "pos": army.pos.to_dict()})]


func _fields() -> Dictionary:
	return {"site": site_id, "unit": unit_id}


static func from_fields(data: Dictionary) -> BuildShipCommand:
	return BuildShipCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "site"), DictRead.get_string(data, "unit"))

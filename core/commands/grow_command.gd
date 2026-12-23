class_name GrowCommand
extends Command
## One of the player's settlements grows into the next larger one ([member SiteDef.grows]): a hamlet into a village, a
## village into a town. Its people do it themselves, no commander is needed: they must obey the player, be enough in the
## region, and the price is paid at once. Until it is done the settlement goes on as it was; whoever takes it meanwhile
## gets the larger one.

const TYPE: String = "grow"

var site_id: int = 0


static func create(player_id: int, site: int) -> GrowCommand:
	var command: GrowCommand = GrowCommand.new()
	command.player = player_id
	command.site_id = site
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var site: SiteState = state.get_site(site_id)
	if site == null or site.owner != player:
		return CommandResult.refused(Lang.t("You do not hold that site."))
	var def: SiteDef = content.get_site(site.def_id)
	if def == null or def.grows == null or Population.region_at(state, site.pos) == null:
		return CommandResult.refused(Lang.t("It cannot grow."))
	if site.building > 0:
		return CommandResult.refused(Lang.t("It is not finished yet."))
	if site.growing > 0:
		return CommandResult.refused(Lang.t("It is growing already."))
	if not Population.obey(content, state, player, site.pos):
		return CommandResult.refused(Population.not_obeyed(content))
	var people: int = Housing.people_in(content, state, Vector2i(site.pos.world, state.worlds[site.pos.world].regions.region_at(site.pos.cell)))
	if people < def.grows.people:
		return CommandResult.refused(Lang.t("It takes %d people living in the region; there are %d.") % [def.grows.people, people])
	if not Economy.can_afford(state.players[player], def.grows.cost):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(def.grows.cost))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var site: SiteState = state.get_site(site_id)
	var grows: SiteDef.Grows = content.get_site(site.def_id).grows
	Economy.pay(state.players[player], grows.cost)
	site.growing = grows.months
	return [GameEvent.make(GameEvent.SITE_GROWS, {"player": player, "site": site_id, "to": grows.into, "months": grows.months})]


func _fields() -> Dictionary:
	return {"site": site_id}


static func from_fields(data: Dictionary) -> GrowCommand:
	return GrowCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "site"))

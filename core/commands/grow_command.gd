class_name GrowCommand
extends Command
## One of the player's settlements grows into the next larger one ([member SiteDef.grows]): a hamlet into a village, a
## village into a town. Its people do it themselves, no commander is needed: they must obey the player, be enough in the
## region, and the price is paid at once. Until it is done the settlement goes on as it was; whoever takes it meanwhile
## gets the larger one.
##
## Buildings are enlarged the same way: a farm, mine, quarry or lumber camp into the next larger one. It takes the
## workers the larger one needs beside its own at once ([method Population.needed]); it stands still while they are missing.
## A builder must stand there at the start, and until it is done ([Builders]).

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
	var more: int = content.get_site(def.grows.into).workers - site.worker_count()
	var free: int = Population.region_at(state, site.pos).free_people()
	if def.workers > 0 and free < more:
		return CommandResult.refused(Lang.t("It takes %d more free people; the region has %d.") % [more, free])
	if def.workers > 0 and not Cult.can_build(content, state.players[player], content.get_site(def.grows.into)):
		return CommandResult.refused(Lang.t("Your builders do not know how to build that."))
	if def.workers > 0 and Builders.at(content, state, site) == null:
		return CommandResult.refused(Lang.t("A builder must stand there."))
	if not Economy.can_afford(state.players[player], def.grows.cost):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(def.grows.cost))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var site: SiteState = state.get_site(site_id)
	var grows: SiteDef.Grows = content.get_site(site.def_id).grows
	Economy.pay(state.players[player], grows.cost)
	site.growing = grows.months
	if content.get_site(site.def_id).workers > 0:
		Population.hire(content, state, site)
		Builders.at(content, state, site).spend_all()
	return [GameEvent.make(GameEvent.SITE_GROWS, {"player": player, "site": site_id, "to": grows.into, "months": grows.months})]


func _fields() -> Dictionary:
	return {"site": site_id}


static func from_fields(data: Dictionary) -> GrowCommand:
	return GrowCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "site"))

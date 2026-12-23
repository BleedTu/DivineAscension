class_name WorkCommand
extends Command
## Closes one of the player's sites that need workers, or opens it again ([Population]). Closed, its workers are free at
## once and it makes nothing (a building site stands still); opened, it takes them from the region's free people.

const TYPE: String = "work"

var site_id: int = 0
var open: bool = true


static func create(player_id: int, site: int, opened: bool) -> WorkCommand:
	var command: WorkCommand = WorkCommand.new()
	command.player = player_id
	command.site_id = site
	command.open = opened
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var site: SiteState = state.get_site(site_id)
	if site == null or site.owner != player:
		return CommandResult.refused(Lang.t("You do not hold that site."))
	var def: SiteDef = content.get_site(site.def_id)
	var region: RegionMap.Region = Population.region_at(state, site.pos)
	if def == null or def.workers <= 0 or region == null:
		return CommandResult.refused(Lang.t("Nobody needs to work there."))
	var closed: bool = Population.is_closed(content, state, site)
	if open != closed:
		return CommandResult.refused(Lang.t("It is open already.") if open else Lang.t("It is closed already."))
	if not open:
		return CommandResult.accepted()
	if not Population.obey(content, state, player, site.pos):
		return CommandResult.refused(Population.not_obeyed(content))
	if region.free_people() < def.workers - site.worker_count():
		return CommandResult.refused(Lang.t("It takes %d free people; the region has %d.") % [def.workers, region.free_people()])
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var site: SiteState = state.get_site(site_id)
	site.shut = not open
	if open:
		Population.hire(content, state, site)
	else:
		Population.release(state, site)
	return [GameEvent.make(GameEvent.WORK_CHANGED, {"player": player, "site": site_id, "open": open})]


func _fields() -> Dictionary:
	return {"site": site_id, "open": open}


static func from_fields(data: Dictionary) -> WorkCommand:
	return WorkCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "site"), DictRead.get_bool(data, "open", true))

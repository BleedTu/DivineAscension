class_name CultOrderCommand
extends Command
## What a building of a cult does with its captives ([Cult]): a pool gets as many as the stars ask for this month, once a month; an altar
## offers them or rests; a loom weaves small Deep Ones into a large one; and more captives can be brought from the docks and pens around it.

const TYPE: String = "cult_order"
## It leaves its captives alone.
const REST: String = "rest"
## The offering to a pool.
const OFFER: String = "offer"
## A loom makes the unit named after it.
const WEAVE: String = "weave:"
## An altar goes on.
const WORK: String = "work"
## As many captives as make one load come from the docks and pens in reach.
const BRING: String = "bring"

var site_id: int = 0
## [constant REST], [constant WORK], [constant BRING], [constant OFFER] or [constant WEAVE] and a unit id.
var order: String = REST


static func create(player_id: int, site: int, what: String) -> CultOrderCommand:
	var command: CultOrderCommand = CultOrderCommand.new()
	command.player = player_id
	command.site_id = site
	command.order = what
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var site: SiteState = state.get_site(site_id)
	if site == null or site.owner != player:
		return CommandResult.refused(Lang.t("You do not hold that site."))
	var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls
	if thralls == null or Cult.of(content, state.players[player]) == null:
		return CommandResult.refused(Lang.t("No such order."))
	if site.building > 0:
		return CommandResult.refused(Lang.t("It is not finished."))
	if order == BRING:
		if thralls.each == 0:
			return CommandResult.refused(Lang.t("No such order."))
		if thralls.most - Horde.count(site.captives) <= 0:
			return CommandResult.refused(Lang.t("There is no work for more."))
		if Cult.held_near(content, state, site) == 0:
			return CommandResult.refused(Lang.t("No dock or pens of yours within %d tiles hold captives.") % Cult.of(content, state.players[player]).reach)
		return CommandResult.accepted()
	if order.begins_with(WEAVE):
		var weave: SiteDef.Weave = Cult.weave_of(thralls, order.trim_prefix(WEAVE))
		if weave == null:
			return CommandResult.refused(Lang.t("No such order."))
		var refused: String = Cult.loom_refusal(content, state, site, weave)
		return CommandResult.accepted() if refused.is_empty() else CommandResult.refused(refused)
	if order == OFFER and thralls.is_pool():
		var why: String = Cult.pool_refusal(content, state, site)
		return CommandResult.accepted() if why.is_empty() else CommandResult.refused(why)
	return CommandResult.accepted() if [REST, WORK].has(order) and thralls.offers > 0 else CommandResult.refused(Lang.t("No such order."))


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var site: SiteState = state.get_site(site_id)
	if order == BRING:
		var thralls: SiteDef.Thralls = content.get_site(site.def_id).thralls
		Cult.bring(content, state, site, mini(thralls.each, thralls.most - Horde.count(site.captives)), Cult.of(content, state.players[player]).reach)
	elif order == OFFER:
		return Cult.offer_to_pool(content, state, site)
	elif order.begins_with(WEAVE):
		return Cult.weave_at(content, state, site, Cult.weave_of(content.get_site(site.def_id).thralls, order.trim_prefix(WEAVE)))
	else:
		site.order = order
	return [GameEvent.make(GameEvent.WORK_CHANGED, {"player": player, "site": site_id, "open": order != REST})]


func _fields() -> Dictionary:
	return {"site": site_id, "order": order}


static func from_fields(data: Dictionary) -> CultOrderCommand:
	return CultOrderCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "site"), DictRead.get_string(data, "order", REST))

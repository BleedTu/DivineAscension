class_name HireMercenaryCommand
extends Command
## Hires one of this month's mercenary offers ([Mercenaries]) at a site the player holds that can recruit. The
## band joins the player's army there; the offer is gone for the month. It uses no recruitment slot.

const TYPE: String = "hire_mercenary"

var offer_id: String = ""
var site_id: int = 0


static func create(player_id: int, offer: String, site: int) -> HireMercenaryCommand:
	var command: HireMercenaryCommand = HireMercenaryCommand.new()
	command.player = player_id
	command.offer_id = offer
	command.site_id = site
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	if player < 0 or player >= state.players.size():
		return CommandResult.refused("Nobody can hire that.")
	var owner: PlayerState = state.players[player]
	var offer: MercenaryDef = content.get_mercenary(offer_id)
	if offer == null or not owner.offers.has(offer_id):
		return CommandResult.refused("Those mercenaries are not for hire this month.")
	var site: SiteState = state.get_site(site_id)
	var site_def: SiteDef = content.get_site(site.def_id) if site != null else null
	if site == null or site.owner != player or site_def == null or not site_def.recruit:
		return CommandResult.refused("Mercenaries come to a citadel of yours.")
	if RecruitCommand.army_here(state, site, player) == null:
		return CommandResult.refused("Mercenaries need a commander on the site to lead them.")
	if not Economy.can_afford(owner, offer.cost):
		return CommandResult.refused("Not enough resources (%s)." % Economy.describe(offer.cost))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var owner: PlayerState = state.players[player]
	var offer: MercenaryDef = content.get_mercenary(offer_id)
	var site: SiteState = state.get_site(site_id)
	var army: ArmyState = RecruitCommand.army_here(state, site, player)
	Economy.pay(owner, offer.cost)
	owner.offers.remove_at(owner.offers.find(offer_id))
	var unit: UnitDef = content.get_unit(offer.unit)
	for _i: int in offer.count:
		army.units.append(UnitState.create(state.new_id(), unit))
	return [GameEvent.make(GameEvent.MERCENARY_HIRED, {"player": player, "offer": offer_id, "site": site_id,
		"unit": offer.unit, "count": offer.count, "army": army.id})]


func _fields() -> Dictionary:
	return {"offer": offer_id, "site": site_id}


static func from_fields(data: Dictionary) -> HireMercenaryCommand:
	return HireMercenaryCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "offer"), DictRead.get_int(data, "site"))

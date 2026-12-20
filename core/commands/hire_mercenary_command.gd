class_name HireMercenaryCommand
extends Command
## Hires one of this month's mercenary offers ([Mercenaries]) at a site the player holds that can recruit. The
## band joins the player's army there; a hired commander (a Captain) leads a new army of its own there instead,
## which cannot move until next month, and needs no commander on the site. The offer is gone for the month.
## It uses no recruitment slot.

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
		return CommandResult.refused(Lang.t("Nobody can hire that."))
	var owner: PlayerState = state.players[player]
	var offer: MercenaryDef = content.get_mercenary(offer_id)
	if offer == null or not owner.offers.has(offer_id):
		return CommandResult.refused(Lang.t("Those mercenaries are not for hire this month."))
	var site: SiteState = state.get_site(site_id)
	var site_def: SiteDef = content.get_site(site.def_id) if site != null else null
	if site == null or site.owner != player or site_def == null or not site_def.recruit:
		return CommandResult.refused(Lang.t("Mercenaries come to a citadel of yours."))
	var unit: UnitDef = content.get_unit(offer.unit)
	if unit == null:
		return CommandResult.refused(Lang.t("Nobody answers that offer."))
	if not unit.commander and RecruitCommand.army_here(state, site, player) == null:
		return CommandResult.refused(Lang.t("Mercenaries need a commander on the site to lead them."))
	if not Imperium.can_take(content, state, state.players[player], offer.count):
		return CommandResult.refused(Lang.t("A noble may have at most %d troops.") % Imperium.subject_def(content, state.players[player]).noble_army_cap)
	var points: int = Leadership.points_of(unit) * offer.count
	if not unit.commander and Leadership.army_with_room(content, state, site.pos, player, points) == null:
		return CommandResult.refused(Lang.t("Your commanders here cannot lead %d more command points.") % points)
	if not Economy.can_afford(owner, offer.cost):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(offer.cost))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var owner: PlayerState = state.players[player]
	var offer: MercenaryDef = content.get_mercenary(offer_id)
	var site: SiteState = state.get_site(site_id)
	Economy.pay(owner, offer.cost)
	owner.offers.remove_at(owner.offers.find(offer_id))
	var unit: UnitDef = content.get_unit(offer.unit)
	var army: ArmyState = Leadership.army_with_room(content, state, site.pos, player, Leadership.points_of(unit) * offer.count)
	if unit.commander:
		army = ArmyState.new()
		army.id = state.new_id()
		army.owner = player
		army.pos = site.pos.duplicate_pos()
		army.ap = 0
		state.armies[army.id] = army
	for _i: int in offer.count:
		var hired: UnitState = UnitState.create(state.new_id(), unit)
		army.units.append(hired)
		if unit.commander and army.leader_id == 0:
			army.leader_id = hired.id
	return [GameEvent.make(GameEvent.MERCENARY_HIRED, {"player": player, "offer": offer_id, "site": site_id,
		"unit": offer.unit, "count": offer.count, "army": army.id})]


func _fields() -> Dictionary:
	return {"offer": offer_id, "site": site_id}


static func from_fields(data: Dictionary) -> HireMercenaryCommand:
	return HireMercenaryCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "offer"), DictRead.get_int(data, "site"))

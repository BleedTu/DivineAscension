class_name HireMercenaryCommand
extends Command
## Hires one of this month's mercenary offers ([Mercenaries]) at a site the player holds that can recruit. The
## band joins the army [member army_id] or another of the player's there ([method Leadership.takes]), or stands guard
## when nobody there can lead it; a hired commander (a Captain) leads a new army of its own there instead, which can
## move at once. The offer is gone for the month.
## It uses no recruitment slot.

const TYPE: String = "hire_mercenary"

var offer_id: String = ""
var site_id: int = 0
## The army meant to take the band in (-1: any).
var army_id: int = -1


static func create(player_id: int, offer: String, site: int, army: int = -1) -> HireMercenaryCommand:
	var command: HireMercenaryCommand = HireMercenaryCommand.new()
	command.player = player_id
	command.offer_id = offer
	command.site_id = site
	command.army_id = army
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
	if site == null or site.owner != player or not Mercenaries.come_to(content, state, offer, site):
		return CommandResult.refused(Lang.t("Mercenaries come to a citadel of yours.") if offer.race.is_empty() else Lang.t("They come only to a town of their people that you hold."))
	var unit: UnitDef = content.get_unit(offer.unit)
	if unit == null:
		return CommandResult.refused(Lang.t("Nobody answers that offer."))
	var terms: Mercenaries.Terms = Mercenaries.terms(content, state, player, offer)
	if not Imperium.can_take(content, state, state.players[player], terms.count):
		return CommandResult.refused(Lang.t("A noble may have at most %d troops.") % Imperium.subject_def(content, state.players[player]).noble_army_cap)
	if not Economy.can_afford(owner, terms.cost()):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(terms.cost()))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var owner: PlayerState = state.players[player]
	var offer: MercenaryDef = content.get_mercenary(offer_id)
	var site: SiteState = state.get_site(site_id)
	var terms: Mercenaries.Terms = Mercenaries.terms(content, state, player, offer)
	Economy.pay(owner, terms.cost())
	owner.offers.remove_at(owner.offers.find(offer_id))
	Mercenaries.taken(content, state, player, offer_id)
	var unit: UnitDef = content.get_unit(offer.unit)
	var army: ArmyState = null
	if not unit.commander:
		army = Leadership.station(content, state, site.pos, player, unit, terms.count, army_id)
	else:
		army = ArmyState.new()
		army.id = state.new_id()
		army.owner = player
		army.pos = site.pos.duplicate_pos()
		state.armies[army.id] = army
		for _i: int in terms.count:
			army.units.append(UnitState.create(state.new_id(), unit))
		army.leader_id = army.units[0].id
		army.rest(content)
	if terms.level > 0:
		# They bring the experience of their level, and its hit points.
		var gains: Array[Dictionary] = []
		for unit_state: UnitState in army.units.slice(-terms.count):
			gains.append({"unit": unit_state.id, "xp": Experience.needed(content, unit, terms.level)})
		Experience.apply(content, state, [army] as Array[ArmyState], gains)
	return [GameEvent.make(GameEvent.MERCENARY_HIRED, {"player": player, "offer": offer_id, "site": site_id,
		"unit": offer.unit, "count": terms.count, "level": terms.level, "army": army.id})]


func _fields() -> Dictionary:
	return {"offer": offer_id, "site": site_id, "army": army_id}


static func from_fields(data: Dictionary) -> HireMercenaryCommand:
	return HireMercenaryCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "offer"), DictRead.get_int(data, "site"),
		DictRead.get_int(data, "army", -1))

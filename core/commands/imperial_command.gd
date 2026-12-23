class_name ImperialCommand
extends Command
## A subject asks a service of its overlord ([Imperium]), each with its own cooldown:
## - give_gold: [member amount] gold into the overlord's treasury, for favor;
## - give_army: army [member army_id] joins the overlord's forces, for favor by its power; it must stand on or
##   next to one of the overlord's sites, and the faction's hero cannot be given;
## - ask_army: one of the overlord's patrols serves it for some months (from a rank), for favor;
## - buy_army: a new army of the overlord's serves it for longer, for a dear price and favor (from a higher rank); it
##   stands at a site of the subject's that recruits;
## - pay_compensation: the gold its overlord demands for the damage in its ledger;
## - vote: its vote on the Senate's coming proposal ([member amount] 1 for, 0 against).

const TYPE: String = "imperial"

var service: String = ""
var amount: int = 0
var army_id: int = 0


static func create(player_id: int, what: String, how_much: int = 0, army: int = 0) -> ImperialCommand:
	var command: ImperialCommand = ImperialCommand.new()
	command.player = player_id
	command.service = what
	command.amount = how_much
	command.army_id = army
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var subject: PlayerState = state.players[player]
	if not Imperium.is_subject(content, state, subject):
		return CommandResult.refused(Lang.t("You serve no overlord in this game."))
	if not Imperium.SERVICES.has(service):
		return CommandResult.refused(Lang.t("Unknown service."))
	if not Imperium.ready(state, subject, service):
		var months: int = subject.ready_at[service] - state.turn
		return CommandResult.refused(Lang.n("You can do that again in %d month.", "You can do that again in %d months.", months) % months)
	var def: SubjectDef = Imperium.subject_def(content, subject)
	var rank: int = Imperium.rank_of(content, state, subject)
	match service:
		Imperium.GIVE_GOLD:
			if amount < def.gold_least:
				return CommandResult.refused(Lang.t("Give at least %d gold.") % def.gold_least)
			if not Economy.can_afford(subject, {"gold": amount} as Dictionary[String, int]):
				return CommandResult.refused(Lang.t("You do not have that much gold."))
		Imperium.GIVE_ARMY:
			var army: ArmyState = state.get_army(army_id)
			if army == null or army.owner != player or army.units.is_empty():
				return CommandResult.refused(Lang.t("That army is not yours."))
			if subject.loans.has(army_id):
				return CommandResult.refused(Lang.t("That army is the Empire's already."))
			if Builders.leads(content, army):
				return CommandResult.refused(Lang.t("The Empire wants soldiers, not builders."))
			var faction: FactionDef = content.get_faction(subject.faction_id)
			for unit: UnitState in army.units:
				if unit.def_id == faction.commander:
					return CommandResult.refused(Lang.t("Your %s cannot be given away.") % content.get_unit(unit.def_id).name)
			if not _near_overlord(content, state, army):
				return CommandResult.refused(Lang.t("The army must stand on or next to one of the Empire's sites."))
		Imperium.ASK_ARMY:
			if rank < def.ask_from_rank:
				return CommandResult.refused(Lang.t("Only senators of rank %d or higher may ask for an army.") % def.ask_from_rank)
			if subject.favor < def.ask_favor:
				return CommandResult.refused(Lang.t("That costs %d favor.") % def.ask_favor)
			if Imperium.free_patrol(content, state, subject) == null:
				return CommandResult.refused(Lang.t("The Empire has no army to spare."))
		Imperium.VOTE:
			if Imperium.overlord(content, state, subject).proposal.is_empty():
				return CommandResult.refused(Lang.t("The Senate has nothing to vote on."))
		Imperium.PAY:
			if subject.owed <= 0:
				return CommandResult.refused(Lang.t("The Empire demands nothing of you."))
			if not Economy.can_afford(subject, {"gold": subject.owed} as Dictionary[String, int]):
				return CommandResult.refused(Lang.t("You do not have %d gold.") % subject.owed)
		Imperium.BUY_ARMY:
			if rank < def.buy_from_rank:
				return CommandResult.refused(Lang.t("Only senators of rank %d or higher may buy an army.") % def.buy_from_rank)
			if subject.favor < def.buy_favor:
				return CommandResult.refused(Lang.t("That costs %d favor.") % def.buy_favor)
			if not Economy.can_afford(subject, def.buy_price):
				return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(def.buy_price))
			if _muster(content, state) == null:
				return CommandResult.refused(Lang.t("You hold no site where it could muster."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var subject: PlayerState = state.players[player]
	match service:
		Imperium.GIVE_GOLD:
			return Imperium.give_gold(content, state, subject, amount)
		Imperium.GIVE_ARMY:
			return Imperium.give_army(content, state, subject, state.get_army(army_id))
		Imperium.ASK_ARMY:
			return Imperium.lend(content, state, subject, Imperium.free_patrol(content, state, subject), "asked")
		Imperium.BUY_ARMY:
			return Imperium.buy(content, state, subject, _muster(content, state))
		Imperium.PAY:
			return Imperium.pay_compensation(content, state, subject)
		Imperium.VOTE:
			subject.vote = "for" if amount > 0 else "against"
	return []


func _near_overlord(content: ContentDB, state: GameState, army: ArmyState) -> bool:
	var lord: PlayerState = Imperium.overlord(content, state, state.players[player])
	for site: SiteState in state.sites_of(lord.id):
		var gap: Vector2i = (site.pos.cell - army.pos.cell).abs()
		if site.pos.world == army.pos.world and maxi(gap.x, gap.y) <= 1:
			return true
	return false


## The subject's first site (by id) that recruits, where a bought army musters; null when it holds none.
func _muster(content: ContentDB, state: GameState) -> SiteState:
	for site: SiteState in state.sites_of(player):
		var def: SiteDef = content.get_site(site.def_id)
		if def != null and def.recruit:
			return site
	return null


func _fields() -> Dictionary:
	return {"service": service, "amount": amount, "army": army_id}


static func from_fields(data: Dictionary) -> ImperialCommand:
	return ImperialCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "service"),
		DictRead.get_int(data, "amount"), DictRead.get_int(data, "army"))

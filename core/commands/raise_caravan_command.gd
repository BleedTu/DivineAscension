class_name RaiseCaravanCommand
extends Command
## Outfits a caravan at a market its player holds ([member SiteDef.market]). It trades on its own from then on ([Merchants]).

const TYPE: String = "raise_caravan"

var site_id: int = 0


static func create(player_id: int, site: int) -> RaiseCaravanCommand:
	var command: RaiseCaravanCommand = RaiseCaravanCommand.new()
	command.player = player_id
	command.site_id = site
	return command


func type_name() -> String:
	return TYPE


## Whether caravans are outfitted at [param site] at all.
static func raises_at(content: ContentDB, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	return def != null and def.market and site.building == 0 and content.guild != null


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var site: SiteState = state.get_site(site_id)
	if site == null or site.owner != player:
		return CommandResult.refused(Lang.t("You do not hold that site."))
	if not raises_at(content, site):
		return CommandResult.refused(Lang.t("Caravans set out from a market."))
	var rules: TradeDef = content.guild.trade
	if Merchants.caravans_of(content, state, site) >= rules.own.most:
		return CommandResult.refused(Lang.t("A market has %d caravans at most.") % rules.own.most)
	if not Economy.can_afford(state.players[player], rules.cost):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(rules.cost))
	if Merchants._beside(content, state, site, site.pos) == null:
		return CommandResult.refused(Lang.t("There is no free ground beside it."))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var site: SiteState = state.get_site(site_id)
	var rules: TradeDef = content.guild.trade
	Economy.pay(state.players[player], rules.cost)
	var army: ArmyState = NpcFactions.raise(content, state, player, Merchants._beside(content, state, site, site.pos), rules.own.units)
	army.band = BandState.create(rules.own.band, site.id, BandState.REST)
	army.band.idle = 1
	return [GameEvent.make(GameEvent.CARAVAN_RAISED, {"player": player, "site": site_id, "army": army.id, "pos": army.pos.to_dict()})]


func _fields() -> Dictionary:
	return {"site": site_id}


static func from_fields(data: Dictionary) -> RaiseCaravanCommand:
	return RaiseCaravanCommand.create(DictRead.get_int(data, "player"), DictRead.get_int(data, "site"))

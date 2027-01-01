class_name AtoneCommand
extends Command
## Who was banned by the guild of merchants ([method Merchants.banned]) pays a very large sum and gives back the trading islands it still holds. Then they
## trade with it again.

const TYPE: String = "atone"


static func create(player_id: int) -> AtoneCommand:
	var command: AtoneCommand = AtoneCommand.new()
	command.player = player_id
	return command


func type_name() -> String:
	return TYPE


func validate(content: ContentDB, state: GameState) -> CommandResult:
	if not Merchants.banned(content, state, player):
		return CommandResult.refused(Lang.t("The merchants have nothing against you."))
	for site: SiteState in Merchants.taken_by(content, state, player):
		if state.armies_at(site.pos).any(func(army: ArmyState) -> bool: return army.owner == player):
			return CommandResult.refused(Lang.t("Your armies must leave the %s first.") % content.get_site(site.def_id).name)
	if not Economy.can_afford(state.players[player], content.guild.trade.atone):
		return CommandResult.refused(Lang.t("Not enough resources (%s).") % Economy.describe(content.guild.trade.atone))
	return CommandResult.accepted()


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	return [Merchants.forgive(content, state, player)]


func _fields() -> Dictionary:
	return {}


static func from_fields(data: Dictionary) -> AtoneCommand:
	return AtoneCommand.create(DictRead.get_int(data, "player"))

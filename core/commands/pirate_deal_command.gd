class_name PirateDealCommand
extends Command
## A deal with the pirates ([Pirates]): pay them to be left alone, hire them against somebody, or buy the captives they have for sale.

const TYPE: String = "pirate_deal"
const TRIBUTE: String = "tribute"
const HIRE: String = "hire"
const SLAVES: String = "slaves"

var deal: String = TRIBUTE
## Whom they are hired against.
var against: int = -1


static func create(player_id: int, kind: String, enemy: int = -1) -> PirateDealCommand:
	var command: PirateDealCommand = PirateDealCommand.new()
	command.player = player_id
	command.deal = kind
	command.against = enemy
	return command


func type_name() -> String:
	return TYPE


## The gold it costs. For captives: for as many as the player can pay for.
func price(content: ContentDB, state: GameState) -> int:
	match deal:
		TRIBUTE:
			return Pirates.tribute_of(content, state, player)
		HIRE:
			return Pirates.hire_price(content, state, against)
	return count(content, state) * content.pirates.piracy.price


## How many captives the player would get.
func count(content: ContentDB, state: GameState) -> int:
	var gold: int = state.players[player].resources["gold"] if state.players[player].resources.has("gold") else 0
	return mini(Pirates.for_sale(content, state, Pirates.seat_of(content, state)), floori(gold / float(maxi(content.pirates.piracy.price, 1))))


func validate(content: ContentDB, state: GameState) -> CommandResult:
	var seat: PlayerState = Pirates.seat_of(content, state)
	if seat == null or seat.id == player or Pirates.coves_of(content, state, seat).is_empty():
		return CommandResult.refused(Lang.t("There are no pirates left to deal with."))
	match deal:
		TRIBUTE:
			if seat.tributes.has(player) and seat.tributes[player] >= state.turn:
				return CommandResult.refused(Lang.t("They leave you alone already."))
		HIRE:
			var refused: String = _refuses(content, state, seat)
			if not refused.is_empty():
				return CommandResult.refused(refused)
		SLAVES:
			if Pirates.for_sale(content, state, seat) == 0:
				return CommandResult.refused(Lang.t("They have nobody for sale."))
			if not Pirates.keeps_slaves(content, state.players[player]):
				return CommandResult.refused(Lang.t("Your people keep no slaves."))
			var home: SiteState = state.get_site(state.players[player].home_site)
			if home == null or home.owner != player or Population.region_at(state, home.pos) == null:
				return CommandResult.refused(Lang.t("You have no home to bring them to."))
			if count(content, state) == 0:
				return CommandResult.refused(Lang.t("Not enough gold."))
		_:
			return CommandResult.refused(Lang.t("There are no pirates left to deal with."))
	if deal != SLAVES and not Economy.can_afford(state.players[player], {"gold": price(content, state)} as Dictionary[String, int]):
		return CommandResult.refused(Lang.t("Not enough gold."))
	return CommandResult.accepted()


## Why they do not take the job; "" when they do.
func _refuses(content: ContentDB, state: GameState, seat: PlayerState) -> String:
	if Pirates.at_work(state, seat):
		return Lang.t("Somebody has hired them already.")
	if not Relations.is_pair(state, player, against) or against == seat.id or state.players[against].eliminated:
		return Lang.t("They need to know against whom.")
	if not Relations.can_attack(content, state, player, against):
		return Lang.t("You are friends.")
	if Pirates.spares(state, seat, against):
		return Lang.t("They were paid to leave them alone, and keep their word.")
	if Pirates.strength_of(content, state, against) > Pirates.strength_of(content, state, seat.id):
		return Lang.t("They do not take on anybody who is stronger than they are.")
	return "" if Pirates.can_raid(content, state, seat, against) else Lang.t("No place of theirs lies near the sea.")


func apply(content: ContentDB, state: GameState) -> Array[GameEvent]:
	var seat: PlayerState = Pirates.seat_of(content, state)
	var payer: PlayerState = state.players[player]
	var gold: Dictionary[String, int] = {"gold": price(content, state)}
	var told: Dictionary = {"player": player, "gold": gold["gold"]}
	match deal:
		SLAVES:
			told["count"] = Pirates.sell_to(content, state, seat, payer, count(content, state))
			return [GameEvent.make(GameEvent.SLAVES_BOUGHT, told)]
		TRIBUTE:
			seat.tributes[player] = state.turn + content.pirates.piracy.peace
			Relations.set_level(content, state, seat.id, player, Relations.NEUTRAL)
			told["until"] = seat.tributes[player]
		HIRE:
			seat.hired_by = player
			seat.hired_against = against
			seat.hired_until = state.turn + content.pirates.piracy.job
			told["against"] = against
			told["until"] = seat.hired_until
	Economy.pay(payer, gold)
	Economy.add(seat, gold)
	return [GameEvent.make(GameEvent.PIRATES_PAID if deal == TRIBUTE else GameEvent.PIRATES_HIRED, told)]


func _fields() -> Dictionary:
	return {"deal": deal, "against": against}


static func from_fields(data: Dictionary) -> PirateDealCommand:
	return PirateDealCommand.create(DictRead.get_int(data, "player"), DictRead.get_string(data, "deal"), DictRead.get_int(data, "against", -1))

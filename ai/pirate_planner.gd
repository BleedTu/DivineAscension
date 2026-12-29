class_name PiratePlanner
extends RefCounted
## How the AI player deals with the pirates ([Pirates]): once it has places they could raid it pays them to stay away, and with gold to spare it sends them
## against somebody it is at war with. For the tribute it saves once they have raided it.

## It asks itself this once in so many months, and so much gold must be left.
const EACH: int = 4
const KEPT: int = 150
## It saves for the tribute for so many months after a raid.
const SAVES: int = 24


## What it saves for the pirates.
static func saves_for(core: GameCore, player_id: int) -> Dictionary[String, int]:
	var seat: PlayerState = Pirates.seat_of(core.content, core.state)
	if seat == null or not seat.raided.has(player_id) or core.state.turn - seat.raided[player_id] > SAVES or Pirates.spares(core.state, seat, player_id):
		return {}
	return {"gold": Pirates.tribute_of(core.content, core.state, player_id)}


static func deal(core: GameCore, player_id: int) -> Array[GameEvent]:
	var state: GameState = core.state
	var seat: PlayerState = Pirates.seat_of(core.content, state)
	var saving: bool = not saves_for(core, player_id).is_empty()
	if seat == null or ((state.turn + player_id) % EACH != 0 and not saving) or state.turn < core.content.pirates.piracy.after:
		return []
	var gold: int = state.players[player_id].resources["gold"] if state.players[player_id].resources.has("gold") else 0
	var orders: Array[PirateDealCommand] = []
	if gold >= Pirates.tribute_of(core.content, state, player_id) + (0 if saving else KEPT) and not Pirates.spares(state, seat, player_id) \
			and Pirates.can_raid(core.content, state, seat, player_id):
		orders.append(PirateDealCommand.create(player_id, PirateDealCommand.TRIBUTE))
	elif not Pirates.at_work(state, seat):
		for other: PlayerState in state.players:
			if not other.npc and not other.eliminated and Relations.at_war(core.content, state, player_id, other.id) \
					and gold >= Pirates.hire_price(core.content, state, other.id) + KEPT:
				orders.append(PirateDealCommand.create(player_id, PirateDealCommand.HIRE, other.id))
	for order: PirateDealCommand in orders:
		if order.validate(core.content, state).ok:
			return core.submit(order).events
	return []

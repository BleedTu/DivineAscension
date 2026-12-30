class_name BattleEffects
extends RefCounted
## What can happen to a unit in battle besides damage: lasting effects from weapons now, and from spells later.
## Each effect has a power and lasts some rounds; [Battle] ticks them at the start of every round.
##
## - burning: takes power fire damage each round (3 rounds).
## - poisoned: takes power poison damage each round (4 rounds); more poison adds rounds.
## - chilled: power less strength and 1 less attack, and every hit on it does 1 more damage (3 rounds).
## - weakened: power less strength (4 rounds).
## - stunned: cannot move or strike; half a chance each round to shake it off (2 rounds at most).
## - asleep: cannot move or strike; wakes when hurt, or with a small chance each round (5 rounds at most).
## - held: cannot move (it still strikes what is next to it); breaks free with a strength roll (4 rounds).
## - afraid: a morale roll at once (harder with more power); failing it, the unit flees.
## - blinded: cannot shoot, and hits a quarter less often in melee (3 rounds).
## - disheartened: power less morale (6 rounds). Mental Fortitude keeps it away.
## - maddened: a chance of power percent each round to strike whoever is nearest, friend or foe, as the Unhinged do (2 rounds).
## - drowning: water in the lungs, power damage each round whatever the armour (4 rounds). Nothing to those who breathe water.
## - blessed, shielded, hasted: power more attack and defence, armour, or battle movement (for spells).
## Units that are stunned or asleep are easier to hit; held ones a little.
##
## Resisting: stun and hold are resisted with strength, sleep and fear with magic resistance, by rolling a d20
## at or under the stat. Burning and poison do not take hold on units fully resistant to fire or poison, and
## nothing frightens the fearless.

const BURNING: String = "burning"
const POISONED: String = "poisoned"
const CHILLED: String = "chilled"
const WEAKENED: String = "weakened"
const STUNNED: String = "stunned"
const ASLEEP: String = "asleep"
const HELD: String = "held"
const AFRAID: String = "afraid"
const BLESSED: String = "blessed"
const SHIELDED: String = "shielded"
const HASTED: String = "hasted"
const BLINDED: String = "blinded"
const DISHEARTENED: String = "disheartened"
const MADDENED: String = "maddened"
const DROWNING: String = "drowning"
const KINDS: PackedStringArray = ["burning", "poisoned", "chilled", "weakened", "stunned", "asleep", "held", "afraid",
	"blessed", "shielded", "hasted", "blinded", "disheartened", "maddened", "drowning"]
## Rounds each lasts when the weapon names none.
const DEFAULT_ROUNDS: Dictionary[String, int] = {"burning": 3, "poisoned": 4, "chilled": 3, "weakened": 4, "stunned": 2,
	"asleep": 5, "held": 4, "afraid": 1, "blessed": 5, "shielded": 5, "hasted": 5, "blinded": 3, "disheartened": 6, "maddened": 2, "drowning": 4}
## The damage type of effects that hurt every round.
const DAMAGE_TYPE: Dictionary[String, String] = {"burning": "fire", "poisoned": "poison"}
## The stat a unit resists each with ("magic" or "strength").
const RESISTED_BY: Dictionary[String, String] = {"stunned": "strength", "held": "strength", "asleep": "magic",
	"afraid": "magic"}
## Chance (percent) each round to shake off stun and sleep.
const SHAKE_OFF: Dictionary[String, int] = {"stunned": 50, "asleep": 10}
## Extra chance to hit a unit that cannot dodge.
const HELPLESS_HIT: float = 0.25
const HELD_HIT: float = 0.1
## How much less often the blinded hit.
const BLIND_MISS: float = 0.25

## One effect on one unit.
class Status:
	var kind: String = ""
	var power: int = 1
	var rounds: int = 1
	## Unit id of who caused it (for the battle report).
	var source: int = 0


## Puts effect [param kind] on [param fighter] unless it resists or is immune. Returns "applied", "resisted",
## "immune" or "routed" (afraid and failed its morale roll; the caller makes it flee).
static func apply(fighter: Battle.Fighter, kind: String, power: int, rounds: int, source: int, rng: GameRng) -> String:
	if not fighter.on_field() or immune(fighter, kind):
		return "immune"
	if DAMAGE_TYPE.has(kind) and fighter.resist(DAMAGE_TYPE[kind]) >= DamageTypes.MAX_RESIST:
		return "immune"
	if kind == AFRAID and (fighter.def.morale >= UnitDef.FEARLESS or fighter.routed):
		return "immune"
	if RESISTED_BY.has(kind):
		var stat: int = fighter.def.magic_resistance if RESISTED_BY[kind] == "magic" else strength_of(fighter)
		if rng.range_int(1, 20) <= stat:
			return "resisted"
	if kind == AFRAID:
		return "routed" if rng.range_int(1, 20) > fighter.morale() + 6 - power * 2 else "resisted"
	var lasting: int = rounds if rounds > 0 else DEFAULT_ROUNDS[kind]
	if fighter.statuses.has(kind):
		var status: Status = fighter.statuses[kind]
		status.power = maxi(status.power, power)
		status.rounds = status.rounds + lasting if kind == POISONED else maxi(status.rounds, lasting)
		return "applied"
	var fresh: Status = Status.new()
	fresh.kind = kind
	fresh.power = power
	fresh.rounds = lasting
	fresh.source = source
	fighter.statuses[kind] = fresh
	return "applied"


## Whether [param kind], one of the effects of the Void, can do nothing to [param fighter].
static func immune(fighter: Battle.Fighter, kind: String) -> bool:
	match kind:
		ASLEEP:
			return fighter.def.tags.has("undead")
		DISHEARTENED:
			return fighter.def.morale >= UnitDef.FEARLESS or fighter.def.has_rule(TraitDef.UNSHAKEN) or fighter.def.has_rule(TraitDef.MENTAL_FORTITUDE)
		MADDENED:
			return fighter.commanded or Madness.immune(fighter.def)
		DROWNING:
			return fighter.def.has_rule(TraitDef.AMPHIBIAN) or fighter.def.has_rule(TraitDef.MARINE) or fighter.def.has_rule(TraitDef.WATER_BREATHING)
	return false


## Effects that hurt each round: [kind, damage] pairs for [param fighter] this round (after resistance).
static func round_damage(fighter: Battle.Fighter) -> Array[Array]:
	var hurts: Array[Array] = []
	for kind: String in [BURNING, POISONED]:
		if fighter.statuses.has(kind):
			var status: Status = fighter.statuses[kind]
			hurts.append([kind, DamageTypes.resisted(status.power, fighter.resist(DAMAGE_TYPE[kind]))])
	if fighter.statuses.has(DROWNING):
		hurts.append([DROWNING, _power(fighter, DROWNING)])
	return hurts


## Counts down [param fighter]'s effects at the end of their round and rolls to shake off stun, sleep and
## holds. Returns the kinds that ended.
static func wear_off(fighter: Battle.Fighter, rng: GameRng) -> PackedStringArray:
	var ended: PackedStringArray = PackedStringArray()
	for kind: String in KINDS:
		if not fighter.statuses.has(kind):
			continue
		var status: Status = fighter.statuses[kind]
		status.rounds -= 1
		var over: bool = status.rounds <= 0
		if SHAKE_OFF.has(kind) and rng.range_int(1, 100) <= SHAKE_OFF[kind]:
			over = true
		if kind == HELD and rng.range_int(1, 10) + strength_of(fighter) > status.power + 6:
			over = true
		if over:
			fighter.statuses.erase(kind)
			ended.append(kind)
	return ended


## Wakes a sleeper that was hurt. Returns whether it woke.
static func hurt(fighter: Battle.Fighter) -> bool:
	if fighter.statuses.has(ASLEEP):
		fighter.statuses.erase(ASLEEP)
		return true
	return false


static func can_act(fighter: Battle.Fighter) -> bool:
	return not fighter.statuses.has(STUNNED) and not fighter.statuses.has(ASLEEP)


static func can_move(fighter: Battle.Fighter) -> bool:
	return can_act(fighter) and not fighter.statuses.has(HELD)


static func attack_of(fighter: Battle.Fighter) -> int:
	return fighter.def.attack + _power(fighter, BLESSED) - (1 if fighter.statuses.has(CHILLED) else 0)


static func defense_of(fighter: Battle.Fighter) -> int:
	return fighter.def.defense + _power(fighter, BLESSED)


static func strength_of(fighter: Battle.Fighter) -> int:
	return maxi(fighter.def.strength - _power(fighter, CHILLED) - _power(fighter, WEAKENED), 0)


static func armor_of(fighter: Battle.Fighter) -> int:
	return fighter.def.armor + _power(fighter, SHIELDED)


static func battle_move_of(fighter: Battle.Fighter) -> int:
	return fighter.def.battle_move + _power(fighter, HASTED)


static func morale_lost(fighter: Battle.Fighter) -> int:
	return _power(fighter, DISHEARTENED)


## The chance in percent that [param fighter] strikes at whoever is nearest this round.
static func wildness(fighter: Battle.Fighter) -> int:
	return maxi(fighter.unhinged, _power(fighter, MADDENED))


## Extra chance for a strike on [param fighter] to hit.
static func hit_bonus(fighter: Battle.Fighter) -> float:
	if not can_act(fighter):
		return HELPLESS_HIT
	return HELD_HIT if fighter.statuses.has(HELD) else 0.0


## Extra damage every hit on [param fighter] does.
static func damage_taken_bonus(fighter: Battle.Fighter) -> int:
	return 1 if fighter.statuses.has(CHILLED) else 0


static func _power(fighter: Battle.Fighter, kind: String) -> int:
	if not fighter.statuses.has(kind):
		return 0
	var status: Status = fighter.statuses[kind]
	return status.power

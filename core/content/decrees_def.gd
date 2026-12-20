class_name DecreesDef
extends RefCounted
## How an NPC overlord's ruler (the Kaiser) issues decrees to its subjects ([Decrees]): every [member every]
## months, while fewer than [member active] are open, a decree names a target at random. A subject who carries it
## out gains its [member reward] in favor; a decree that lapses unfulfilled costs every subject
## [member penalty] favor. Read from a faction's "decrees" block; placeholders throughout.

const CONQUER: String = "conquer"
const DESTROY: String = "destroy"
const PEACE: String = "peace"
const KINDS: PackedStringArray = [CONQUER, DESTROY, PEACE]

var every: int = 6
## Months a decree stands before it lapses.
var months: int = 12
var active: int = 2
## Favor each kind brings: conquer a site, destroy an army, keep the peace with a faction (the "befriend" of the
## design, until diplomacy can do more).
var reward: Dictionary[String, int] = {CONQUER: 60, DESTROY: 40, PEACE: 25}
var penalty: int = 15
## Favor lost at once by a subject who attacks a faction it was told to keep the peace with.
var breach: int = 40


static func from_dict(data: Dictionary, faction_id: String, errors: PackedStringArray) -> DecreesDef:
	var def: DecreesDef = DecreesDef.new()
	def.every = maxi(DictRead.get_int(data, "every", def.every), 1)
	def.months = maxi(DictRead.get_int(data, "months", def.months), 1)
	def.active = maxi(DictRead.get_int(data, "active", def.active), 1)
	def.penalty = maxi(DictRead.get_int(data, "penalty", def.penalty), 0)
	def.breach = maxi(DictRead.get_int(data, "breach", def.breach), 0)
	if data.has("reward"):
		var rewards: Dictionary = DictRead.get_dict(data, "reward")
		def.reward = {}
		for key: Variant in rewards:
			var kind: String = str(key)
			if not KINDS.has(kind):
				errors.append("faction '%s': unknown decree kind '%s' (known: %s)" % [faction_id, kind, ", ".join(KINDS)])
			else:
				def.reward[kind] = DictRead.get_int(rewards, kind)
	return def

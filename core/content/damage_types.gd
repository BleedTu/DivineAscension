class_name DamageTypes
extends RefCounted
## The kinds of damage weapons (and later spells) deal. Units resist them in percent (data/units.json
## "resist": {"fire": 50}); a negative resistance is a weakness (-100 doubles the damage). Slashing, piercing
## and blunt are physical; the rest are elemental or magical. Radiant and shadow belong to the light and the
## dark (placeholders until the lore is written).

const SLASHING: String = "slashing"
const PIERCING: String = "piercing"
const BLUNT: String = "blunt"
const FIRE: String = "fire"
const COLD: String = "cold"
const SHOCK: String = "shock"
const POISON: String = "poison"
const RADIANT: String = "radiant"
const SHADOW: String = "shadow"
const ALL: PackedStringArray = ["slashing", "piercing", "blunt", "fire", "cold", "shock", "poison", "radiant", "shadow"]
const PHYSICAL: PackedStringArray = ["slashing", "piercing", "blunt"]
## Resistances are kept between these (100 = immune, -100 = double damage).
const MIN_RESIST: int = -100
const MAX_RESIST: int = 100


static func name_of(type_id: String) -> String:
	return Lang.t(type_id.capitalize())


## [param damage] after a resistance of [param resist] percent (rounded down; a weakness adds).
static func resisted(damage: int, resist: int) -> int:
	return maxi(floori(damage * (100 - clampi(resist, MIN_RESIST, MAX_RESIST)) / 100.0), 0)

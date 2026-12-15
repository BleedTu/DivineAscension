class_name SecretDef
extends RefCounted
## Knowledge a player learns in play, from data/secrets.json: by beating a unit that holds it (a unit's "secret"
## in data/units.json). A secret can open hidden rituals (a ritual's "secret") and hidden worlds (a world's
## "hidden_until").

var id: String = ""
var name: String = ""
## Told to the player who learns it.
var text: String = ""


static func from_dict(data: Dictionary, errors: PackedStringArray) -> SecretDef:
	var def: SecretDef = SecretDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.text = DictRead.get_string(data, "text")
	if def.id.is_empty():
		errors.append("secret entry without an id")
	return def

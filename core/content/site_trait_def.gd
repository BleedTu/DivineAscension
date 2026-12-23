class_name SiteTraitDef
extends RefCounted
## One trait a site can have, from data/site_traits.json: a name, what it means, a picture, and what it does.

var id: String = ""
var name: String = ""
var description: String = ""
## The picture's name in the interface's icons; the id unless the data says otherwise.
var icon: String = ""
## Independents of this kind (data/bands.json) gather here over time: the site is a camp of theirs ([Independents]).
var band: String = ""


static func from_dict(data: Dictionary, errors: PackedStringArray) -> SiteTraitDef:
	var def: SiteTraitDef = SiteTraitDef.new()
	def.id = DictRead.get_string(data, "id")
	def.name = DictRead.get_string(data, "name", def.id)
	def.description = DictRead.get_string(data, "description")
	def.icon = DictRead.get_string(data, "icon", def.id)
	def.band = DictRead.get_string(data, "band")
	if def.id.is_empty():
		errors.append("site trait entry without an id")
	return def

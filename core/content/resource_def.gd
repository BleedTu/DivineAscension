class_name ResourceDef
extends RefCounted
## One resource from data/resources.json: what players stockpile and pay with. Its name is its id in words
## ([method Economy.resource_name]).

var id: String = ""
## Every faction has it from the start; otherwise it belongs to the factions that start with it or gather it.
var shared: bool = true
## What one is worth to the AI beside one gold when it picks sites to take.
var value: float = 1.0
## What it is for, for tooltips.
var description: String = ""


static func from_dict(data: Dictionary, errors: PackedStringArray) -> ResourceDef:
	var def: ResourceDef = ResourceDef.new()
	def.id = DictRead.get_string(data, "id")
	def.shared = DictRead.get_bool(data, "shared", true)
	def.value = DictRead.get_float(data, "value", 1.0)
	def.description = DictRead.get_string(data, "description")
	if def.id.is_empty():
		errors.append("a resource has no id")
	return def

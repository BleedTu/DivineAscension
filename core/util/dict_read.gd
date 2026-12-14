class_name DictRead
extends RefCounted
## Typed reads from JSON-like dictionaries (content files, saves), with fallbacks for missing or wrong values.
##
## Responsible for: turning untrusted Variant values into typed values without crashing. JSON stores every
## number as float, so integers are read back with rounding.
## Must never: throw or push errors on bad data. It returns the fallback; callers decide what is an error.


## Parses JSON text quietly: returns the value, or null when the text is not valid JSON.
## Unlike [method JSON.parse_string], bad input logs no engine error (damaged saves are expected, not bugs).
static func parse_json(text: String) -> Variant:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


## Returns the String at [param key], or [param fallback] when missing or not a String.
static func get_string(data: Dictionary, key: String, fallback: String = "") -> String:
	var value: Variant = data.get(key)
	if value is String:
		var text: String = value
		return text
	return fallback


## Returns the bool at [param key], or [param fallback] when missing or not a bool.
static func get_bool(data: Dictionary, key: String, fallback: bool = false) -> bool:
	var value: Variant = data.get(key)
	if value is bool:
		var flag: bool = value
		return flag
	return fallback


## Returns the integer at [param key] (int, or float rounded to the nearest int), or [param fallback].
static func get_int(data: Dictionary, key: String, fallback: int = 0) -> int:
	var value: Variant = data.get(key)
	if value is int:
		var whole: int = value
		return whole
	if value is float:
		var number: float = value
		return roundi(number)
	return fallback


## Returns the number at [param key] as float, or [param fallback].
static func get_float(data: Dictionary, key: String, fallback: float = 0.0) -> float:
	var value: Variant = data.get(key)
	if value is float:
		var number: float = value
		return number
	if value is int:
		var whole: int = value
		return float(whole)
	return fallback


## Returns [param value] as float when it is a number, otherwise [param fallback].
static func to_float(value: Variant, fallback: float = 0.0) -> float:
	if value is float:
		var number: float = value
		return number
	if value is int:
		var whole: int = value
		return float(whole)
	return fallback


## Returns [param value] as Vector2 when it is a two-number array like [code][x, y][/code], otherwise [param fallback].
static func to_vector2(value: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if not value is Array:
		return fallback
	var pair: Array = value
	if pair.size() != 2 or not (pair[0] is float or pair[0] is int) or not (pair[1] is float or pair[1] is int):
		return fallback
	return Vector2(to_float(pair[0]), to_float(pair[1]))


## Returns the Dictionary at [param key], or an empty one.
static func get_dict(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	if value is Dictionary:
		var dict: Dictionary = value
		return dict
	return {}


## Returns the Array at [param key], or an empty one.
static func get_array(data: Dictionary, key: String) -> Array:
	var value: Variant = data.get(key)
	if value is Array:
		var list: Array = value
		return list
	return []


## Returns the Strings in the Array (or PackedStringArray) at [param key]; non-String items are skipped.
static func get_string_array(data: Dictionary, key: String) -> PackedStringArray:
	var value: Variant = data.get(key)
	if value is PackedStringArray:
		var packed: PackedStringArray = value
		return packed.duplicate()
	var result: PackedStringArray = PackedStringArray()
	for item: Variant in get_array(data, key):
		if item is String:
			var text: String = item
			result.append(text)
	return result


## Returns the Dictionary at [param key] as String -> float; entries with non-number values are skipped.
static func get_float_dict(data: Dictionary, key: String) -> Dictionary[String, float]:
	return to_float_dict(get_dict(data, key))


## Returns [param source] as String -> float; entries with non-String keys or non-number values are skipped.
static func to_float_dict(source: Dictionary) -> Dictionary[String, float]:
	var result: Dictionary[String, float] = {}
	for item_key: Variant in source.keys():
		if item_key is String:
			var name: String = item_key
			var value: Variant = source[item_key]
			if value is float or value is int:
				result[name] = get_float(source, name)
	return result


## Returns every Dictionary item of the Array at [param key]; other items are skipped.
static func get_dict_array(data: Dictionary, key: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Variant in get_array(data, key):
		if item is Dictionary:
			var dict: Dictionary = item
			result.append(dict)
	return result

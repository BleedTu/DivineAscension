class_name PlaceholderArt
extends RefCounted
## Finds the art for a piece of content by its id, so final art can be dropped in without code changes.
##
## Looks for res://assets/<kind>/<id>.png (kinds: "terrain", "units"). When there is no file yet, returns
## null and the caller draws a placeholder (a coloured tile, a lettered token).

static var _cache: Dictionary[String, Texture2D] = {}
static var _missing: Dictionary[String, bool] = {}


## The texture for [param id] of [param kind], or null when no art exists yet.
static func texture(kind: String, id: String) -> Texture2D:
	var path: String = "res://assets/%s/%s.png" % [kind, id]
	if _cache.has(path):
		return _cache[path]
	if _missing.has(path):
		return null
	if ResourceLoader.exists(path):
		var loaded: Texture2D = load(path) as Texture2D
		if loaded != null:
			_cache[path] = loaded
			return loaded
	_missing[path] = true
	return null

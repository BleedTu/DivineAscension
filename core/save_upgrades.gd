class_name SaveUpgrades
extends RefCounted
## Brings a save from an older version of the game up to date, one version at a time, before it is read
## ([method GameCore.from_save_dict]). Each version's step changes only what that version changed, so a save of
## any age goes through every step after its own.
##
## Version 1: every save made before saves were counted (they carry "format": 1 and no "version").
##
## When the save layout changes (a field renamed, a value written differently, a content id renamed):
## 1. raise [constant CURRENT];
## 2. write the step that turns a save of the version before into this one ([code]_to_<version>[/code]) and add
##    it to [method _step];
## 3. keep an old save in tests/saves/ and a test that it loads (tests/unit/core/test_save_upgrades.gd).
## Reading code ([code]from_dict[/code]) then reads only the current layout.

## The version saves are written in.
const CURRENT: int = 5


## The version of [param data] (a save); 0 when it is no save this game ever wrote.
static func version_of(data: Dictionary) -> int:
	if data.has("version"):
		return DictRead.get_int(data, "version")
	return 1 if DictRead.get_int(data, "format") == 1 else 0


## Whether [param data] can be brought up to date: a save of this version or an older one.
static func can_upgrade(data: Dictionary) -> bool:
	var version: int = version_of(data)
	return version >= 1 and version <= CURRENT


## [param data] brought up to [constant CURRENT] (a copy; the original is left as it was). Check
## [method can_upgrade] first.
static func upgrade(data: Dictionary) -> Dictionary:
	var save: Dictionary = data.duplicate(true)
	var version: int = version_of(save)
	if version == CURRENT:
		return save
	save.erase("format")
	while version < CURRENT:
		version += 1
		_step(version, save)
	save["version"] = CURRENT
	return save


## Turns [param save] from the version before [param version] into [param version].
static func _step(version: int, save: Dictionary) -> void:
	match version:
		2:
			_to_2(save)
		3:
			_to_3(save)
		4:
			_to_4(save)
		5:
			# Units of a kind in a row are one entry with their number ("n"); an entry without one, as before, is a single unit.
			pass


## 2: battle orders are named ("auto", "advance", "hit_and_run", "hold") instead of numbered (0 advance, 1 hold),
## and an army's target army gave way to the kind of enemy it prefers (no focus).
static func _to_2(save: Dictionary) -> void:
	for army: Dictionary in DictRead.get_dict_array(DictRead.get_dict(save, "state"), "armies"):
		if army.has("battle_order") and not army["battle_order"] is String:
			army["battle_order"] = _named_order(army["battle_order"])
		army.erase("battle_target")
	for command: Dictionary in DictRead.get_dict_array(save, "commands"):
		if DictRead.get_string(command, "type") != SetBattleOrderCommand.TYPE or command.has("focus"):
			continue
		command["order"] = _named_order(command["order"] if command.has("order") else 0)
		command.erase("target")
		command["focus"] = ""


## 3: radiance and divinity are gone (five radiance became a white gem, as the rituals' prices did), and every
## player has food, wood, stone and gems.
static func _to_3(save: Dictionary) -> void:
	for player: Dictionary in DictRead.get_dict_array(DictRead.get_dict(save, "state"), "players"):
		var stock: Dictionary = DictRead.get_dict(player, "resources")
		for resource_id: String in ["food", "wood", "stone", "iron", "red_gems", "green_gems", "blue_gems", "white_gems"]:
			if not stock.has(resource_id):
				stock[resource_id] = 0
		stock["white_gems"] = DictRead.get_int(stock, "white_gems") + floori(DictRead.get_int(stock, "radiance") / 5.0)
		stock.erase("radiance")
		stock.erase("divinity")
		player["resources"] = stock


## 4: umbra is gone (five became a blue gem, as the rituals' prices did).
static func _to_4(save: Dictionary) -> void:
	for player: Dictionary in DictRead.get_dict_array(DictRead.get_dict(save, "state"), "players"):
		var stock: Dictionary = DictRead.get_dict(player, "resources")
		if stock.has("umbra"):
			stock["blue_gems"] = DictRead.get_int(stock, "blue_gems") + floori(DictRead.get_int(stock, "umbra") / 5.0)
			stock.erase("umbra")
		player["resources"] = stock


static func _named_order(number: Variant) -> String:
	var value: int = roundi(DictRead.to_float(number))
	return ArmyState.ORDER_HOLD if value == 1 else ArmyState.ORDER_ADVANCE

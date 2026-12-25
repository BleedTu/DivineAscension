class_name BattleStats
extends ModalPanel
## The statistics of one battle (a [constant GameEvent.BATTLE] event's data): for the attackers and the
## defenders, each kind of unit with how many fought, how many enemies they killed and how many of them fell.
## Commanders come first, in blue. Then who won, the spoils of war, and buttons to watch the battle or go to
## where it was fought.

signal view_requested(battle: Dictionary)
signal goto_requested(pos: WorldPos)

const COMMANDER_COLOR: Color = Color(0.55, 0.72, 1.0)
const TOTAL_COLOR: Color = Color(0.95, 0.7, 0.55)


## One line of the table: the units of one kind on one side.
class Row:
	var def_id: String = ""
	var commander: bool = false
	var count: int = 0
	var kills: int = 0
	var fallen: int = 0


var _battle: Dictionary = {}


## The rows for [param side] ([constant Battle.ATTACKER] or [constant Battle.DEFENDER]) of [param battle]:
## commanders first, then the other kinds in the order they were deployed.
static func tally(battle: Dictionary, side: int) -> Array[Row]:
	var leaders: Dictionary[int, bool] = {}
	for value: Variant in DictRead.get_array(battle, "leaders"):
		leaders[roundi(DictRead.to_float(value, -1.0))] = true
	var dead: Dictionary[int, bool] = {}
	for value: Variant in DictRead.get_array(battle, "dead"):
		dead[roundi(DictRead.to_float(value, -1.0))] = true
	var rows: Array[Row] = []
	var by_key: Dictionary[String, Row] = {}
	var row_of_unit: Dictionary[int, Row] = {}
	for unit: Dictionary in DictRead.get_dict_array(battle, "units"):
		if DictRead.get_int(unit, "side") != side:
			continue
		var uid: int = DictRead.get_int(unit, "uid")
		var def_id: String = DictRead.get_string(unit, "def")
		var key: String = "%s|%s" % [def_id, leaders.has(uid)]
		if not by_key.has(key):
			var row: Row = Row.new()
			row.def_id = def_id
			row.commander = leaders.has(uid)
			by_key[key] = row
			rows.append(row)
		by_key[key].count += 1
		if dead.has(uid):
			by_key[key].fallen += 1
		row_of_unit[uid] = by_key[key]
	# Kills by blows and by lasting effects (burning, poison) count for whoever struck; friends killed by area
	# attacks do not.
	for action: Dictionary in DictRead.get_dict_array(battle, "actions"):
		var kind: String = DictRead.get_string(action, "kind")
		if kind == "hatch" and row_of_unit.has(DictRead.get_int(action, "actor")):
			# What her young kill is hers.
			row_of_unit[DictRead.get_int(DictRead.get_dict(action, "unit"), "uid")] = row_of_unit[DictRead.get_int(action, "actor")]
		if (kind == "strike" or kind == "tick" or kind == "thorns") and DictRead.get_bool(action, "killed"):
			var actor: int = DictRead.get_int(action, "actor")
			var victim: int = DictRead.get_int(action, "target" if kind == "strike" else "unit")
			if row_of_unit.has(actor) and not row_of_unit.has(victim):
				row_of_unit[actor].kills += 1
	var commanders: Array[Row] = []
	var others: Array[Row] = []
	for row: Row in rows:
		if row.commander:
			commanders.append(row)
		else:
			others.append(row)
	return commanders + others


## Where [param battle] was fought, for messages: the site there, or the terrain, and the world.
static func place_name(battle: Dictionary) -> String:
	var pos: WorldPos = WorldPos.from_dict(DictRead.get_dict(battle, "pos"))
	var place: String = "(%d, %d)" % [pos.cell.x, pos.cell.y]
	if Game.core != null and pos.world >= 0 and pos.world < Game.core.state.worlds.size():
		var site: SiteState = Game.core.state.site_at(pos)
		var site_def: SiteDef = Game.content.get_site(site.def_id) if site != null else null
		if site_def != null:
			place = Lang.t("the %s") % site_def.name if site.name.is_empty() else site.name
		else:
			var terrain: TerrainDef = Game.content.get_terrain(Game.core.state.worlds[pos.world].terrain_at(pos.cell))
			if terrain != null:
				place = Lang.t("the %s at (%d, %d)") % [terrain.name.to_lower(), pos.cell.x, pos.cell.y]
	return Lang.t("%s in %s") % [place, MapView.world_name(pos.world)]


## Name of the owner of [param side] in [param battle].
static func side_name(battle: Dictionary, side: int) -> String:
	var owners: Array = DictRead.get_array(battle, "owners")
	var owner_id: int = roundi(DictRead.to_float(owners[side], -1.0)) if owners.size() > side else -1
	if owner_id == GameState.NEUTRAL:
		return Lang.t("Independents")
	if Game.core == null or owner_id < 0 or owner_id >= Game.core.state.players.size():
		return Lang.t("Nobody")
	return Game.core.state.players[owner_id].name


## One line on how [param battle] went, as seen by player [param viewer].
static func outcome(battle: Dictionary, viewer: int) -> String:
	var winner: int = DictRead.get_int(battle, "winner", Battle.DEFENDER)
	var owners: Array = DictRead.get_array(battle, "owners")
	var mine: int = -1
	for side: int in owners.size():
		if roundi(DictRead.to_float(owners[side], -99.0)) == viewer:
			mine = side
	if mine >= 0:
		if mine == Battle.ATTACKER:
			return Lang.t("Your attack won.") if winner == Battle.ATTACKER else Lang.t("Your attack was beaten back.")
		return Lang.t("You held.") if winner == Battle.DEFENDER else Lang.t("You were beaten.")
	return Lang.t("%s won.") % side_name(battle, winner)


func open(battle: Dictionary) -> void:
	_battle = battle
	clear_body()
	set_title(Lang.t("Battle Statistics"))
	var where: Label = Label.new()
	var place: String = place_name(battle)
	where.text = "%s, %s  -  %s" % [place.left(1).to_upper() + place.substr(1), _round_text(battle),
		outcome(battle, Game.core.state.current().id)]
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(where)
	for side: int in [Battle.ATTACKER, Battle.DEFENDER]:
		var won: bool = DictRead.get_int(battle, "winner", Battle.DEFENDER) == side
		var title: String = "%s: %s%s" % [Lang.t("Attackers") if side == Battle.ATTACKER else Lang.t("Defenders"), side_name(battle, side),
			Lang.t("  (won)") if won else ""]
		body.add_child(ModalPanel.header(title, MapView.owner_color(_owner_of(battle, side)).lightened(0.3)))
		body.add_child(_table(tally(battle, side)))
	var spoils: PackedStringArray = PackedStringArray()
	for value: Variant in DictRead.get_array(battle, "spoils"):
		var item: ItemDef = Game.content.get_item(str(value))
		spoils.append(item.name if item != null else str(value))
	if not spoils.is_empty():
		var list: Label = Label.new()
		list.text = ", ".join(spoils)
		list.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.custom_minimum_size = Vector2(560, 0)
		list.visible = false
		var toggle: Button = ModalPanel.button(Lang.t("Show spoils of war (%d)") % spoils.size(), func() -> void: list.visible = not list.visible)
		toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
		toggle.flat = true
		body.add_child(toggle)
		body.add_child(list)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	buttons.add_child(ModalPanel.button(Lang.t("View battle"), func() -> void: view_requested.emit(_battle)))
	buttons.add_child(ModalPanel.button(Lang.t("Go to"), func() -> void:
		close()
		goto_requested.emit(WorldPos.from_dict(DictRead.get_dict(_battle, "pos")))))
	buttons.add_child(ModalPanel.button(Lang.t("Ok"), close))
	body.add_child(buttons)
	visible = true


static func _owner_of(battle: Dictionary, side: int) -> int:
	var owners: Array = DictRead.get_array(battle, "owners")
	return roundi(DictRead.to_float(owners[side], -1.0)) if owners.size() > side else -1


static func _round_text(battle: Dictionary) -> String:
	var rounds: int = DictRead.get_int(battle, "rounds")
	return Lang.n("%d round", "%d rounds", rounds) % rounds


func _table(rows: Array[Row]) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 2)
	var total: Row = Row.new()
	for row: Row in rows:
		total.count += row.count
		total.kills += row.kills
		total.fallen += row.fallen
		var def: UnitDef = Game.content.get_unit(row.def_id)
		_add_row(grid, PlaceholderArt.picture("units", row.def_id), def.name if def != null else row.def_id, row,
			COMMANDER_COLOR if row.commander else Color(0.9, 0.88, 0.82))
	_add_row(grid, null, Lang.t("Total"), total, TOTAL_COLOR)
	return grid


func _add_row(grid: GridContainer, art: Texture2D, label: String, row: Row, color: Color) -> void:
	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = Vector2(28, 28)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	icon.texture = art
	grid.add_child(icon)
	var name_label: Label = Label.new()
	name_label.text = label
	name_label.custom_minimum_size = Vector2(220, 0)
	name_label.add_theme_color_override("font_color", color)
	grid.add_child(name_label)
	grid.add_child(_number(-1, row.count, color))
	grid.add_child(_number(MiniIcon.Kind.SWORDS, row.kills, color))
	grid.add_child(_number(MiniIcon.Kind.GRAVE, row.fallen, color))


## A number with its icon in front; blank when it is 0 (except the unit count).
func _number(icon: int, value: int, color: Color) -> HBoxContainer:
	var cell: HBoxContainer = HBoxContainer.new()
	cell.custom_minimum_size = Vector2(64, 0)
	if icon >= 0 and value == 0:
		return cell
	if icon >= 0:
		cell.add_child(MiniIcon.make(icon as MiniIcon.Kind, 18.0))
	var number: Label = Label.new()
	number.text = str(value)
	number.add_theme_color_override("font_color", color)
	cell.add_child(number)
	return cell

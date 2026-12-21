class_name TroopSummary
extends PanelContainer
## The army looked at in the troop view, in numbers: "Dawn Herald commanding 9 units", then each kind of unit
## with how many there are, most first; its movement, command points, an ordered attack, wounds and items. Shown
## only while the troop view shows troops (not during a battle), under the battle line panel.

const FONT: int = 14

var _lines: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = FormationPanel.BACKGROUND
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 1)
	add_child(_lines)
	visible = false


## Shows [param army] at [param at] (its top left corner), within [param width] when that is more than its own.
func show_for(army: ArmyState, at: Vector2, width: float = 0.0) -> void:
	for child: Node in _lines.get_children():
		_lines.remove_child(child)
		child.queue_free()
	if army == null:
		visible = false
		return
	var leader_state: UnitState = army.commander()
	var leader: UnitDef = Game.content.get_unit(leader_state.def_id) if leader_state != null else null
	var troops: int = army.units.size() - (0 if army.leaderless() else 1)
	var head: String = Lang.n("%s commanding %d unit", "%s commanding %d units", troops) % [leader.name if leader != null else "?", troops]
	if army.leaderless():
		head = Lang.n("Leaderless troops: %d unit", "Leaderless troops: %d units", troops) % troops
	_add(head, Color(0.95, 0.88, 0.62), FONT + 2)
	var counts: Dictionary[String, int] = {}
	for unit: UnitState in army.units:
		if unit == leader_state:
			continue
		counts[unit.def_id] = (counts[unit.def_id] if counts.has(unit.def_id) else 0) + 1
	var kinds: Array[String] = []
	kinds.assign(counts.keys())
	kinds.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	for def_id: String in kinds:
		var def: UnitDef = Game.content.get_unit(def_id)
		_add("%d  %s" % [counts[def_id], def.name if def != null else def_id], Color(0.9, 0.9, 0.88))
	_add(" ", Color.WHITE, 6)
	var facts: PackedStringArray = PackedStringArray()
	facts.append(Lang.t("Movement %d / %d") % [army.ap, army.max_ap(Game.content)])
	if Leadership.limited(army):
		facts.append(Lang.t("Leadership %d / %d") % [Leadership.used(Game.content, army), Leadership.of(Game.content, army)])
	facts.append(Lang.t("Strength %d") % roundi(ConquestBot.army_power(Game.content, army)))
	_add("   ".join(facts), Color(0.75, 0.75, 0.72), FONT - 1)
	if army.attack_target != null:
		_add(Lang.t("Attacks (%d, %d) when the month ends") % [army.attack_target.cell.x, army.attack_target.cell.y], Color(1.0, 0.72, 0.5), FONT - 1)
	var wounds: Dictionary[String, int] = Wounds.count(army, Game.content)
	for trait_id: String in wounds:
		var wound: TraitDef = Game.content.get_trait(trait_id)
		_add(Lang.t("Wounded: %d %s") % [wounds[trait_id], wound.name if wound != null else trait_id], Color(0.95, 0.6, 0.55), FONT - 1)
	for item: ItemState in army.items:
		var item_def: ItemDef = Game.content.get_item(item.def_id)
		var named: String = item_def.name if item_def != null else item.def_id
		_add(Lang.t("Item: %s (baggage)") % named if item.bearer == ItemState.BAGGAGE else Lang.t("Item: %s") % named, Color(0.8, 0.85, 1.0), FONT - 1)
	custom_minimum_size = Vector2(width, 0)
	visible = true
	reset_size()
	position = at


func _add(text: String, colour: Color, font_size: int = FONT) -> void:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.add_child(label)


func _process(_delta: float) -> void:
	var replay: BattleReplay = get_parent() as BattleReplay
	if visible and replay != null and not replay.is_showing_troops():
		visible = false

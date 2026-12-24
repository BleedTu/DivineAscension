extends GutTest
## The cards in the bar under your troops ([ArmyBar]): commanders with their soldiers, and troops without a commander apart from them.

var bar: ArmyBar
var hero: ArmyState


func before_each() -> void:
	Game.core = TestFixtures.arena(PackedStringArray(["ppp", "ppp"]), 1)
	hero = _army({"dawn_herald": 1, "dawn_spearman": 3})
	bar = ArmyBar.new()
	add_child_autofree(bar)


func after_each() -> void:
	Game.core = null


func _army(units: Dictionary[String, int]) -> ArmyState:
	return TestFixtures.add_army(Game.core, 0, Vector2i(1, 1), units)


func _band(units: Dictionary[String, int]) -> ArmyState:
	var band: ArmyState = _army(units)
	band.leader_id = 0
	return band


## The cards in the bar as "kind count", a commander's in capitals, "|" for a line between them.
func _shown(armies: Array[ArmyState], lead: ArmyState, troops: bool) -> String:
	bar.show_for(armies, false, false, lead.id, {}, false, troops, {})
	var found: PackedStringArray = PackedStringArray()
	for node: Node in bar._scroll.get_child(0).get_children():
		if node is VSeparator:
			found.append("|")
		for card: Node in node.find_children("*", "TroopCard", true, false):
			var one: TroopCard = card
			found.append("%s %d" % [one.def_id.to_upper() if one.whole else one.def_id, one.count])
	return ", ".join(found)


func test_troops_without_a_commander_are_soldiers_behind_a_line() -> void:
	var band: ArmyState = _band({"dawn_archer": 1, "militia": 2})
	assert_eq(_shown([band, hero], hero, true), "DAWN_HERALD 3, dawn_spearman 3, |, militia 2, dawn_archer 1", "all of them counted, none on top")
	assert_eq(_shown([band], band, true), "militia 2, dawn_archer 1", "alone: no commander and no line")
	assert_eq(bar._name_of(band), "Leaderless troops")


func test_a_click_on_them_in_position_mode_picks_that_band() -> void:
	var band: ArmyState = _band({"militia": 2})
	_shown([band, hero], hero, false)
	watch_signals(bar)
	var card: TroopCard = null
	for node: Node in bar.find_children("*", "TroopCard", true, false):
		card = node if (node as TroopCard).def_id == "militia" else card
	card.pressed.emit()
	assert_signal_emitted(bar, "units_picked")
	assert_signal_emitted_with_parameters(bar, "army_requested", [band.id])


func test_why_nobody_can_take_them_in() -> void:
	var band: ArmyState = _band({"militia": 2})
	assert_string_contains(TroopSwap.no_taker([band, hero]), "Click the card")
	assert_string_contains(TroopSwap.no_taker([band]), "nobody here")

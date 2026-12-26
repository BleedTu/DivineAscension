extends GutTest
## The army panel's button for going through a way to another world: shown only on such a tile, named after
## the world it leads to, and taking the army through (into battle with the guards at Skyreach Peak's summit).

var view: MapView
var hud: Hud


func before_each() -> void:
	view = MapView.new()
	add_child_autofree(view)
	hud = Hud.new()
	hud.map_view = view
	add_child_autofree(hud)
	hud.commander_panel.portal_requested.connect(view.go_through)
	Game.start_new_game(Game.default_setup(4242, "", 128))


func test_the_button_shows_on_a_portal_and_takes_the_army_through() -> void:
	var state: GameState = Game.core.state
	var army: ArmyState = state.armies_of(state.current().id)[0]
	hud.commander_panel.show_for(army.id)
	assert_false(hud.commander_panel.has_portal_now(), "no way out on the citadel")
	var peak: SiteState = null
	for site: SiteState in state.sites.values():
		if site.def_id == "skyreach_peak" and site.pos.world == 0:
			peak = site
	army.pos = peak.pos.duplicate_pos()
	hud.commander_panel.show_for(army.id)
	assert_true(hud.commander_panel.has_portal_now())
	assert_eq(hud.commander_panel._portal.text, "Enter Cloud Realm (placeholder) (E)")
	hud.commander_panel.portal_requested.emit(army.id)
	assert_not_null(army.attack_target, "the summit is guarded: the army attacks it")
	assert_true(army.attack_target.equals(peak.link), "on the far side")
	army.ap = 0
	hud.commander_panel.show_for(army.id)
	assert_false(hud.commander_panel.has_portal_now(), "not without movement left")

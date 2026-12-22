class_name RegionInfo
extends RefCounted
## What the player reads about regions and control ([RegionControl]): the lines under the tile's when the mouse is on
## it, and the news of a region entering another band.


## The line about the region at [param pos], and with [param why] a second one with what the control moves toward is
## made of; "" where there is none.
static func about(pos: WorldPos, why: bool) -> String:
	var state: GameState = Game.core.state
	var map: RegionMap = RegionControl.on(state, pos.world)
	if map == null:
		return ""
	var me: int = state.current().id
	var region: int = map.region_at(pos.cell)
	var control: int = map.control_of(me, region)
	var parts: RegionControl.Parts = RegionControl.goal(Game.content, state, me, pos.world, region, RegionControl.troops_on(state, pos.world))
	var mine: String = Lang.t("your control %d, %s: %d%% of its goods reach you") % [control, band_name(Game.content.regions.band_of(control).id),
		Game.content.regions.band_of(control).goods]
	if control == 0 and not parts.present:
		mine = Lang.t("you have no control here")
	elif parts.total() > control:
		mine += Lang.t(", rising to %d") % parts.total()
	elif parts.total() < control:
		mine += Lang.t(", falling to %d") % parts.total()
	var line: PackedStringArray = PackedStringArray([Game.content.regions.name_of(map.list[region].words), mine])
	for player: int in RegionControl.strongest(Game.content, state, me, pos.world, region):
		if player != me and line.size() < 5:
			line.append(Lang.t("%s: %d") % [state.players[player].name, map.control_of(player, region)])
	var told: String = "   |   ".join(line)
	if why and parts.present:
		told += "\n" + reasons(parts)
	return told


## What a goal is made of: "Sites +25, centre +15, home +30, near your home or a fort +25, troops +8".
static func reasons(parts: RegionControl.Parts) -> String:
	var told: PackedStringArray = PackedStringArray([Lang.t("Sites %+d") % parts.sites])
	if parts.centre > 0:
		told.append(Lang.t("centre %+d") % parts.centre)
	if parts.seat > 0:
		told.append(Lang.t("home or fort here %+d") % parts.seat)
	told.append((Lang.t("near your home or forts %+d") if parts.near >= 0 else Lang.t("far from your home and forts %+d")) % parts.near)
	if parts.troops > 0:
		told.append(Lang.t("troops %+d") % parts.troops)
	if parts.enemies > 0:
		told.append(Lang.t("enemy troops %+d") % -parts.enemies)
	return ", ".join(told)


static func band_name(band: String) -> String:
	match band:
		"wild":
			return Lang.t("wild")
		"contested":
			return Lang.t("contested")
		"held":
			return Lang.t("held")
		"core":
			return Lang.t("core")
	return band


## The news of a [constant GameEvent.CONTROL_CHANGED].
static func news(event: GameEvent) -> String:
	var map: RegionMap = Game.core.state.worlds[DictRead.get_int(event.data, "world")].regions
	var called: String = Game.content.regions.name_of(map.list[DictRead.get_int(event.data, "region")].words)
	var band: String = DictRead.get_string(event.data, "to")
	var goods: int = 0
	for known: RegionsDef.Band in Game.content.regions.bands:
		if known.id == band:
			goods = known.goods
	return (Lang.t("Your control of %s grows: it is %s now, %d%% of its goods reach you.") if DictRead.get_bool(event.data, "up")
		else Lang.t("Your control of %s slips: it is %s now, %d%% of its goods reach you.")) % [called, band_name(band), goods]

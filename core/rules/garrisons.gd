class_name Garrisons
extends RefCounted
## Sites that do nothing without soldiers ([member SiteDef.crew]), such as the Guard Tower: they give control
## ([RegionControl]), sight ([Sight]) and recruits ([RecruitCommand]) only while enough troops of their holder stand on their tile.
## An army leaves them there ([TransferUnitsCommand]); they are soldiers like all others, with wages and food, and defend the
## site.


## How many soldiers of its holder stand at [param site]: everyone in their armies there but builders and their crews.
static func at(content: ContentDB, state: GameState, site: SiteState) -> int:
	var count: int = 0
	if site.owner >= 0:
		for army: ArmyState in state.armies_at(site.pos):
			if army.owner == site.owner and not Builders.leads(content, army):
				count += army.units.size()
	return count


## How many of them stay when the armies there march on: those without a commander.
static func staying(state: GameState, site: SiteState) -> int:
	var count: int = 0
	for army: ArmyState in state.armies_at(site.pos):
		if army.owner == site.owner and army.leaderless():
			count += army.units.size()
	return count


## Whether [param site] is finished and has the soldiers it needs; always true for finished sites that need none.
static func mans(content: ContentDB, state: GameState, site: SiteState) -> bool:
	var def: SiteDef = content.get_site(site.def_id)
	if def == null or def.crew <= 0:
		return true
	return site.building == 0 and at(content, state, site) >= def.crew

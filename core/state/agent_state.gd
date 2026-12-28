class_name AgentState
extends RefCounted
## A cultist who hides in a town of others ([Infiltration], [member SiteState.agents]).

## Whose he is, and the army he was when he went in: he alone, with what he carries.
var player: int = -1
var army: ArmyState = null
## How much of the town is his, in tenths of a percent.
var hold: int = 0
## The town takes up arms when this month ends.
var rises: bool = false


static func create(whose: int, who: ArmyState) -> AgentState:
	var agent: AgentState = AgentState.new()
	agent.player = whose
	agent.army = who
	return agent


func to_dict() -> Dictionary:
	return {"player": player, "army": army.to_dict(), "hold": hold, "rises": rises}


static func from_dict(data: Dictionary) -> AgentState:
	var agent: AgentState = AgentState.create(DictRead.get_int(data, "player", -1), ArmyState.from_dict(DictRead.get_dict(data, "army")))
	agent.hold = clampi(DictRead.get_int(data, "hold"), 0, Infiltration.ALL)
	agent.rises = DictRead.get_bool(data, "rises", false)
	return agent

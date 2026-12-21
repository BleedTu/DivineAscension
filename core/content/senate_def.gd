class_name SenateDef
extends RefCounted
## The Senate of an NPC overlord ([Senate]): it meets every [member every] months at its sites [member at]. A
## subject whose leader (its faction's commander) stands on or next to one of them that month attends: favor for
## coming, a loss for missing; missing [member rank_after] meetings in a row costs a rank, [member title_after]
## the title. The attendees vote on one proposal, drawn when the meeting before ends; a coalition's head votes for
## its members; the ruler may veto what passed. Read from a faction's "senate" block; placeholders throughout.

const TAX_RELIEF: String = "tax_relief"
const LEVY: String = "levy"
const GRANT: String = "grant"
const KINDS: PackedStringArray = [TAX_RELIEF, LEVY, GRANT]

## What the Senate may pass, until the laws system: tax relief (every subject's tax [member amount] points lower
## for [member months] months), a levy ([member amount] gold from every subject into the treasury; one who cannot
## pay loses a tenth of it in favor) or a grant ([member amount] gold from the treasury to every attendee).
class Proposal:
	var id: String = ""
	var name: String = ""
	var kind: String = ""
	var amount: int = 0
	var months: int = 0

var every: int = 24
var at: PackedStringArray = PackedStringArray()
var attend_favor: int = 20
var miss_favor: int = 30
var rank_after: int = 2
var title_after: int = 3
## Percent chance an NPC subject misses a meeting.
var npc_miss: int = 10
## Percent chance the ruler vetoes what passed.
var veto: int = 10
## Months ahead the players are reminded of a meeting.
var warn: int = 3
var proposals: Array[Proposal] = []


static func from_dict(data: Dictionary, faction_id: String, errors: PackedStringArray) -> SenateDef:
	var def: SenateDef = SenateDef.new()
	def.every = maxi(DictRead.get_int(data, "every", def.every), 1)
	def.at = DictRead.get_string_array(data, "at")
	def.attend_favor = DictRead.get_int(data, "attend_favor", def.attend_favor)
	def.miss_favor = DictRead.get_int(data, "miss_favor", def.miss_favor)
	def.rank_after = maxi(DictRead.get_int(data, "rank_after", def.rank_after), 1)
	def.title_after = maxi(DictRead.get_int(data, "title_after", def.title_after), 1)
	def.npc_miss = clampi(DictRead.get_int(data, "npc_miss", def.npc_miss), 0, 100)
	def.veto = clampi(DictRead.get_int(data, "veto", def.veto), 0, 100)
	def.warn = maxi(DictRead.get_int(data, "warn", def.warn), 0)
	for entry: Dictionary in DictRead.get_dict_array(data, "proposals"):
		var made: Proposal = Proposal.new()
		made.id = DictRead.get_string(entry, "id")
		made.name = DictRead.get_string(entry, "name", made.id)
		made.kind = DictRead.get_string(entry, "kind")
		made.amount = maxi(DictRead.get_int(entry, "amount"), 0)
		made.months = maxi(DictRead.get_int(entry, "months"), 0)
		if not KINDS.has(made.kind):
			errors.append("faction '%s': senate proposal '%s' has unknown kind '%s' (known: %s)" % [faction_id, made.id,
				made.kind, ", ".join(KINDS)])
		def.proposals.append(made)
	if def.at.is_empty():
		errors.append("faction '%s': the senate meets nowhere (at)" % faction_id)
	return def


func proposal(proposal_id: String) -> Proposal:
	for entry: Proposal in proposals:
		if entry.id == proposal_id:
			return entry
	return null

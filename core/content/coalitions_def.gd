class_name CoalitionsDef
extends RefCounted
## The coalitions of an NPC overlord's subjects ([Coalitions]): their banners (a name and a color each, taken in
## turn by new coalitions), the tribute members pay their head and the share of their decree favor the head gets,
## and how many stand when a game starts. Read from a faction's "coalitions" block; placeholders throughout.

class Banner:
	var name: String = ""
	var color: Color = Color.WHITE

var banners: Array[Banner] = []
## Percent of a member's gold income paid to its head each month.
var tribute: int = 5
## Percent of the favor a member gains from decrees that its head gains too.
var favor_share: int = 5
## Coalitions formed among the NPC subjects at the start, and members each besides its head.
var start: int = 2
var start_members: int = 1
## Starting favor of the NPC subjects: coalition heads, members, the others.
var head_favor: int = 400
var member_favor: int = 180
var other_favor: int = 40


static func from_dict(data: Dictionary, faction_id: String, errors: PackedStringArray) -> CoalitionsDef:
	var def: CoalitionsDef = CoalitionsDef.new()
	def.tribute = clampi(DictRead.get_int(data, "tribute", def.tribute), 0, 100)
	def.favor_share = clampi(DictRead.get_int(data, "favor_share", def.favor_share), 0, 100)
	def.start = maxi(DictRead.get_int(data, "start", def.start), 0)
	def.start_members = maxi(DictRead.get_int(data, "start_members", def.start_members), 0)
	var favor: Dictionary = DictRead.get_dict(data, "favor")
	def.head_favor = DictRead.get_int(favor, "head", def.head_favor)
	def.member_favor = DictRead.get_int(favor, "member", def.member_favor)
	def.other_favor = DictRead.get_int(favor, "other", def.other_favor)
	for entry: Dictionary in DictRead.get_dict_array(data, "banners"):
		var banner: Banner = Banner.new()
		banner.name = DictRead.get_string(entry, "name")
		banner.color = Color.from_string(DictRead.get_string(entry, "color"), Color.WHITE)
		def.banners.append(banner)
	if def.banners.is_empty():
		errors.append("faction '%s': coalitions need at least one banner" % faction_id)
	return def

extends Resource
class_name SkillNodeData

##galaxy columns left to right
enum Faction { RELIGIOUS, RELIGIOUS_MILITANT, MILITANT, MILITANT_ECONOMIC, ECONOMIC }
const ROMAN: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export var faction: Faction = Faction.MILITANT
@export_range(1, 5, 1, "or_greater") var tier: int = 1
@export var cost: int = 1
##for perks bought more than once: the Core Shard cost of each rank, lowest first.
##Leave empty for a one-time perk, which costs Cost
@export var rank_costs: Array[int] = []
##for perks bought more than once: a name for each rank, lowest first, used once you own that rank (Golden Core
##becomes Copper Core, Silver Core...). Leave empty to number the ranks instead (Coffers II)
@export var rank_names: Array[String] = []
@export var prereqs: Array[SkillNodeData] = []

func is_bridge() -> bool:
	return faction == Faction.RELIGIOUS_MILITANT or faction == Faction.MILITANT_ECONOMIC

func is_kept_through_collapse() -> bool:
	#religious perks, and the bridges that are half Religious, survive every Collapse
	return faction == Faction.RELIGIOUS or faction == Faction.RELIGIOUS_MILITANT

func get_max_rank() -> int:
	return maxi(rank_costs.size(), 1)

func get_rank_cost(owned_ranks: int) -> int:
	#what the next rank costs, given how many are owned; one-time perks just cost Cost
	if rank_costs.is_empty():
		return cost
	return rank_costs[clampi(owned_ranks, 0, rank_costs.size() - 1)]

func get_rank_name(rank: int) -> String:
	#"Coffers II", or the rank's own name ("Silver Core"); one-time perks, and perks you don't own yet, just use
	#their name
	if get_max_rank() <= 1 or rank <= 0:
		return display_name
	if rank <= rank_names.size():
		return rank_names[rank - 1]
	return "%s %s" % [display_name, ROMAN[rank - 1] if rank <= ROMAN.size() else str(rank)]

func get_title(rank: int) -> String:
	#the name on its button: the rank's own name when it has one, else just the perk's name (the button shows the
	#rank count beside it)
	if rank > 0 and rank <= rank_names.size():
		return rank_names[rank - 1]
	return display_name

func needs(required: SkillNodeData) -> bool:
	#true if `required` is anywhere below this perk in the tree
	for prereq: SkillNodeData in prereqs:
		if prereq.id == required.id or prereq.needs(required):
			return true
	return false

static func warn_extra_prereqs(skills: Array[SkillNodeData]) -> void:
	#every prereq draws a line in the galaxy tree, so a perk only lists what another of its prereqs doesn't already need
	for skill in skills:
		for required: SkillNodeData in skill.prereqs:
			for other: SkillNodeData in skill.prereqs:
				if other.id != required.id and other.needs(required):
					push_warning("%s doesn't need to list %s: %s already requires it" % [skill.id, required.id, other.id])

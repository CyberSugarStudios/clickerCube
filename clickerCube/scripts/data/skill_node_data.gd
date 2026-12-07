extends Resource
class_name SkillNodeData

##galaxy columns left to right
enum Faction { RELIGIOUS, RELIGIOUS_MILITANT, MILITANT, MILITANT_ECONOMIC, ECONOMIC }

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
@export var faction: Faction = Faction.MILITANT
@export_range(1, 5, 1, "or_greater") var tier: int = 1
@export var cost: int = 1
@export var prereqs: Array[SkillNodeData] = []

func is_bridge() -> bool:
	return faction == Faction.RELIGIOUS_MILITANT or faction == Faction.MILITANT_ECONOMIC

func is_kept_through_collapse() -> bool:
	#religious perks, and the bridges that are half Religious, survive every Collapse
	return faction == Faction.RELIGIOUS or faction == Faction.RELIGIOUS_MILITANT

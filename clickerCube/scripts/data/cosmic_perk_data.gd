extends Resource
class_name CosmicPerkData
#one Cosmic Perk, bought with Dark Matter (from the Big Bang). Each rank needs its own achievement unlocked first.
#Everything bought lasts until the next Big Bang, which refunds it (see CosmicPerks)

@export var id: StringName
@export var display_name: String
##the Cosmic Perks panel groups perks under these headings, in the order they first come up
@export var group: String
##the achievement each rank needs, lowest rank first (one entry for a perk without ranks)
@export var achievements: Array[StringName] = []
##Dark Matter for each rank
@export var costs: Array[int] = []
##what the perk does at each rank: the whole effect, not only what that rank adds
@export var rank_texts: Array[String] = []
##the number the code reads at each rank (what it means is up to the perk; see CosmicPerks)
@export var values: Array[float] = []
##false while the perk is still being built: the panel lists it as Coming soon, and it can't be bought
@export var built: bool = false
##the panel lists perks by this, lowest first
@export var order: int = 0

func get_max_rank() -> int:
	return achievements.size()

func get_value(rank: int) -> float:
	#the number for this rank; 0 before the first
	if rank <= 0 or values.is_empty():
		return 0.0
	return values[mini(rank, values.size()) - 1]

func get_cost(rank: int) -> int:
	#Dark Matter to buy this rank (1 is the first)
	if rank <= 0 or rank > costs.size():
		return 0
	return costs[rank - 1]

func get_spent(rank: int) -> int:
	#Dark Matter spent on ranks 1 through this one
	var total := 0
	for i in mini(rank, costs.size()):
		total += costs[i]
	return total

func get_text(rank: int) -> String:
	if rank_texts.is_empty():
		return ""
	return rank_texts[clampi(rank, 1, rank_texts.size()) - 1]

func get_achievement(rank: int) -> StringName:
	#the achievement this rank needs (1 is the first)
	if rank <= 0 or rank > achievements.size():
		return &""
	return achievements[rank - 1]

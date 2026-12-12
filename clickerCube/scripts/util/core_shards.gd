extends RefCounted
class_name CoreShards
#Core Shards come in three colors, one per faction: Purple (Religious), Red (Militant) and Yellow (Economic).
#A faction's perks only take its own color; a bridge perk takes either of its two, in any mix.
#The very first run pays in Red. Every later run is one of the black holes offered at Continue, each leaning
#toward a different color, but only toward colors whose tree still has perks to buy. Run 1 after a Collapse
#pays all its shards in the color you pick. Any color trades for another at
#EXCHANGE_RATE to 1. GameState holds the amounts; everything here is static

#region - CONSTS
#the order of GameState.core_shards
enum Kind { PURPLE, RED, YELLOW }
const NAMES: Array[String] = ["Purple", "Red", "Yellow"]
#the first letter of each, for tight spots like the Stats panel
const SHORT_NAMES: Array[String] = ["P", "R", "Y"]
#a black hole's own color gets about this share of its shards, and always more than either other color
const LEAN_MIN: float = 0.4
const LEAN_MAX: float = 0.75
#shards of one color it takes to get one of another
const EXCHANGE_RATE: int = 2
#endregion

#region - COLORS AND FACTIONS
static func get_kind(faction: int) -> Kind:
	#the color a faction's perks take (bridges take both of theirs, see get_kinds)
	if faction == Factions.RELIGIOUS:
		return Kind.PURPLE
	if faction == Factions.ECONOMIC:
		return Kind.YELLOW
	return Kind.RED

static func get_kinds(faction: int) -> Array[Kind]:
	#the colors a perk can be paid with: its faction's, or both of a bridge's, left column first
	var kinds: Array[Kind] = []
	for parent in Factions.get_parents(faction):
		kinds.append(get_kind(parent))
	return kinds

static func get_faction(kind: Kind) -> int:
	#the faction that spends this color, so it can borrow that faction's color and symbol
	if kind == Kind.PURPLE:
		return Factions.RELIGIOUS
	if kind == Kind.YELLOW:
		return Factions.ECONOMIC
	return Factions.MILITANT

static func get_color(kind: Kind) -> Color:
	return Factions.get_base_color(get_faction(kind))

static func describe(mix: Array[int], short: bool = false) -> String:
	#"3 Purple, 1 Red" or "3P 1R", skipping colors with none
	var parts: PackedStringArray = []
	for kind in mix.size():
		if mix[kind] > 0:
			parts.append(("%d%s" if short else "%d %s") % [mix[kind], (SHORT_NAMES if short else NAMES)[kind]])
	if parts.is_empty():
		return "0"
	return (" " if short else ", ").join(parts)

static func describe_kinds(faction: int) -> String:
	#"Red" for a faction perk, "Purple or Red" for a bridge
	var names: PackedStringArray = []
	for kind in get_kinds(faction):
		names.append(NAMES[kind])
	return " or ".join(names)
#endregion

#region - SPENDING
static func get_total() -> int:
	return sum(GameState.core_shards)

static func sum(mix: Array[int]) -> int:
	var total := 0
	for amount in mix:
		total += amount
	return total

static func get_spendable(faction: int) -> int:
	#every shard a perk of this faction could be paid with
	var total := 0
	for kind in get_kinds(faction):
		total += GameState.core_shards[kind]
	return total

static func can_afford(cost: int, faction: int) -> bool:
	return get_spendable(faction) >= cost

static func get_split_range(cost: int, faction: int) -> Vector2i:
	#for a bridge: the fewest and most of its first color that can go toward this cost
	var kinds := get_kinds(faction)
	if kinds.size() < 2:
		return Vector2i(cost, cost)
	return Vector2i(maxi(0, cost - GameState.core_shards[kinds[1]]), mini(cost, GameState.core_shards[kinds[0]]))

static func get_even_split(cost: int, faction: int) -> int:
	#how much of the first color to pay so the two colors are left as even as possible
	var kinds := get_kinds(faction)
	var split_range := get_split_range(cost, faction)
	if kinds.size() < 2:
		return cost
	var even := roundi((GameState.core_shards[kinds[0]] - GameState.core_shards[kinds[1]] + cost) / 2.0)
	return clampi(even, split_range.x, split_range.y)

static func pay(cost: int, faction: int, first_part: int = -1) -> bool:
	#takes the cost from the perk's color; a bridge takes first_part from its first color and the rest from
	#its second (an even split if first_part is -1). Returns false, taking nothing, if that can't be paid
	if not can_afford(cost, faction):
		return false
	var kinds := get_kinds(faction)
	if kinds.size() < 2:
		GameState.core_shards[kinds[0]] -= cost
		return true
	var split_range := get_split_range(cost, faction)
	if first_part < 0:
		first_part = get_even_split(cost, faction)
	if first_part < split_range.x or first_part > split_range.y:
		return false
	GameState.core_shards[kinds[0]] -= first_part
	GameState.core_shards[kinds[1]] -= cost - first_part
	return true

static func add(mix: Array[int]) -> void:
	for kind in mix.size():
		GameState.core_shards[kind] += mix[kind]
#endregion

#region - EXCHANGE
static func get_max_exchange(from: Kind) -> int:
	#the most shards of another color this color can be traded for
	@warning_ignore("integer_division")
	return GameState.core_shards[from] / EXCHANGE_RATE

static func can_exchange() -> bool:
	for kind: Kind in Kind.values():
		if get_max_exchange(kind) > 0:
			return true
	return false

static func exchange(from: Kind, to: Kind, amount: int) -> bool:
	#trades EXCHANGE_RATE shards of one color for each shard of another. Returns false, trading nothing, if it can't
	if from == to or amount <= 0 or amount > get_max_exchange(from):
		return false
	GameState.core_shards[from] -= amount * EXCHANGE_RATE
	GameState.core_shards[to] += amount
	GameState.core_shards_changed.emit(get_total())
	return true
#endregion

#region - BLACK HOLES
static func split(total: int, lean: Kind, seed_value: int) -> Array[int]:
	#one black hole's shards: most in its own color, the rest scattered over the other two
	var mix: Array[int] = [0, 0, 0]
	if total <= 0:
		return mix
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var own := clampi(ceili(total * rng.randf_range(LEAN_MIN, LEAN_MAX)), 1, total)
	mix[lean] = own
	for _i in total - own:
		mix[(lean + rng.randi_range(1, 2)) % mix.size()] += 1
	#its own color always has the most
	for other: int in [(lean + 1) % mix.size(), (lean + 2) % mix.size()]:
		while mix[other] >= mix[lean]:
			mix[other] -= 1
			mix[lean] += 1
	return mix

static func get_mix(run: int, lean: Kind, seed_value: int) -> Array[int]:
	#what a run pays when its core breaks. Run 1 pays all in one color: Red the first time (there's no
	#black hole to choose yet), and after a Collapse the color picked at Continue
	var total := GameState.get_run_shards(run)
	if run <= 1:
		var single: Array[int] = [0, 0, 0]
		single[lean if GameState.collapse_count > 0 else Kind.RED] = total
		return single
	return split(total, lean, seed_value)

static func get_run_mix() -> Array[int]:
	#what the current run pays
	return get_mix(GameState.run_number, GameState.run_lean, GameState.run_seed)

static func get_next_run() -> int:
	#an abandoned run is played again
	return GameState.run_number if GameState.run_abandoned else GameState.run_number + 1

static func has_choice() -> bool:
	#only the very first run has no black hole to choose
	return get_next_run() > 1 or GameState.collapse_count > 0

static func get_choice_seed(lean: Kind) -> int:
	#each black hole offered at Continue rolls its split from the saved seed, so reloading can't reroll them
	return hash([GameState.choice_seed, lean])

static func get_choice(lean: Kind) -> Array[int]:
	#what the black hole leaning toward this color would pay for the next run
	return get_mix(get_next_run(), lean, get_choice_seed(lean))

static func is_tree_full(faction: int) -> bool:
	#every perk in this faction's column is bought, to its last rank for perks with ranks
	for skill in GameState.all_skills:
		if skill.faction == faction and not GameState.is_skill_maxed(skill):
			return false
	return true

static func get_open_kinds() -> Array[Kind]:
	#the colors black holes can lean toward, in Kind order: those whose faction's tree still has perks to buy.
	#A bridge with perks left keeps both its colors open once both their trees are full, so it can still be paid.
	#Once every tree is full, all three are open again
	var kinds: Array[Kind] = []
	for kind: Kind in Kind.values():
		if not is_tree_full(get_faction(kind)):
			kinds.append(kind)
	for bridge: int in [Factions.RELIGIOUS_MILITANT, Factions.MILITANT_ECONOMIC]:
		var bridge_kinds := get_kinds(bridge)
		if is_tree_full(bridge) or bridge_kinds.any(func(kind: Kind) -> bool: return kind in kinds):
			continue
		kinds.append_array(bridge_kinds)
	if kinds.is_empty():
		kinds.assign(Kind.values())
	kinds.sort()
	return kinds

static func get_random_lean() -> Kind:
	#Auto-Continue and offline time pick one of the open black holes at random
	return get_open_kinds().pick_random()
#endregion

#region - SAVES
static func from_save(value: Variant) -> Array[int]:
	#saves from before shard colors stored one number: it's shared out evenly, the extra going to Red, then Yellow
	var amounts: Array[int] = [0, 0, 0]
	if value is Array:
		for kind in mini(value.size(), amounts.size()):
			amounts[kind] = int(value[kind])
		return amounts
	var old_total := int(value)
	@warning_ignore("integer_division")
	var each := old_total / amounts.size()
	amounts = [each, each, each]
	var extra := old_total - each * amounts.size()
	for kind: Kind in [Kind.RED, Kind.YELLOW]:
		if extra > 0:
			amounts[kind] += 1
			extra -= 1
	return amounts
#endregion

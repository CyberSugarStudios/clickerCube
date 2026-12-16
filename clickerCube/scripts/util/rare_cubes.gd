class_name RareCubes
extends RefCounted
#Metal and Gem Cubes: their types, tiers, odds and payouts, and the Economic perks and upgrades that change them

const METAL_SKILL: SkillNodeData = preload("res://resources/skills/metal_cubes.tres")
const GEM_SKILL: SkillNodeData = preload("res://resources/skills/gem_cubes.tres")
const POLISHING_SKILL: SkillNodeData = preload("res://resources/skills/polishing.tres")
const MIDAS_TOUCH_SKILL: SkillNodeData = preload("res://resources/skills/midas_touch.tres")
const PROSPECTING_SKILL: SkillNodeData = preload("res://resources/skills/prospecting.tres")
const BOUNTY_SKILL: SkillNodeData = preload("res://resources/skills/bounty.tres")
const MOTHERLODE_SKILL: SkillNodeData = preload("res://resources/skills/motherlode.tres")
const SMELTING_SKILL: SkillNodeData = preload("res://resources/skills/smelting.tres")
const APPRAISAL_SKILL: SkillNodeData = preload("res://resources/skills/appraisal.tres")
const TRANSMUTATION_SKILL: SkillNodeData = preload("res://resources/skills/transmutation.tres")
const SPOILS_OF_WAR_SKILL: SkillNodeData = preload("res://resources/skills/spoils_of_war.tres")
const PROSPECTING_MULT: float = 1.5
const BOUNTY_MULT: float = 5.0
const SMELTING_HP_MULT: float = 0.7
const APPRAISAL_MULT: float = 1.25
const TRANSMUTATION_CHANCE: float = 0.25
const SPOILS_PER_DRONE: float = 0.02
#Polishing: a polished Gem Cube pays this much more
const POLISHED_CREDITS_MULT: float = 2.0
#Midas Touch: each rank's chance that a click on a Metal Cube turns it into the next metal up
const MIDAS_CHANCES: Array[float] = [0.05, 0.15, 0.25]
const COPPER_TYPE: CubeTypeData = preload("res://resources/cube_types/copper.tres")
const SILVER_TYPE: CubeTypeData = preload("res://resources/cube_types/silver.tres")
const GOLDEN_TYPE: CubeTypeData = preload("res://resources/cube_types/golden.tres")
const IRIDIUM_TYPE: CubeTypeData = preload("res://resources/cube_types/iridium.tres")
const AMETHYST_TYPE: CubeTypeData = preload("res://resources/cube_types/amethyst.tres")
const EMERALD_TYPE: CubeTypeData = preload("res://resources/cube_types/emerald.tres")
const SAPPHIRE_TYPE: CubeTypeData = preload("res://resources/cube_types/sapphire.tres")
const RUBY_TYPE: CubeTypeData = preload("res://resources/cube_types/ruby.tres")
const DIAMOND_TYPE: CubeTypeData = preload("res://resources/cube_types/diamond.tres")
#lowest tier first: the perk unlocks the first, and each level of Metal Tiers or Gem Tiers adds the next.
#Each type's base_chance sets how common it is: Copper to Iridium is 4:3:2:1, Amethyst to Diamond 8:5:3:2:1
const METAL_TIERS: Array[CubeTypeData] = [COPPER_TYPE, SILVER_TYPE, GOLDEN_TYPE, IRIDIUM_TYPE]
const GEM_TIERS: Array[CubeTypeData] = [AMETHYST_TYPE, EMERALD_TYPE, SAPPHIRE_TYPE, RUBY_TYPE, DIAMOND_TYPE]
#every metal then every gem, cheapest first: each Golden Core rank is the next step for the core, and Merchant
#Drones walk cubes up it one step at a time
const CUBE_LADDER: Array[CubeTypeData] = [COPPER_TYPE, SILVER_TYPE, GOLDEN_TYPE, IRIDIUM_TYPE, AMETHYST_TYPE,
	EMERALD_TYPE, SAPPHIRE_TYPE, RUBY_TYPE, DIAMOND_TYPE]
#Motherlode turns the last cube of a layer into one of these (the ones you've unlocked), weighted by base chance
const MOTHERLODE_TYPES: Array[CubeTypeData] = [DIAMOND_TYPE, RUBY_TYPE, SAPPHIRE_TYPE, EMERALD_TYPE, AMETHYST_TYPE,
	IRIDIUM_TYPE, GOLDEN_TYPE]
const METAL_TIER_UPGRADE: UpgradeData = preload("res://resources/upgrades/metal_tier.tres")
const GEM_TIER_UPGRADE: UpgradeData = preload("res://resources/upgrades/gem_tier.tres")
const METAL_CHANCE_UPGRADE: UpgradeData = preload("res://resources/upgrades/metal_chance.tres")
const METAL_PAYOUT_UPGRADE: UpgradeData = preload("res://resources/upgrades/metal_payout.tres")
const GEM_CHANCE_UPGRADE: UpgradeData = preload("res://resources/upgrades/gem_chance.tres")
const GEM_PAYOUT_UPGRADE: UpgradeData = preload("res://resources/upgrades/gem_payout.tres")
const BOUNTY_PAYOUT_UPGRADE: UpgradeData = preload("res://resources/upgrades/bounty_payout.tres")

static func is_metal(cube_type: CubeTypeData) -> bool:
	return cube_type != null and cube_type.family == CubeTypeData.Family.METAL

static func is_gem(cube_type: CubeTypeData) -> bool:
	return cube_type != null and cube_type.family == CubeTypeData.Family.GEM

static func is_rare(cube_type: CubeTypeData) -> bool:
	return is_metal(cube_type) or is_gem(cube_type)

static func get_unlocked_tiers(skill: SkillNodeData, tiers: Array[CubeTypeData], tier_upgrade: UpgradeData) -> Array[CubeTypeData]:
	#the perk unlocks the lowest tier, and each level of its tier upgrade adds the next one
	if not GameState.has_skill(skill):
		return []
	return tiers.slice(0, mini(1 + GameState.get_level(tier_upgrade), tiers.size()))

static func get_unlocked_metals() -> Array[CubeTypeData]:
	return get_unlocked_tiers(METAL_SKILL, METAL_TIERS, METAL_TIER_UPGRADE)

static func get_unlocked_gems() -> Array[CubeTypeData]:
	return get_unlocked_tiers(GEM_SKILL, GEM_TIERS, GEM_TIER_UPGRADE)

static func get_midas_chance() -> float:
	var rank := GameState.get_skill_rank(MIDAS_TOUCH_SKILL)
	return MIDAS_CHANCES[mini(rank, MIDAS_CHANCES.size()) - 1] if rank > 0 else 0.0

static func get_rollable_rare_types() -> Array[CubeTypeData]:
	#the rare cubes a new cube can turn out as, rarest first: unlocked gems, then unlocked metals
	var types: Array[CubeTypeData] = []
	types.append_array(get_unlocked_metals())
	types.append_array(get_unlocked_gems())
	types.reverse()
	return types

static func get_motherlode_types() -> Array[CubeTypeData]:
	#Gold, Iridium and the gems, if unlocked. Kept without them (through Reliquary), Motherlode falls back
	#to whatever metals you have, so it always does something when you have any rare cube
	var types: Array[CubeTypeData] = []
	var unlocked := get_rollable_rare_types()
	for cube_type in MOTHERLODE_TYPES:
		if cube_type in unlocked:
			types.append(cube_type)
	return types if not types.is_empty() else unlocked

static func get_rare_chance(cube_type: CubeTypeData) -> float:
	#how likely a new cube is to be this type: its base chance, times Metal or Gem Chance, times Prospecting
	var mult := GameState.metal_chance_mult if is_metal(cube_type) else GameState.gem_chance_mult
	if GameState.has_skill(PROSPECTING_SKILL):
		mult *= PROSPECTING_MULT
	return cube_type.base_chance * mult

static func pick_weighted_type(types: Array[CubeTypeData]) -> CubeTypeData:
	#one of these types at random, weighted by their base chances (so Amethyst is 8x as likely as Diamond).
	#null if the list is empty
	if types.is_empty():
		return null
	var total := 0.0
	for cube_type in types:
		total += cube_type.base_chance
	var roll := randf() * total
	for cube_type in types:
		roll -= cube_type.base_chance
		if roll < 0.0:
			return cube_type
	return types.back()

static func get_type_hp_mult(cube_type: CubeTypeData) -> float:
	#Smelting: metal and gem cubes are easier to break
	if is_rare(cube_type) and GameState.has_skill(SMELTING_SKILL):
		return cube_type.hp_mult * SMELTING_HP_MULT
	return cube_type.hp_mult

static func get_rare_payout_mult(cube_type: CubeTypeData) -> float:
	#Metal Payout and Gem Payout
	if is_metal(cube_type):
		return 1.0 + GameState.metal_payout_bonus
	if is_gem(cube_type):
		return 1.0 + GameState.gem_payout_bonus
	return 1.0

static func get_core_type() -> CubeTypeData:
	#Golden Core: the core's type, a step up the ladder per rank (Copper to Diamond); null without it
	var rank := mini(GameState.get_skill_rank(GameState.GOLDEN_CORE_SKILL), CUBE_LADDER.size())
	return CUBE_LADDER[rank - 1] if rank > 0 else null

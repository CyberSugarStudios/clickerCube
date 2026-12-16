extends Node

#region - SIGNALS
signal credits_changed(new_amount: float)
signal upgrades_changed
signal core_shards_changed(new_amount: int)
signal run_completed(shards_earned: int)
signal run_started
signal skills_changed
signal radiation_changed(new_amount: int)
signal radiation_perks_changed
signal collapsed
#endregion

#region - DEBUG
const DEBUG_CREDITS_MULT: float = 1.0
const DEBUG_SHARDS_MULT: int = 1
#endregion

#region - CONSTS: CLICKS
const BASE_CLICK_DAMAGE: float = 1.0
const BASE_CRIT_CHANCE: float = 0.05
const BASE_CRIT_MULT: float = 2.0
const BASE_SPLASH_FRACTION: float = 0.1
const CLICK_DAMAGE_UPGRADE: UpgradeData = preload("res://resources/upgrades/click_damage.tres")
const CRIT_CHANCE_UPGRADE: UpgradeData = preload("res://resources/upgrades/crit_chance.tres")
const CRIT_MULT_UPGRADE: UpgradeData = preload("res://resources/upgrades/crit_mult.tres")
const SPLASH_UPGRADE: UpgradeData = preload("res://resources/upgrades/splash_strength.tres")
const SPLASH_SKILL: SkillNodeData = preload("res://resources/skills/splash_damage.tres")
#endregion

#region - CONSTS: DRONES
const BASE_DRONE_DAMAGE_MULT: float = 0.5
#drones never hit harder than your clicks
const MAX_DRONE_DAMAGE_MULT: float = 1.0
const BASE_DRONE_CLICK_INTERVAL: float = 2.0
const CLICKER_DRONE_SKILL: SkillNodeData = preload("res://resources/skills/clicker_drone.tres")
const DRONE_SPLASH_SKILL: SkillNodeData = preload("res://resources/skills/drone_splash.tres")
const BUY_DRONE_UPGRADE: UpgradeData = preload("res://resources/upgrades/buy_new_drone.tres")
const DRONE_DAMAGE_UPGRADE: UpgradeData = preload("res://resources/upgrades/drone_damage.tres")
const DRONE_SPEED_UPGRADE: UpgradeData = preload("res://resources/upgrades/drone_speed.tres")
const DUAL_TETHERS_SKILL: SkillNodeData = preload("res://resources/skills/dual_tethers.tres")
const TRI_TETHERS_SKILL: SkillNodeData = preload("res://resources/skills/tri_tethers.tres")
const QUAD_TETHERS_SKILL: SkillNodeData = preload("res://resources/skills/quad_tethers.tres")
#endregion

#region - CONSTS: INCENDIARY
const INCENDIARY_CLICKS_SKILL: SkillNodeData = preload("res://resources/skills/incendiary_clicks.tres")
const INCENDIARY_DRONES_SKILL: SkillNodeData = preload("res://resources/skills/incendiary_drones.tres")
const FIERY_EXPLOSIONS_SKILL: SkillNodeData = preload("res://resources/skills/fiery_explosions.tres")
const SCORCHED_EARTH_SKILL: SkillNodeData = preload("res://resources/skills/scorched_earth.tres")
const BURN_DAMAGE_UPGRADE: UpgradeData = preload("res://resources/upgrades/burn_damage.tres")
const BURN_TIME_UPGRADE: UpgradeData = preload("res://resources/upgrades/burn_time.tres")
const BURN_SPREAD_UPGRADE: UpgradeData = preload("res://resources/upgrades/burn_spread.tres")
#a burning cube takes this share of the igniting hit's damage every second, before Burn Damage
const BASE_BURN_DPS_FRACTION: float = 0.5
#seconds a fire lasts, before Burn Time
const BASE_BURN_DURATION: float = 6.0
const BURN_TICK: float = 0.5
#chance on each burn tick to set one touching cube on fire, before Spread Chance
const BASE_BURN_SPREAD_CHANCE: float = 0.08
#fire hurts Explosive Cubes this much more
const BURN_EXPLOSIVE_MULT: float = 2.0
#Scorched Earth: burning cubes pay this much more
const SCORCHED_EARTH_MULT: float = 1.25
#endregion

#region - CONSTS: METAL & GEM CUBES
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
#perks and upgrades replaced in the Metal and Gem rework (and Tithe II and III, now Coffers ranks): old saves move
#to the new ones, and an old perk file still in the project is skipped (with a warning) instead of showing up twice
const RENAMED_SKILLS: Dictionary[StringName, StringName] = {
	&"copper_cubes": &"metal_cubes", &"silver_cubes": &"gem_cubes", &"gold_cubes": &"motherlode",
	&"gold_plating": &"transmutation", &"copper_bursts": &"midas_touch", &"silver_bursts": &"polishing",
	&"gold_explode": &"prismatic_blast", &"tithe_ii": &"coffers", &"tithe_iii": &"coffers", &"gem_bursts": &"polishing",
	&"metal_bursts": &"midas_touch",
}
#perks taken out of the game, with their Core Shard cost: a save that owns one gets it back (half Red, half Yellow:
#Prismatic Blast was a Militant/Economic bridge), and an old perk file still in the project is skipped
const REMOVED_SKILLS: Dictionary[StringName, int] = {&"prismatic_blast": 3}
const RENAMED_UPGRADES: Dictionary[StringName, StringName] = {
	&"gold_cube_chance": &"metal_chance", &"gold_cube_payout": &"metal_payout",
}
#endregion

#region - CONSTS: EXPLOSIVE CUBES
const BASE_EXPLOSIVE_CHANCE: float = 0.02
const BASE_EXPLOSION_DAMAGE_MULT: float = 5.0
#an Explosive Cube's blast hits every cube in its layer within this many cubes of it (a round reach, see
#CubeGrid.get_blast_reach), in bands that take less the further out they are (CubeGrid.BLAST_BAND_SHARES)
const BASE_EXPLOSION_RADIUS: int = 2
const EXPLOSIVE_CUBES_SKILL: SkillNodeData = preload("res://resources/skills/explosive_cubes.tres")
const EXPLOSIVE_TYPE: CubeTypeData = preload("res://resources/cube_types/explosive.tres")
const EXPLOSIVE_CHANCE_UPGRADE: UpgradeData = preload("res://resources/upgrades/explosive_chance.tres")
const EXPLOSIVE_DAMAGE_UPGRADE: UpgradeData = preload("res://resources/upgrades/explosion_damage.tres")
const EXPLOSIVE_RADIUS_UPGRADE: UpgradeData = preload("res://resources/upgrades/explosive_radius.tres")
#endregion

#region - CONSTS: FACTION PERKS
const SKILLS_DIR: String = "res://resources/skills/"
const FAITHFUL_DRONES_SKILL: SkillNodeData = preload("res://resources/skills/faithful_drones.tres")
const LONG_VIGIL_SKILL: SkillNodeData = preload("res://resources/skills/long_vigil.tres")
const COFFERS_SKILL: SkillNodeData = preload("res://resources/skills/coffers.tres")
const TITHE_SKILL: SkillNodeData = preload("res://resources/skills/tithe.tres")
const RELIQUARY_SKILL: SkillNodeData = preload("res://resources/skills/reliquary.tres")
const RELIQUARY_II_SKILL: SkillNodeData = preload("res://resources/skills/reliquary_ii.tres")
const RELIQUARY_III_SKILL: SkillNodeData = preload("res://resources/skills/reliquary_iii.tres")
const OFFERING_SKILL: SkillNodeData = preload("res://resources/skills/offering.tres")
const PILGRIMAGE_SKILL: SkillNodeData = preload("res://resources/skills/pilgrimage.tres")
const HALLOWED_RADIATION_SKILL: SkillNodeData = preload("res://resources/skills/hallowed_radiation.tres")
const ZEALOTRY_SKILL: SkillNodeData = preload("res://resources/skills/zealotry.tres")
const CRUSADING_SWARM_SKILL: SkillNodeData = preload("res://resources/skills/crusading_swarm.tres")
const ETERNAL_SWARM_SKILL: SkillNodeData = preload("res://resources/skills/eternal_swarm.tres")
const MERC_CONTRACTS_SKILL: SkillNodeData = preload("res://resources/skills/mercenary_contracts.tres")
const GOLDEN_CORE_SKILL: SkillNodeData = preload("res://resources/skills/golden_core.tres")
const BULK_DISCOUNT_SKILL: SkillNodeData = preload("res://resources/skills/bulk_discount.tres")
const RESALE_UPGRADE: UpgradeData = preload("res://resources/upgrades/resale_value.tres")
const LONG_VIGIL_HOURS: float = 2.0
const LONG_VIGIL_EFFICIENCY: float = 0.1
#each rank of Coffers keeps this share of your credits through a Collapse
const COFFERS_FRACTIONS: Array[float] = [0.05, 0.25, 0.5]
#saves from before Coffers had Tithe I-III as three perks; they become Coffers ranks 1-3
const OLD_TITHE_IDS: Array[StringName] = [&"tithe", &"tithe_ii", &"tithe_iii"]
#Tithe: every second, earn this share of what the average cube in the current layer is worth
const BASE_TITHE_RATE: float = 0.1
#how often Tithe pays out, in seconds
const TITHE_TICK: float = 0.5
const TITHE_RATE_UPGRADE: UpgradeData = preload("res://resources/upgrades/tithe_rate.tres")
#each Reliquary keeps one owned Militant or Economic perk from tier 1 up to its max tier.
#Picks don't need their prerequisites kept, and each Reliquary picks a different perk
const RELIQUARY_SKILLS: Array[SkillNodeData] = [RELIQUARY_SKILL, RELIQUARY_II_SKILL, RELIQUARY_III_SKILL]
const RELIQUARY_TIERS: Array[Vector2i] = [Vector2i(1, 3), Vector2i(1, 6), Vector2i(1, 9)]
const OFFERING_SHARDS: int = 1
const PILGRIMAGE_START_RUN: int = 3
const HALLOWED_RADIATION_MULT: float = 1.25
const ZEALOTRY_PER_COLLAPSE: float = 0.02
const ZEALOTRY_MAX: float = 0.4
const MERC_CRIT_SHARE: float = 0.5
const MERC_MIN_CRIT_MULT: float = 2.0
const BULK_DISCOUNT_MULT: float = 0.9
#endregion

#region - CONSTS: RADIATION PERKS
const FRACTURE_PERK: RadiationPerkData = preload("res://resources/radiation_perks/fracture.tres")
const ECHO_PERK: RadiationPerkData = preload("res://resources/radiation_perks/echo.tres")
const STATIC_CHARGE_PERK: RadiationPerkData = preload("res://resources/radiation_perks/static_charge.tres")
const EVENT_HORIZON_PERK: RadiationPerkData = preload("res://resources/radiation_perks/event_horizon.tres")
const SIPHON_PERK: RadiationPerkData = preload("res://resources/radiation_perks/siphon.tres")
const BULK_BUYING_PERK: RadiationPerkData = preload("res://resources/radiation_perks/bulk_buying.tres")
const TELEMETRY_PERK: RadiationPerkData = preload("res://resources/radiation_perks/telemetry.tres")
const DORMANT_SHARDS_PERK: RadiationPerkData = preload("res://resources/radiation_perks/dormant_shards.tres")
const DEEP_BREACH_PERK: RadiationPerkData = preload("res://resources/radiation_perks/deep_breach.tres")
#in the order the Black Hole panel lists them
const RADIATION_PERKS: Array[RadiationPerkData] = [TELEMETRY_PERK, BULK_BUYING_PERK, DORMANT_SHARDS_PERK,
	FRACTURE_PERK, ECHO_PERK, STATIC_CHARGE_PERK, EVENT_HORIZON_PERK, SIPHON_PERK, DEEP_BREACH_PERK]
#Bulk Buying: how many levels one shop press buys. BULK_MAX buys as many as you can afford
const BULK_MAX: int = -1
const BULK_AMOUNTS: Array[int] = [1, 5, 10, BULK_MAX]
#Max stops after this many levels in one press, so an uncapped upgrade can't loop forever
const BULK_MAX_LEVELS: int = 1000
#endregion

#region - CONSTS: COLLAPSE & OFFLINE
#every Radiation ever earned, even if it's spent, adds this much damage, credits and offline efficiency
const RADIATION_BONUS_PER: float = 0.01
const COLLAPSE_MIN_RUN: int = 10
const COLLAPSE_CURRENCY_NAME: String = "Radiation"
const BASE_OFFLINE_EFFICIENCY: float = 0.25
const BASE_OFFLINE_HOURS: float = 1.0
const OFFLINE_TIME_UPGRADE: UpgradeData = preload("res://resources/upgrades/offline_time.tres")
#endregion

#region - VARS: SAVED PROGRESS
var credits: float = 0.0
#unspent Core Shards by color, in CoreShards.Kind order: Purple, Red, Yellow
var core_shards: Array[int] = [0, 0, 0]
var run_number: int = 1
var run_waiting: bool = false
#the next Continue plays run_number again instead of the run after it: set by Abandon, and by a Collapse,
#which leaves you in the galaxy before its first run
var run_abandoned: bool = false
var collapse_count: int = 0
var radiation: int = 0
var lifetime_radiation: int = 0
var cycle_shards_earned: int = 0
#the black hole this run is (the color it leans toward and the seed of its split), and the seed of the three
#offered at the next Continue; see CoreShards
var run_lean: CoreShards.Kind = CoreShards.Kind.RED
var run_seed: int = 0
var choice_seed: int = 0
var upgrade_levels: Dictionary[StringName, int] = {}
#drones bought of each type, by DroneTypeData id (not counting Clicker Drone's free one); see Drones
var drone_counts: Dictionary[StringName, int] = {}
#Clicker Drone's free Basic Drone was sold; it comes back at the next Collapse
var free_drone_sold: bool = false
#how many times Radiation raised each upgrade's cap; survives Collapse
var cap_raises: Dictionary[StringName, int] = {}
#levels of each Radiation perk bought; survives Collapse
var radiation_perk_levels: Dictionary[StringName, int] = {}
#the shop's Bulk Buying setting: 1, 5, 10 or BULK_MAX
var bulk_amount: int = 1
var unlocked_skills: Array[StringName] = []
#how many ranks you own of perks that can be bought more than once (Coffers); owned perks missing here are rank 1
var skill_ranks: Dictionary[StringName, int] = {}
var current_grid_size: int = 0
var current_layer: int = -1
#the Stats panel (Telemetry): whether it's open, and which of its sections are folded shut
var stats_open: bool = true
var stats_closed_sections: Array[String] = []
#the perk each Reliquary was last set to keep, lowest first (empty for none); the Collapse dialog starts on these
var reliquary_memory: Array[StringName] = []
#endregion

#region - VARS: RUNTIME ONLY (not saved)
var resume_pending: bool = false
var offline_seconds: float = 0.0
var credits_dirty: bool = false
#every perk in SKILLS_DIR, loaded at startup, so adding a perk is just adding a resource
var all_skills: Array[SkillNodeData] = []
var skills_by_id: Dictionary[StringName, SkillNodeData] = {}
#click hits landed this session, for Static Charge
var click_hits_landed: int = 0
#endregion

#region - VARS: STATS (set by recalc_stats)
var click_damage: float = 1.0
var crit_chance: float = 0.05
var crit_mult: float = 2.0
var splash_fraction: float = BASE_SPLASH_FRACTION
var drone_damage_mult: float = BASE_DRONE_DAMAGE_MULT
var drone_click_interval: float = BASE_DRONE_CLICK_INTERVAL
var metal_chance_mult: float = 1.0
var gem_chance_mult: float = 1.0
var metal_payout_bonus: float = 0.0
var gem_payout_bonus: float = 0.0
var bounty_mult: float = BOUNTY_MULT
var burn_dps_fraction: float = BASE_BURN_DPS_FRACTION
var burn_duration: float = BASE_BURN_DURATION
var burn_spread_chance: float = BASE_BURN_SPREAD_CHANCE
var explosive_chance: float = BASE_EXPLOSIVE_CHANCE
var explosion_damage_mult: float = BASE_EXPLOSION_DAMAGE_MULT
var explosion_radius: int = BASE_EXPLOSION_RADIUS
var offline_cap_hours: float = BASE_OFFLINE_HOURS
#Tithe: the share of the layer's average cube worth earned every second (0 without Tithe)
var tithe_rate: float = 0.0
#Resale Value: added to the share of a drone's price that selling gives back
var resale_bonus: float = 0.0
#endregion

func _ready() -> void:
	if DEBUG_CREDITS_MULT > 1.0:
		push_warning("DEBUG_CREDITS_MULT is %s" % DEBUG_CREDITS_MULT)
	if DEBUG_SHARDS_MULT > 1:
		push_warning("DEBUG_SHARDS_MULT is %s" % DEBUG_SHARDS_MULT)
	load_skill_catalog()
	if OS.is_debug_build():
		SkillNodeData.warn_extra_prereqs(all_skills)
	recalc_stats()
	#Dormant Shards: unspent Red shards add damage, so damage follows the shard count
	core_shards_changed.connect(recalc_stats.unbind(1))

func _process(_delta: float) -> void:
	if credits_dirty:
		credits_dirty = false
		credits_changed.emit(credits)

#region - STATS
func recalc_stats() -> void:
	click_damage = (BASE_CLICK_DAMAGE + get_level(CLICK_DAMAGE_UPGRADE) * CLICK_DAMAGE_UPGRADE.effect_per_level) * get_radiation_mult() * get_zealotry_mult() * (1.0 + get_dormant_bonus(CoreShards.Kind.RED))
	crit_chance = BASE_CRIT_CHANCE + get_level(CRIT_CHANCE_UPGRADE) * CRIT_CHANCE_UPGRADE.effect_per_level
	crit_mult = BASE_CRIT_MULT + get_level(CRIT_MULT_UPGRADE) * CRIT_MULT_UPGRADE.effect_per_level
	splash_fraction = BASE_SPLASH_FRACTION + get_level(SPLASH_UPGRADE) * SPLASH_UPGRADE.effect_per_level

	drone_damage_mult = minf(BASE_DRONE_DAMAGE_MULT + get_level(DRONE_DAMAGE_UPGRADE) * DRONE_DAMAGE_UPGRADE.effect_per_level, MAX_DRONE_DAMAGE_MULT)
	drone_click_interval = BASE_DRONE_CLICK_INTERVAL / (1.0 + get_level(DRONE_SPEED_UPGRADE) * DRONE_SPEED_UPGRADE.effect_per_level)

	metal_chance_mult = 1.0 + get_level(METAL_CHANCE_UPGRADE) * METAL_CHANCE_UPGRADE.effect_per_level
	gem_chance_mult = 1.0 + get_level(GEM_CHANCE_UPGRADE) * GEM_CHANCE_UPGRADE.effect_per_level
	metal_payout_bonus = get_level(METAL_PAYOUT_UPGRADE) * METAL_PAYOUT_UPGRADE.effect_per_level
	gem_payout_bonus = get_level(GEM_PAYOUT_UPGRADE) * GEM_PAYOUT_UPGRADE.effect_per_level
	bounty_mult = BOUNTY_MULT + get_level(BOUNTY_PAYOUT_UPGRADE) * BOUNTY_PAYOUT_UPGRADE.effect_per_level

	burn_dps_fraction = BASE_BURN_DPS_FRACTION + get_level(BURN_DAMAGE_UPGRADE) * BURN_DAMAGE_UPGRADE.effect_per_level
	burn_duration = BASE_BURN_DURATION + get_level(BURN_TIME_UPGRADE) * BURN_TIME_UPGRADE.effect_per_level
	burn_spread_chance = BASE_BURN_SPREAD_CHANCE + get_level(BURN_SPREAD_UPGRADE) * BURN_SPREAD_UPGRADE.effect_per_level

	explosive_chance = BASE_EXPLOSIVE_CHANCE + get_level(EXPLOSIVE_CHANCE_UPGRADE) * EXPLOSIVE_CHANCE_UPGRADE.effect_per_level
	explosion_damage_mult = BASE_EXPLOSION_DAMAGE_MULT + get_level(EXPLOSIVE_DAMAGE_UPGRADE) * EXPLOSIVE_DAMAGE_UPGRADE.effect_per_level
	explosion_radius = BASE_EXPLOSION_RADIUS + int(get_level(EXPLOSIVE_RADIUS_UPGRADE) * EXPLOSIVE_RADIUS_UPGRADE.effect_per_level)

	tithe_rate = 0.0
	if has_skill(TITHE_SKILL):
		tithe_rate = BASE_TITHE_RATE + get_level(TITHE_RATE_UPGRADE) * TITHE_RATE_UPGRADE.effect_per_level

	resale_bonus = get_level(RESALE_UPGRADE) * RESALE_UPGRADE.effect_per_level
	offline_cap_hours = BASE_OFFLINE_HOURS + get_level(OFFLINE_TIME_UPGRADE) * OFFLINE_TIME_UPGRADE.effect_per_level
	if has_skill(LONG_VIGIL_SKILL):
		offline_cap_hours += LONG_VIGIL_HOURS

func get_radiation_mult() -> float:
	return 1.0 + RADIATION_BONUS_PER * lifetime_radiation

func get_zealotry_mult() -> float:
	#Zealotry: more click and drone damage for every Collapse, up to a cap
	if not has_skill(ZEALOTRY_SKILL):
		return 1.0
	return 1.0 + minf(collapse_count * ZEALOTRY_PER_COLLAPSE, ZEALOTRY_MAX)

func get_credit_mult() -> float:
	#everything that scales all credits earned, offline included
	var mult := get_radiation_mult()
	if has_skill(APPRAISAL_SKILL):
		mult *= APPRAISAL_MULT
	if has_skill(SPOILS_OF_WAR_SKILL):
		mult *= 1.0 + SPOILS_PER_DRONE * Drones.get_total()
	return mult * (1.0 + get_dormant_bonus(CoreShards.Kind.YELLOW))

func get_dormant_bonus(kind: CoreShards.Kind) -> float:
	#Dormant Shards: each unspent Core Shard of this color adds the perk's value in percent
	#(Red to damage, Yellow to credits, Purple to the credits a Collapse keeps). 0 without the perk
	return get_radiation_perk_value(DORMANT_SHARDS_PERK) * 0.01 * core_shards[kind]

func get_lifetime_bonus_percent(extra_radiation: int = 0) -> int:
	#the +% damage and credits from lifetime Radiation, optionally after earning some more
	return roundi(RADIATION_BONUS_PER * (lifetime_radiation + extra_radiation) * 100.0)

func get_offline_efficiency() -> float:
	var efficiency := BASE_OFFLINE_EFFICIENCY + RADIATION_BONUS_PER * lifetime_radiation
	if has_skill(LONG_VIGIL_SKILL):
		efficiency += LONG_VIGIL_EFFICIENCY
	return minf(efficiency, 1.0)
#endregion

#region - CREDITS & CLICKS
func add_credits(amount: float, track: bool = true) -> float:
	#track is false for lump sums (offline earnings), so they don't spike the Stats panel's credits per second
	var earned := amount * get_credit_mult() * DEBUG_CREDITS_MULT
	credits += earned
	if track:
		LiveStats.credits.add(earned)
	credits_dirty = true
	return earned

func roll_crit() -> bool:
	return randf() < crit_chance

func get_click_damage(is_crit: bool) -> float:
	return click_damage * crit_mult if is_crit else click_damage

func roll_click_crit() -> bool:
	#Static Charge: every Nth click hit is a sure crit (Echo's extra hits count); otherwise a normal roll
	click_hits_landed += 1
	var every := int(get_radiation_perk_value(STATIC_CHARGE_PERK))
	if every > 0 and click_hits_landed % every == 0:
		return true
	return roll_crit()

func get_click_hits() -> int:
	#Echo: how many times each click hits
	return maxi(1, int(get_radiation_perk_value(ECHO_PERK)))

func get_fracture_damage(cube_max_hp: float) -> float:
	#Fracture: extra click damage worth a share of the clicked cube's max HP (the caller skips the core)
	return cube_max_hp * get_radiation_perk_value(FRACTURE_PERK) / 100.0

func get_core_click_mult() -> float:
	#Event Horizon: clicks hit the black hole core harder
	return maxf(1.0, get_radiation_perk_value(EVENT_HORIZON_PERK))

func get_click_burn_mult() -> float:
	#Incendiary Clicks: clicks and their splash set cubes on fire at full strength
	return 1.0 if has_skill(INCENDIARY_CLICKS_SKILL) else 0.0
#endregion

#region - UPGRADES
func get_level(upgrade: UpgradeData) -> int:
	#levels above the current cap (old saves) don't count until the cap is raised again
	var level: int = upgrade_levels.get(upgrade.id, 0)
	var cap := get_max_level(upgrade)
	return mini(level, cap) if cap >= 0 else level

func get_max_level(upgrade: UpgradeData) -> int:
	#-1 means there is no cap
	return upgrade.get_max_level(get_cap_raises(upgrade))

func is_upgrade_maxed(upgrade: UpgradeData) -> bool:
	return upgrade.is_maxed(get_level(upgrade), get_cap_raises(upgrade))

func get_level_cost(upgrade: UpgradeData, level: int) -> float:
	#what the level after `level` costs, with Bulk Discount
	var cost := upgrade.get_cost(level)
	if has_skill(BULK_DISCOUNT_SKILL):
		cost *= BULK_DISCOUNT_MULT
	return cost

func get_upgrade_cost(upgrade: UpgradeData) -> float:
	return get_level_cost(upgrade, get_level(upgrade))

func get_buy_amount() -> int:
	#the shop's bulk setting, or 1 until Bulk Buying is bought
	return bulk_amount if has_radiation_perk(BULK_BUYING_PERK) else 1

func set_buy_amount(amount: int) -> void:
	bulk_amount = amount if amount in BULK_AMOUNTS else 1
	upgrades_changed.emit()

func get_buy_count(upgrade: UpgradeData) -> int:
	#levels the next press buys: the bulk amount, cut short by the cap. Max buys as many as you can afford,
	#and shows the price of 1 when you can't afford any. 0 means the upgrade is maxed
	var level := get_level(upgrade)
	var cap := get_max_level(upgrade)
	var room := cap - level if cap >= 0 else BULK_MAX_LEVELS
	if room <= 0:
		return 0
	#upgrades that unlock something each level (Metal Tiers) always buy one, so the button's name stays true
	if upgrade.has_level_names():
		return 1
	var amount := get_buy_amount()
	if amount != BULK_MAX:
		return mini(amount, room)
	var count := 0
	var total := 0.0
	while count < room:
		total += get_level_cost(upgrade, level + count)
		if total > credits:
			break
		count += 1
	return maxi(count, 1)

func get_levels_cost(upgrade: UpgradeData, count: int) -> float:
	#what the next `count` levels cost together
	var level := get_level(upgrade)
	var total := 0.0
	for i in count:
		total += get_level_cost(upgrade, level + i)
	return total

func try_buy(upgrade: UpgradeData) -> bool:
	if upgrade.required_skill and not has_skill(upgrade.required_skill):
		return false
	var count := get_buy_count(upgrade)
	if count <= 0:
		return false
	var cost := get_levels_cost(upgrade, count)
	if credits < cost:
		return false
	credits -= cost
	upgrade_levels[upgrade.id] = get_level(upgrade) + count
	recalc_stats()
	credits_changed.emit(credits)
	upgrades_changed.emit()
	return true
#endregion

#region - CAP RAISES (Radiation)
func get_cap_raises(upgrade: UpgradeData) -> int:
	return cap_raises.get(upgrade.id, 0)

func is_cap_fully_raised(upgrade: UpgradeData) -> bool:
	return get_cap_raises(upgrade) >= upgrade.get_raise_count()

func get_cap_raise_cost(upgrade: UpgradeData) -> int:
	return upgrade.get_raise_cost(get_cap_raises(upgrade))

func can_raise_cap(upgrade: UpgradeData) -> bool:
	return not is_cap_fully_raised(upgrade) and radiation >= get_cap_raise_cost(upgrade)

func try_raise_cap(upgrade: UpgradeData) -> bool:
	if not can_raise_cap(upgrade):
		return false
	radiation -= get_cap_raise_cost(upgrade)
	cap_raises[upgrade.id] = get_cap_raises(upgrade) + 1
	recalc_stats()
	radiation_changed.emit(radiation)
	upgrades_changed.emit()
	return true
#endregion

#region - RADIATION PERKS
func get_radiation_perk_level(perk: RadiationPerkData) -> int:
	return radiation_perk_levels.get(perk.id, 0)

func has_radiation_perk(perk: RadiationPerkData) -> bool:
	return get_radiation_perk_level(perk) > 0

func get_radiation_perk_value(perk: RadiationPerkData) -> float:
	#the perk's effect at the level you own, 0 if you don't own it
	return perk.get_value(get_radiation_perk_level(perk))

func can_buy_radiation_perk(perk: RadiationPerkData) -> bool:
	var level := get_radiation_perk_level(perk)
	return not perk.is_maxed(level) and radiation >= perk.get_next_cost(level)

func try_buy_radiation_perk(perk: RadiationPerkData) -> bool:
	if not can_buy_radiation_perk(perk):
		return false
	var level := get_radiation_perk_level(perk)
	radiation -= perk.get_next_cost(level)
	radiation_perk_levels[perk.id] = level + 1
	recalc_stats()
	radiation_changed.emit(radiation)
	radiation_perks_changed.emit()
	upgrades_changed.emit()
	return true
#endregion

#region - SKILLS
func load_skill_catalog() -> void:
	all_skills.clear()
	skills_by_id.clear()
	for file_name in ResourceLoader.list_directory(SKILLS_DIR):
		if not file_name.ends_with(".tres"):
			continue
		var skill := load(SKILLS_DIR + file_name) as SkillNodeData
		if skill == null:
			continue
		if RENAMED_SKILLS.has(skill.id):
			push_warning("%s is an old perk file, replaced by %s. Delete it from %s" % [file_name, RENAMED_SKILLS[skill.id], SKILLS_DIR])
			continue
		if REMOVED_SKILLS.has(skill.id):
			push_warning("%s is a perk that was taken out of the game. Delete it from %s" % [file_name, SKILLS_DIR])
			continue
		if skills_by_id.has(skill.id):
			push_warning("Two perks share the id %s, skipping %s" % [skill.id, file_name])
			continue
		all_skills.append(skill)
		skills_by_id[skill.id] = skill

func has_skill(skill: SkillNodeData) -> bool:
	return skill.id in unlocked_skills

func get_skill_rank(skill: SkillNodeData) -> int:
	#0 if you don't own it; one-time perks are rank 1 once bought
	if not has_skill(skill):
		return 0
	var rank: int = skill_ranks.get(skill.id, 1)
	return maxi(rank, 1)

func is_skill_maxed(skill: SkillNodeData) -> bool:
	return get_skill_rank(skill) >= skill.get_max_rank()

func get_skill_cost(skill: SkillNodeData) -> int:
	#the Core Shard cost of the next rank (or of the perk itself)
	return skill.get_rank_cost(get_skill_rank(skill))

func prereqs_met(skill: SkillNodeData) -> bool:
	#kept perks count right away, even when Reliquary kept them without their prerequisites
	for required: SkillNodeData in skill.prereqs:
		if not has_skill(required):
			return false
	return true

func can_buy_skill(skill: SkillNodeData) -> bool:
	return not is_skill_maxed(skill) and prereqs_met(skill) and CoreShards.can_afford(get_skill_cost(skill), skill.faction)

func try_buy_skill(skill: SkillNodeData, first_part: int = -1) -> bool:
	#first_part: for a bridge, how much of its first color to pay with (-1 for an even split)
	if not can_buy_skill(skill) or not CoreShards.pay(get_skill_cost(skill), skill.faction, first_part):
		return false
	if has_skill(skill):
		skill_ranks[skill.id] = get_skill_rank(skill) + 1
	else:
		unlocked_skills.append(skill.id)
		if skill.get_max_rank() > 1:
			skill_ranks[skill.id] = 1
	recalc_stats()
	core_shards_changed.emit(CoreShards.get_total())
	skills_changed.emit()
	return true
#endregion

#region - METAL & GEM CUBES
func is_metal(cube_type: CubeTypeData) -> bool:
	return cube_type != null and cube_type.family == CubeTypeData.Family.METAL

func is_gem(cube_type: CubeTypeData) -> bool:
	return cube_type != null and cube_type.family == CubeTypeData.Family.GEM

func is_rare(cube_type: CubeTypeData) -> bool:
	return is_metal(cube_type) or is_gem(cube_type)

func get_unlocked_tiers(skill: SkillNodeData, tiers: Array[CubeTypeData], tier_upgrade: UpgradeData) -> Array[CubeTypeData]:
	#the perk unlocks the lowest tier, and each level of its tier upgrade adds the next one
	if not has_skill(skill):
		return []
	return tiers.slice(0, mini(1 + get_level(tier_upgrade), tiers.size()))

func get_unlocked_metals() -> Array[CubeTypeData]:
	return get_unlocked_tiers(METAL_SKILL, METAL_TIERS, METAL_TIER_UPGRADE)

func get_unlocked_gems() -> Array[CubeTypeData]:
	return get_unlocked_tiers(GEM_SKILL, GEM_TIERS, GEM_TIER_UPGRADE)

func get_midas_chance() -> float:
	var rank := get_skill_rank(MIDAS_TOUCH_SKILL)
	return MIDAS_CHANCES[mini(rank, MIDAS_CHANCES.size()) - 1] if rank > 0 else 0.0

func get_rollable_rare_types() -> Array[CubeTypeData]:
	#the rare cubes a new cube can turn out as, rarest first: unlocked gems, then unlocked metals
	var types: Array[CubeTypeData] = []
	types.append_array(get_unlocked_metals())
	types.append_array(get_unlocked_gems())
	types.reverse()
	return types

func get_motherlode_types() -> Array[CubeTypeData]:
	#Gold, Iridium and the gems, if unlocked. Kept without them (through Reliquary), Motherlode falls back
	#to whatever metals you have, so it always does something when you have any rare cube
	var types: Array[CubeTypeData] = []
	var unlocked := get_rollable_rare_types()
	for cube_type in MOTHERLODE_TYPES:
		if cube_type in unlocked:
			types.append(cube_type)
	return types if not types.is_empty() else unlocked

func get_rare_chance(cube_type: CubeTypeData) -> float:
	#how likely a new cube is to be this type: its base chance, times Metal or Gem Chance, times Prospecting
	var mult := metal_chance_mult if is_metal(cube_type) else gem_chance_mult
	if has_skill(PROSPECTING_SKILL):
		mult *= PROSPECTING_MULT
	return cube_type.base_chance * mult

func pick_weighted_type(types: Array[CubeTypeData]) -> CubeTypeData:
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

func get_type_hp_mult(cube_type: CubeTypeData) -> float:
	#Smelting: metal and gem cubes are easier to break
	if is_rare(cube_type) and has_skill(SMELTING_SKILL):
		return cube_type.hp_mult * SMELTING_HP_MULT
	return cube_type.hp_mult

func get_rare_payout_mult(cube_type: CubeTypeData) -> float:
	#Metal Payout and Gem Payout
	if is_metal(cube_type):
		return 1.0 + metal_payout_bonus
	if is_gem(cube_type):
		return 1.0 + gem_payout_bonus
	return 1.0

func get_core_type() -> CubeTypeData:
	#Golden Core: the core's type, a step up the ladder per rank (Copper to Diamond); null without it
	var rank := mini(get_skill_rank(GOLDEN_CORE_SKILL), CUBE_LADDER.size())
	return CUBE_LADDER[rank - 1] if rank > 0 else null
#endregion

#region - RUN LOOP
func get_max_grid_size() -> int:
	return run_number * 2 + 1

func get_run_shards(run: int) -> int:
	#a finished run pays its number in Core Shards, plus Offering's and Siphon's bonuses
	var shards := run
	if has_skill(OFFERING_SKILL):
		shards += OFFERING_SHARDS
	#Siphon
	shards += int(get_radiation_perk_value(SIPHON_PERK))
	#Zealot Drones dive into the core for one more each
	shards += Drones.get_owned(Drones.ZEALOT)
	return shards * DEBUG_SHARDS_MULT

func complete_run() -> void:
	#pays this black hole's shards and rolls the three offered at the next Continue
	run_waiting = true
	var mix := CoreShards.get_run_mix()
	CoreShards.add(mix)
	var earned := CoreShards.sum(mix)
	cycle_shards_earned += earned
	choice_seed = randi()
	core_shards_changed.emit(CoreShards.get_total())
	run_completed.emit(earned)

func abandon_run() -> void:
	run_waiting = true
	run_abandoned = true
	run_completed.emit(0)

func start_next_run(lean: int = -1) -> void:
	#lean is the black hole picked at Continue; -1 (Auto-Continue, offline time) picks one at random
	if not run_abandoned:
		run_number += 1
	choose_black_hole(lean)
	run_waiting = false
	run_abandoned = false
	run_started.emit()

func choose_black_hole(lean: int) -> void:
	run_lean = CoreShards.get_random_lean() if lean < 0 else lean as CoreShards.Kind
	run_seed = CoreShards.get_choice_seed(run_lean)

func set_grid_progress(size: int, layer: int) -> void:
	current_grid_size = size
	current_layer = layer
#endregion

#region - COLLAPSE
func can_collapse() -> bool:
	return run_waiting and run_number >= COLLAPSE_MIN_RUN

func get_collapse_reward() -> int:
	var reward := sqrt(float(cycle_shards_earned))
	if has_skill(HALLOWED_RADIATION_SKILL):
		reward *= HALLOWED_RADIATION_MULT
	return floori(reward)

func get_kept_perks() -> Array[SkillNodeData]:
	#owned perks that survive a Collapse on their own (Religious and Religious + Militant bridges)
	var kept: Array[SkillNodeData] = []
	for skill in all_skills:
		if skill.is_kept_through_collapse() and has_skill(skill):
			kept.append(skill)
	return kept

func get_base_kept_ids() -> Array[StringName]:
	#what a Collapse keeps before any Reliquary: Religious and bridge perks, and Clicker Drone with Faithful Drones
	var kept: Array[StringName] = []
	for skill in get_kept_perks():
		kept.append(skill.id)
	if has_skill(FAITHFUL_DRONES_SKILL) and not kept.has(CLICKER_DRONE_SKILL.id):
		kept.append(CLICKER_DRONE_SKILL.id)
	return kept

func get_reliquary_options(reliquary: int, kept: Array[StringName]) -> Array[SkillNodeData]:
	#owned Militant or Economic perks within this Reliquary's tiers that aren't kept already
	#(by the base perks or the Reliquaries below it). Their prerequisites don't need to be kept
	var options: Array[SkillNodeData] = []
	var tiers := RELIQUARY_TIERS[reliquary]
	for skill in all_skills:
		if skill.tier < tiers.x or skill.tier > tiers.y:
			continue
		if skill.is_bridge() or skill.is_kept_through_collapse() or not has_skill(skill):
			continue
		if kept.has(skill.id):
			continue
		options.append(skill)
	return options

func get_kept_credit_fraction() -> float:
	#the share of credits a Collapse keeps: Coffers at its current rank plus Dormant Shards' Purple, at most all of them
	var fraction := get_dormant_bonus(CoreShards.Kind.PURPLE)
	var rank := get_skill_rank(COFFERS_SKILL)
	if rank > 0:
		fraction += COFFERS_FRACTIONS[mini(rank, COFFERS_FRACTIONS.size()) - 1]
	return minf(fraction, 1.0)

func get_kept_credits() -> float:
	#the credits a Collapse keeps (Coffers and Dormant Shards)
	return credits * get_kept_credit_fraction()

func collapse(reliquary_picks: Array[StringName] = []) -> void:
	if not can_collapse():
		return
	#work out everything that stays before anything is reset
	var kept_skills := get_base_kept_ids()
	#reliquary_picks holds one perk id per Reliquary, lowest first; each is checked against what's kept below it
	for i in mini(RELIQUARY_SKILLS.size(), reliquary_picks.size()):
		if not has_skill(RELIQUARY_SKILLS[i]):
			continue
		for skill in get_reliquary_options(i, kept_skills):
			if skill.id == reliquary_picks[i]:
				kept_skills.append(skill.id)
				break
	var kept_credits := get_kept_credits()
	var kept_drones := Drones.get_kept_counts(kept_skills)

	var reward := get_collapse_reward()
	radiation += reward
	lifetime_radiation += reward
	collapse_count += 1

	credits = kept_credits
	core_shards = [0, 0, 0]
	cycle_shards_earned = 0
	upgrade_levels.clear()
	drone_counts = kept_drones
	free_drone_sold = false
	unlocked_skills = kept_skills
	#ranks only stay for the perks that stay
	for id in skill_ranks.keys():
		if id not in kept_skills:
			skill_ranks.erase(id)
	run_number = 1
	if has_skill(PILGRIMAGE_SKILL):
		#Pilgrimage skips the first runs, but still pays their Core Shards
		for run in range(1, PILGRIMAGE_START_RUN):
			CoreShards.add(CoreShards.get_mix(run, CoreShards.get_random_lean(), randi()))
		cycle_shards_earned = CoreShards.get_total()
		run_number = PILGRIMAGE_START_RUN
	#you stay in the galaxy to spend the new Radiation; Continue then offers black holes for the
	#first run, which is played as if abandoned (run_number doesn't go up)
	choice_seed = randi()
	run_waiting = true
	run_abandoned = true
	current_grid_size = 0
	current_layer = -1
	recalc_stats()

	credits_changed.emit(credits)
	core_shards_changed.emit(CoreShards.get_total())
	radiation_changed.emit(radiation)
	upgrades_changed.emit()
	skills_changed.emit()
	collapsed.emit()
#endregion

#region - SAVE DATA
func to_save_data() -> Dictionary:
	return {
		"credits": credits,
		"core_shards": core_shards,
		"run_lean": run_lean,
		"run_seed": run_seed,
		"choice_seed": choice_seed,
		"run_number": run_number,
		"run_waiting": run_waiting,
		"run_abandoned": run_abandoned,
		"collapse_count": collapse_count,
		"radiation": radiation,
		"lifetime_radiation": lifetime_radiation,
		"cycle_shards_earned": cycle_shards_earned,
		"upgrade_levels": upgrade_levels,
		"drone_counts": drone_counts,
		"free_drone_sold": free_drone_sold,
		"cap_raises": cap_raises,
		"radiation_perks": radiation_perk_levels,
		"bulk_amount": bulk_amount,
		"unlocked_skills": unlocked_skills,
		"skill_ranks": skill_ranks,
		"stats_open": stats_open,
		"stats_closed_sections": stats_closed_sections,
		"reliquary_memory": reliquary_memory,
		"current_grid_size": current_grid_size,
		"current_layer": current_layer,
	}

func load_save_data(data: Dictionary) -> void:
	# Saves from before the Credits rename stored credits as "gold".
	credits = float(data.get("credits", data.get("gold", 0.0)))
	core_shards = CoreShards.from_save(data.get("core_shards", 0))
	run_lean = int(data.get("run_lean", CoreShards.get_random_lean())) as CoreShards.Kind
	run_seed = int(data.get("run_seed", randi()))
	choice_seed = int(data.get("choice_seed", randi()))
	run_number = int(data.get("run_number", 1))
	run_waiting = bool(data.get("run_waiting", false))
	run_abandoned = bool(data.get("run_abandoned", false))
	collapse_count = int(data.get("collapse_count", 0))
	radiation = int(data.get("radiation", 0))
	# Saves from before Radiation could be spent: everything earned is still unspent.
	lifetime_radiation = int(data.get("lifetime_radiation", radiation))
	# Saves from before Collapse existed: assume every run so far paid its shards (1 + 2 + ... + run).
	@warning_ignore("integer_division")
	var shards_so_far := run_number * (run_number + 1) / 2
	cycle_shards_earned = int(data.get("cycle_shards_earned", shards_so_far))

	# Saves from before the Metal and Gem rework: renamed upgrades and perks move to their new ids.
	upgrade_levels.clear()
	var levels: Dictionary = data.get("upgrade_levels", {})
	for id in levels:
		upgrade_levels[RENAMED_UPGRADES.get(StringName(id), StringName(id))] = int(levels[id])

	# Saves from before drone types bought drones as a shop upgrade: they're all Basic Drones now.
	drone_counts.clear()
	var drones: Dictionary = data.get("drone_counts", {Drones.BASIC.id: upgrade_levels.get(BUY_DRONE_UPGRADE.id, 0)})
	for id in drones:
		drone_counts[StringName(id)] = int(drones[id])
	upgrade_levels.erase(BUY_DRONE_UPGRADE.id)
	free_drone_sold = bool(data.get("free_drone_sold", false))

	cap_raises.clear()
	var raises: Dictionary = data.get("cap_raises", {})
	for id in raises:
		cap_raises[RENAMED_UPGRADES.get(StringName(id), StringName(id))] = int(raises[id])

	radiation_perk_levels.clear()
	var perks: Dictionary = data.get("radiation_perks", {})
	for id in perks:
		radiation_perk_levels[StringName(id)] = int(perks[id])
	bulk_amount = int(data.get("bulk_amount", 1))
	if bulk_amount not in BULK_AMOUNTS:
		bulk_amount = 1

	unlocked_skills.clear()
	skill_ranks.clear()
	var ranks: Dictionary = data.get("skill_ranks", {})
	for id in ranks:
		skill_ranks[StringName(id)] = int(ranks[id])
	# Saves from before Coffers (they have no skill ranks): Tithe I-III become Coffers ranks 1-3,
	# and "tithe" is now the passive-income perk, so it can't be read as an id there.
	var from_before_coffers := not data.has("skill_ranks")
	var old_tithe_rank := 0
	for id in data.get("unlocked_skills", []):
		var skill_id := StringName(id)
		if from_before_coffers and skill_id in OLD_TITHE_IDS:
			old_tithe_rank = maxi(old_tithe_rank, OLD_TITHE_IDS.find(skill_id) + 1)
			continue
		skill_id = RENAMED_SKILLS.get(skill_id, skill_id)
		if REMOVED_SKILLS.has(skill_id):
			refund_removed_skill(skill_id)
		elif skill_id not in unlocked_skills:
			unlocked_skills.append(skill_id)
	if old_tithe_rank > 0:
		unlocked_skills.append(COFFERS_SKILL.id)
		skill_ranks[COFFERS_SKILL.id] = old_tithe_rank
	# Saves from before Crusading Swarm: the old Eternal Swarm now sits on top of it, so grant it too.
	if has_skill(ETERNAL_SWARM_SKILL) and not has_skill(CRUSADING_SWARM_SKILL):
		unlocked_skills.append(CRUSADING_SWARM_SKILL.id)
	# Saves from before Golden Core had ranks: its old 4 shards buy ranks 1 and 2 (a Silver core).
	if has_skill(GOLDEN_CORE_SKILL) and not skill_ranks.has(GOLDEN_CORE_SKILL.id):
		skill_ranks[GOLDEN_CORE_SKILL.id] = 2

	stats_open = bool(data.get("stats_open", true))
	stats_closed_sections.clear()
	for section in data.get("stats_closed_sections", []):
		stats_closed_sections.append(str(section))
	reliquary_memory.clear()
	for id in data.get("reliquary_memory", []):
		reliquary_memory.append(RENAMED_SKILLS.get(StringName(str(id)), StringName(str(id))))

	current_grid_size = int(data.get("current_grid_size", 0))
	current_layer = int(data.get("current_layer", -1))

	# Offline time always counts as Auto-Continue: a run left waiting starts the next one.
	if run_waiting:
		if not run_abandoned:
			run_number += 1
		choose_black_hole(-1)
		run_waiting = false
		run_abandoned = false
		current_grid_size = 0
		current_layer = -1

	resume_pending = current_grid_size > 0
	recalc_stats()

func refund_removed_skill(skill_id: StringName) -> void:
	#a save that owns a perk taken out of the game gets its Core Shards back, half in Red and half in Yellow
	var cost: int = REMOVED_SKILLS[skill_id]
	core_shards[CoreShards.Kind.RED] += ceili(cost / 2.0)
	core_shards[CoreShards.Kind.YELLOW] += floori(cost / 2.0)
	skill_ranks.erase(skill_id)
#endregion

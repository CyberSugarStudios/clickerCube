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
#a Collapse reset the run (Prestige.collapse emits it, which Godot doesn't count as a use here)
@warning_ignore("unused_signal")
signal collapsed
#the Big Bang reset everything but achievements (Prestige.big_bang emits it)
@warning_ignore("unused_signal")
signal big_banged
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

#region - CONSTS: EXPLOSIVE CUBES
const BASE_EXPLOSIVE_CHANCE: float = 0.02
const BASE_EXPLOSION_DAMAGE_MULT: float = 5.0
#an Explosive Cube's blast hits every cube in its layer within this many cubes of it (a round reach, see
#GridBlasts.get_reach), in bands that take less the further out they are (GridBlasts.BAND_SHARES)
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
#Hatching (a Cosmic Perk): how many of the Basic Drones in drone_counts Gem Cubes hatched (they sell for nothing)
var hatched_drones: int = 0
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
var bounty_mult: float = RareCubes.BOUNTY_MULT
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

	metal_chance_mult = 1.0 + get_level(RareCubes.METAL_CHANCE_UPGRADE) * RareCubes.METAL_CHANCE_UPGRADE.effect_per_level
	gem_chance_mult = 1.0 + get_level(RareCubes.GEM_CHANCE_UPGRADE) * RareCubes.GEM_CHANCE_UPGRADE.effect_per_level
	metal_payout_bonus = get_level(RareCubes.METAL_PAYOUT_UPGRADE) * RareCubes.METAL_PAYOUT_UPGRADE.effect_per_level
	gem_payout_bonus = get_level(RareCubes.GEM_PAYOUT_UPGRADE) * RareCubes.GEM_PAYOUT_UPGRADE.effect_per_level
	bounty_mult = RareCubes.BOUNTY_MULT + get_level(RareCubes.BOUNTY_PAYOUT_UPGRADE) * RareCubes.BOUNTY_PAYOUT_UPGRADE.effect_per_level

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
	var mult := get_radiation_mult() * Achievements.get_credit_mult()
	if has_skill(RareCubes.APPRAISAL_SKILL):
		mult *= RareCubes.APPRAISAL_MULT
	if has_skill(RareCubes.SPOILS_OF_WAR_SKILL):
		mult *= 1.0 + RareCubes.SPOILS_PER_DRONE * Drones.get_total()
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
	Achievements.add(Achievements.CREDITS_EARNED, earned)
	CosmicPerks.note_earned(earned)
	if track:
		LiveStats.credits.add(earned)
	credits_dirty = true
	return earned

func roll_crit() -> bool:
	return randf() < crit_chance

func get_click_damage(is_crit: bool) -> float:
	#Hive Mind (a Cosmic Perk) adds to clicks only, not to the drone hits built on click damage
	var damage := click_damage * CosmicPerks.get_hive_mind_mult()
	return damage * crit_mult if is_crit else damage

func roll_click_crit(extra_chance: float = 0.0) -> bool:
	#Static Charge: every Nth click hit is a sure crit (Echo's extra hits count); otherwise a normal roll at
	#get_click_crit_chance
	click_hits_landed += 1
	var every := int(get_radiation_perk_value(STATIC_CHARGE_PERK))
	if every > 0 and click_hits_landed % every == 0:
		return true
	return randf() < get_click_crit_chance(extra_chance)

func get_click_crit_chance(extra_chance: float = 0.0) -> float:
	#a click hit's crit chance: yours, Hot Streak's (a Cosmic Perk) on top, and extra_chance (Four-Leaf Clover).
	#It can pass 100%, which Overcrit uses
	return crit_chance + CosmicPerks.get_click_crit_bonus() + extra_chance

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
	#Bargain Bin and Insider Trading (Cosmic Perks) cut the next level of the upgrade they pick
	if level == get_level(upgrade):
		cost *= ShopPerks.get_discount(upgrade)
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
		if GameSave.RENAMED_SKILLS.has(skill.id):
			push_warning("%s is an old perk file, replaced by %s. Delete it from %s" % [file_name, GameSave.RENAMED_SKILLS[skill.id], SKILLS_DIR])
			continue
		if GameSave.REMOVED_SKILLS.has(skill.id):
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
	CosmicPerks.add_hoard(mix)
	CoreShards.add(mix)
	var earned := CoreShards.sum(mix)
	cycle_shards_earned += earned
	choice_seed = randi()
	Achievements.add(Achievements.CORES)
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

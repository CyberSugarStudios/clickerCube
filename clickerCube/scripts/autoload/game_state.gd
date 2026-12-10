extends Node

#region - SIGNALS
signal credits_changed(new_amount: float)
signal upgrades_changed
signal core_shards_changed(new_amount: int)
signal run_completed(shards_earned: int)
signal run_started
signal skills_changed
signal radiation_changed(new_amount: int)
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
const DRONE_SPLASH_INTERVAL_MULT: float = 1.5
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
#a burning cube takes this share of the igniting hit's damage every second
const BURN_DPS_FRACTION: float = 0.5
const BURN_DURATION: float = 6.0
const BURN_TICK: float = 0.5
#chance on each burn tick to set one touching cube on fire
const BURN_SPREAD_CHANCE: float = 0.08
#Incendiary Drones burn at this share of a click burn's damage and spread chance
const DRONE_BURN_MULT: float = 0.5
#Scorched Earth: burning cubes pay this much more
const SCORCHED_EARTH_MULT: float = 1.25
#endregion

#region - CONSTS: METAL CUBES
const BASE_COPPER_CHANCE: float = 0.08
const BASE_SILVER_CHANCE: float = 0.04
const BASE_GOLD_CUBE_CHANCE: float = 0.015
#Copper, Silver and Gold Bursts: those cubes explode like Explosive Cubes and pay this much more
const BURST_CREDITS_MULT: float = 1.5
const COPPER_SKILL: SkillNodeData = preload("res://resources/skills/copper_cubes.tres")
const SILVER_SKILL: SkillNodeData = preload("res://resources/skills/silver_cubes.tres")
const GOLD_CUBE_SKILL: SkillNodeData = preload("res://resources/skills/gold_cubes.tres")
const COPPER_BURST_SKILL: SkillNodeData = preload("res://resources/skills/copper_bursts.tres")
const SILVER_BURST_SKILL: SkillNodeData = preload("res://resources/skills/silver_bursts.tres")
const GOLDEN_BURST_SKILL: SkillNodeData = preload("res://resources/skills/gold_explode.tres")
const PROSPECTING_SKILL: SkillNodeData = preload("res://resources/skills/prospecting.tres")
const BOUNTY_SKILL: SkillNodeData = preload("res://resources/skills/bounty.tres")
const SMELTING_SKILL: SkillNodeData = preload("res://resources/skills/smelting.tres")
const APPRAISAL_SKILL: SkillNodeData = preload("res://resources/skills/appraisal.tres")
const GOLD_PLATING_SKILL: SkillNodeData = preload("res://resources/skills/gold_plating.tres")
const SPOILS_OF_WAR_SKILL: SkillNodeData = preload("res://resources/skills/spoils_of_war.tres")
const PROSPECTING_MULT: float = 1.5
const BOUNTY_MULT: float = 5.0
const SMELTING_HP_MULT: float = 0.7
const APPRAISAL_MULT: float = 1.25
const GOLD_PLATING_CHANCE: float = 0.5
const SPOILS_PER_DRONE: float = 0.02
const COPPER_TYPE: CubeTypeData = preload("res://resources/cube_types/copper.tres")
const SILVER_TYPE: CubeTypeData = preload("res://resources/cube_types/silver.tres")
const GOLDEN_TYPE: CubeTypeData = preload("res://resources/cube_types/golden.tres")
const GOLD_CHANCE_UPGRADE: UpgradeData = preload("res://resources/upgrades/gold_cube_chance.tres")
const GOLD_PAYOUT_UPGRADE: UpgradeData = preload("res://resources/upgrades/gold_cube_payout.tres")
#endregion

#region - CONSTS: EXPLOSIVE CUBES
const BASE_EXPLOSIVE_CHANCE: float = 0.02
const BASE_EXPLOSION_DAMAGE_MULT: float = 5.0
const BASE_EXPLOSION_RADIUS: int = 1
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
const TITHE_SKILL: SkillNodeData = preload("res://resources/skills/tithe.tres")
const TITHE_II_SKILL: SkillNodeData = preload("res://resources/skills/tithe_ii.tres")
const TITHE_III_SKILL: SkillNodeData = preload("res://resources/skills/tithe_iii.tres")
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
const LONG_VIGIL_HOURS: float = 2.0
const LONG_VIGIL_EFFICIENCY: float = 0.1
#each Tithe keeps this share of your credits through a Collapse; the highest one you own counts
const TITHE_SKILLS: Array[SkillNodeData] = [TITHE_SKILL, TITHE_II_SKILL, TITHE_III_SKILL]
const TITHE_FRACTIONS: Array[float] = [0.05, 0.25, 0.5]
#each Reliquary keeps one Militant or Economic perk from its own band of tiers (min, max).
#A pick from Reliquary II or III must build on a perk that is also kept, at the top of the band below
const RELIQUARY_SKILLS: Array[SkillNodeData] = [RELIQUARY_SKILL, RELIQUARY_II_SKILL, RELIQUARY_III_SKILL]
const RELIQUARY_TIERS: Array[Vector2i] = [Vector2i(1, 3), Vector2i(4, 6), Vector2i(7, 9)]
const OFFERING_SHARDS: int = 1
const PILGRIMAGE_START_RUN: int = 3
const HALLOWED_RADIATION_MULT: float = 1.25
const ZEALOTRY_PER_COLLAPSE: float = 0.02
const ZEALOTRY_MAX: float = 0.4
const MERC_CRIT_SHARE: float = 0.5
const MERC_MIN_CRIT_MULT: float = 2.0
const BULK_DISCOUNT_MULT: float = 0.9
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
var core_shards: int = 0
var run_number: int = 1
var run_waiting: bool = false
var run_abandoned: bool = false
var collapse_count: int = 0
var radiation: int = 0
var lifetime_radiation: int = 0
var cycle_shards_earned: int = 0
var upgrade_levels: Dictionary[StringName, int] = {}
#how many times Radiation raised each upgrade's cap; survives Collapse
var cap_raises: Dictionary[StringName, int] = {}
var unlocked_skills: Array[StringName] = []
var current_grid_size: int = 0
var current_layer: int = -1
#endregion

#region - VARS: RUNTIME ONLY (not saved)
var resume_pending: bool = false
var offline_seconds: float = 0.0
var credits_dirty: bool = false
#every perk in SKILLS_DIR, loaded at startup, so adding a perk is just adding a resource
var all_skills: Array[SkillNodeData] = []
var skills_by_id: Dictionary[StringName, SkillNodeData] = {}
#endregion

#region - VARS: STATS (set by recalc_stats)
var click_damage: float = 1.0
var crit_chance: float = 0.05
var crit_mult: float = 2.0
var splash_fraction: float = BASE_SPLASH_FRACTION
var drone_damage_mult: float = BASE_DRONE_DAMAGE_MULT
var drone_click_interval: float = BASE_DRONE_CLICK_INTERVAL
var gold_cube_chance: float = BASE_GOLD_CUBE_CHANCE
var gold_payout_bonus: float = 0.0
var explosive_chance: float = BASE_EXPLOSIVE_CHANCE
var explosion_damage_mult: float = BASE_EXPLOSION_DAMAGE_MULT
var explosion_radius: int = BASE_EXPLOSION_RADIUS
var offline_cap_hours: float = BASE_OFFLINE_HOURS
#endregion

func _ready() -> void:
	if DEBUG_CREDITS_MULT > 1.0:
		push_warning("DEBUG_CREDITS_MULT is %s" % DEBUG_CREDITS_MULT)
	if DEBUG_SHARDS_MULT > 1:
		push_warning("DEBUG_SHARDS_MULT is %s" % DEBUG_SHARDS_MULT)
	load_skill_catalog()
	if OS.is_debug_build():
		warn_extra_prereqs()
	recalc_stats()

func _process(_delta: float) -> void:
	if credits_dirty:
		credits_dirty = false
		credits_changed.emit(credits)

#region - STATS
func recalc_stats() -> void:
	click_damage = (BASE_CLICK_DAMAGE + get_level(CLICK_DAMAGE_UPGRADE) * CLICK_DAMAGE_UPGRADE.effect_per_level) * get_radiation_mult() * get_zealotry_mult()
	crit_chance = BASE_CRIT_CHANCE + get_level(CRIT_CHANCE_UPGRADE) * CRIT_CHANCE_UPGRADE.effect_per_level
	crit_mult = BASE_CRIT_MULT + get_level(CRIT_MULT_UPGRADE) * CRIT_MULT_UPGRADE.effect_per_level
	splash_fraction = BASE_SPLASH_FRACTION + get_level(SPLASH_UPGRADE) * SPLASH_UPGRADE.effect_per_level

	drone_damage_mult = minf(BASE_DRONE_DAMAGE_MULT + get_level(DRONE_DAMAGE_UPGRADE) * DRONE_DAMAGE_UPGRADE.effect_per_level, MAX_DRONE_DAMAGE_MULT)
	drone_click_interval = BASE_DRONE_CLICK_INTERVAL / (1.0 + get_level(DRONE_SPEED_UPGRADE) * DRONE_SPEED_UPGRADE.effect_per_level)
	if has_skill(DRONE_SPLASH_SKILL):
		drone_click_interval *= DRONE_SPLASH_INTERVAL_MULT

	gold_cube_chance = BASE_GOLD_CUBE_CHANCE + get_level(GOLD_CHANCE_UPGRADE) * GOLD_CHANCE_UPGRADE.effect_per_level
	gold_payout_bonus = get_level(GOLD_PAYOUT_UPGRADE) * GOLD_PAYOUT_UPGRADE.effect_per_level

	explosive_chance = BASE_EXPLOSIVE_CHANCE + get_level(EXPLOSIVE_CHANCE_UPGRADE) * EXPLOSIVE_CHANCE_UPGRADE.effect_per_level
	explosion_damage_mult = BASE_EXPLOSION_DAMAGE_MULT + get_level(EXPLOSIVE_DAMAGE_UPGRADE) * EXPLOSIVE_DAMAGE_UPGRADE.effect_per_level
	explosion_radius = BASE_EXPLOSION_RADIUS + int(get_level(EXPLOSIVE_RADIUS_UPGRADE) * EXPLOSIVE_RADIUS_UPGRADE.effect_per_level)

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
		mult *= 1.0 + SPOILS_PER_DRONE * get_drone_count()
	return mult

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
func add_credits(amount: float) -> float:
	var earned := amount * get_credit_mult() * DEBUG_CREDITS_MULT
	credits += earned
	credits_dirty = true
	return earned

func roll_crit() -> bool:
	return randf() < crit_chance

func get_click_damage(is_crit: bool) -> float:
	return click_damage * crit_mult if is_crit else click_damage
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

func get_upgrade_cost(upgrade: UpgradeData) -> float:
	var cost := upgrade.get_cost(get_level(upgrade))
	if has_skill(BULK_DISCOUNT_SKILL):
		cost *= BULK_DISCOUNT_MULT
	return cost

func try_buy(upgrade: UpgradeData) -> bool:
	if upgrade.required_skill and not has_skill(upgrade.required_skill):
		return false
	if is_upgrade_maxed(upgrade):
		return false
	var level := get_level(upgrade)
	var cost := get_upgrade_cost(upgrade)
	if credits < cost:
		return false
	credits -= cost
	upgrade_levels[upgrade.id] = level + 1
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
		if skills_by_id.has(skill.id):
			push_warning("Two perks share the id %s, skipping %s" % [skill.id, file_name])
			continue
		all_skills.append(skill)
		skills_by_id[skill.id] = skill

func warn_extra_prereqs() -> void:
	#every prereq draws a line in the galaxy tree, so a perk only lists what another of its prereqs doesn't already need
	for skill in all_skills:
		for required: SkillNodeData in skill.prereqs:
			for other: SkillNodeData in skill.prereqs:
				if other.id != required.id and needs_skill(other, required):
					push_warning("%s doesn't need to list %s: %s already requires it" % [skill.id, required.id, other.id])

func needs_skill(skill: SkillNodeData, required: SkillNodeData) -> bool:
	#true if `required` is anywhere below `skill` in the tree
	for prereq: SkillNodeData in skill.prereqs:
		if prereq.id == required.id or needs_skill(prereq, required):
			return true
	return false

func has_skill(skill: SkillNodeData) -> bool:
	return skill.id in unlocked_skills

func prereqs_met(skill: SkillNodeData) -> bool:
	#kept perks count right away; Reliquary only lets you keep perks whose chain below is kept too
	for required: SkillNodeData in skill.prereqs:
		if not has_skill(required):
			return false
	return true

func can_buy_skill(skill: SkillNodeData) -> bool:
	return not has_skill(skill) and prereqs_met(skill) and core_shards >= skill.cost

func try_buy_skill(skill: SkillNodeData) -> bool:
	if not can_buy_skill(skill):
		return false
	core_shards -= skill.cost
	unlocked_skills.append(skill.id)
	recalc_stats()
	core_shards_changed.emit(core_shards)
	skills_changed.emit()
	return true
#endregion

#region - DRONES
func get_drone_tether_count() -> int:
	#Dual, Tri and Quad-Tethers: one more beam (and hit) per drone click each
	if has_skill(QUAD_TETHERS_SKILL):
		return 4
	if has_skill(TRI_TETHERS_SKILL):
		return 3
	return 2 if has_skill(DUAL_TETHERS_SKILL) else 1

func get_drone_count() -> int:
	if not has_skill(CLICKER_DRONE_SKILL):
		return 0
	return 1 + get_level(BUY_DRONE_UPGRADE)

func get_drone_damage(is_crit: bool = false) -> float:
	var damage := click_damage * drone_damage_mult
	return damage * get_drone_crit_mult() if is_crit else damage

func roll_drone_crit() -> bool:
	#drones only crit with Mercenary Contracts, at half your crit chance
	return has_skill(MERC_CONTRACTS_SKILL) and randf() < crit_chance * MERC_CRIT_SHARE

func get_drone_crit_mult() -> float:
	#half your crit multiplier, but never below x2
	return maxf(crit_mult * MERC_CRIT_SHARE, MERC_MIN_CRIT_MULT)

func get_drone_average_damage() -> float:
	#the average damage of one drone click including crits and every tether, for offline earnings
	var damage := get_drone_damage()
	if has_skill(MERC_CONTRACTS_SKILL):
		damage *= 1.0 + crit_chance * MERC_CRIT_SHARE * (get_drone_crit_mult() - 1.0)
	return damage * get_drone_tether_count()
#endregion

#region - METAL CUBES
func is_metal(cube_type: CubeTypeData) -> bool:
	return cube_type == COPPER_TYPE or cube_type == SILVER_TYPE or cube_type == GOLDEN_TYPE

func get_metal_chance_mult() -> float:
	#Prospecting: Copper, Silver and Golden Cubes show up more often
	return PROSPECTING_MULT if has_skill(PROSPECTING_SKILL) else 1.0

func get_type_hp_mult(cube_type: CubeTypeData) -> float:
	#Smelting: metal cubes are easier to break
	if is_metal(cube_type) and has_skill(SMELTING_SKILL):
		return cube_type.hp_mult * SMELTING_HP_MULT
	return cube_type.hp_mult

func has_burst_for(cube_type: CubeTypeData) -> bool:
	#Copper, Silver and Gold Bursts make those cubes explode like Explosive Cubes
	if cube_type == COPPER_TYPE:
		return has_skill(COPPER_BURST_SKILL)
	if cube_type == SILVER_TYPE:
		return has_skill(SILVER_BURST_SKILL)
	if cube_type == GOLDEN_TYPE:
		return has_skill(GOLDEN_BURST_SKILL)
	return false
#endregion

#region - RUN LOOP
func get_max_grid_size() -> int:
	return run_number * 2 + 1

func get_run_shards(run: int) -> int:
	#a finished run pays its number in Core Shards, plus Offering's bonus
	var shards := run
	if has_skill(OFFERING_SKILL):
		shards += OFFERING_SHARDS
	return shards * DEBUG_SHARDS_MULT

func complete_run() -> void:
	run_waiting = true
	var earned := get_run_shards(run_number)
	core_shards += earned
	cycle_shards_earned += earned
	core_shards_changed.emit(core_shards)
	run_completed.emit(earned)

func abandon_run() -> void:
	run_waiting = true
	run_abandoned = true
	run_completed.emit(0)

func start_next_run() -> void:
	if not run_abandoned:
		run_number += 1
	run_waiting = false
	run_abandoned = false
	run_started.emit()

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
	#owned Militant or Economic perks in this Reliquary's band that it may keep, given what's already kept
	#(the base perks plus the picks of the Reliquaries below it)
	var options: Array[SkillNodeData] = []
	var tiers := RELIQUARY_TIERS[reliquary]
	var below_top := RELIQUARY_TIERS[reliquary - 1].y if reliquary > 0 else 0
	for skill in all_skills:
		if skill.tier < tiers.x or skill.tier > tiers.y:
			continue
		if skill.is_bridge() or skill.is_kept_through_collapse() or not has_skill(skill):
			continue
		if kept.has(skill.id) or not builds_on_kept(skill, below_top, kept):
			continue
		options.append(skill)
	return options

func builds_on_kept(skill: SkillNodeData, below_top: int, kept: Array[StringName]) -> bool:
	#follows the prerequisites down to the first perk at or below the band below (tier 3 for Reliquary II,
	#tier 6 for Reliquary III); that perk must be kept. Reliquary I has no band below, so anything goes
	for required: SkillNodeData in skill.prereqs:
		if required.tier <= below_top:
			if not kept.has(required.id):
				return false
		elif not builds_on_kept(required, below_top, kept):
			return false
	return true

func get_tithe_skill() -> SkillNodeData:
	#the highest Tithe you own, or null
	for i in range(TITHE_SKILLS.size() - 1, -1, -1):
		if has_skill(TITHE_SKILLS[i]):
			return TITHE_SKILLS[i]
	return null

func get_tithe_credits() -> float:
	var tithe := get_tithe_skill()
	if tithe == null:
		return 0.0
	return credits * TITHE_FRACTIONS[TITHE_SKILLS.find(tithe)]

func get_kept_drone_count() -> int:
	#Eternal Swarm keeps every drone bought, Crusading Swarm keeps half (rounded up)
	var bought := get_level(BUY_DRONE_UPGRADE)
	if has_skill(ETERNAL_SWARM_SKILL):
		return bought
	if has_skill(CRUSADING_SWARM_SKILL):
		return ceili(bought / 2.0)
	return 0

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
	var kept_credits := get_tithe_credits()
	var kept_drones := get_kept_drone_count()

	var reward := get_collapse_reward()
	radiation += reward
	lifetime_radiation += reward
	collapse_count += 1

	credits = kept_credits
	core_shards = 0
	cycle_shards_earned = 0
	upgrade_levels.clear()
	if kept_drones > 0:
		upgrade_levels[BUY_DRONE_UPGRADE.id] = kept_drones
	unlocked_skills = kept_skills
	run_number = 1
	if has_skill(PILGRIMAGE_SKILL):
		#Pilgrimage skips the first runs, but still pays their Core Shards
		for run in range(1, PILGRIMAGE_START_RUN):
			core_shards += get_run_shards(run)
		cycle_shards_earned = core_shards
		run_number = PILGRIMAGE_START_RUN
	run_waiting = false
	run_abandoned = false
	current_grid_size = 0
	current_layer = -1
	recalc_stats()

	credits_changed.emit(credits)
	core_shards_changed.emit(core_shards)
	radiation_changed.emit(radiation)
	upgrades_changed.emit()
	skills_changed.emit()
	collapsed.emit()
	run_started.emit()
#endregion

#region - SAVE DATA
func to_save_data() -> Dictionary:
	return {
		"credits": credits,
		"core_shards": core_shards,
		"run_number": run_number,
		"run_waiting": run_waiting,
		"run_abandoned": run_abandoned,
		"collapse_count": collapse_count,
		"radiation": radiation,
		"lifetime_radiation": lifetime_radiation,
		"cycle_shards_earned": cycle_shards_earned,
		"upgrade_levels": upgrade_levels,
		"cap_raises": cap_raises,
		"unlocked_skills": unlocked_skills,
		"current_grid_size": current_grid_size,
		"current_layer": current_layer,
	}

func load_save_data(data: Dictionary) -> void:
	# Saves from before the Credits rename stored credits as "gold".
	credits = float(data.get("credits", data.get("gold", 0.0)))
	core_shards = int(data.get("core_shards", 0))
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

	upgrade_levels.clear()
	var levels: Dictionary = data.get("upgrade_levels", {})
	for id in levels:
		upgrade_levels[StringName(id)] = int(levels[id])

	cap_raises.clear()
	var raises: Dictionary = data.get("cap_raises", {})
	for id in raises:
		cap_raises[StringName(id)] = int(raises[id])

	unlocked_skills.clear()
	for id in data.get("unlocked_skills", []):
		unlocked_skills.append(StringName(id))
	# Saves from before Crusading Swarm: the old Eternal Swarm now sits on top of it, so grant it too.
	if has_skill(ETERNAL_SWARM_SKILL) and not has_skill(CRUSADING_SWARM_SKILL):
		unlocked_skills.append(CRUSADING_SWARM_SKILL.id)

	current_grid_size = int(data.get("current_grid_size", 0))
	current_layer = int(data.get("current_layer", -1))

	# Offline time always counts as Auto-Continue: a run left waiting starts the next one.
	if run_waiting:
		if not run_abandoned:
			run_number += 1
		run_waiting = false
		run_abandoned = false
		current_grid_size = 0
		current_layer = -1

	resume_pending = current_grid_size > 0
	recalc_stats()
#endregion

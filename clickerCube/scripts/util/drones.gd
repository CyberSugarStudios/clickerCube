extends RefCounted
class_name Drones
#drones come in types (DroneTypeData), bought and sold in the shop's Drones menu. Clicker Drone gives one free
#Basic Drone, and its perks unlock the other types. GameState.drone_counts holds how many of each were bought.
#Every type shares one price curve (Buy Drone's) that rises with each drone bought, times the type's price_mult;
#selling gives back half of what the last drone cost (more with Resale Value). The free drone sells last, for
#nothing, and comes back at the next Collapse. Everything here is static

#region - CONSTS
const BASIC: DroneTypeData = preload("res://resources/drone_types/basic.tres")
const INCENDIARY: DroneTypeData = preload("res://resources/drone_types/incendiary.tres")
const EXPLOSIVE: DroneTypeData = preload("res://resources/drone_types/explosive.tres")
const MERCHANT: DroneTypeData = preload("res://resources/drone_types/merchant.tres")
const ZEALOT: DroneTypeData = preload("res://resources/drone_types/zealot.tres")
#in the order the Drones menu lists them
const TYPES: Array[DroneTypeData] = [BASIC, INCENDIARY, EXPLOSIVE, MERCHANT, ZEALOT]
#selling gives back this share of what the last drone cost, before Resale Value
const SELL_REFUND: float = 0.5
#Merchant Drones: seconds for their first step up the ladder (plain to Copper), and how many times longer each
#next step takes (3 s to Copper ... about 77 s Ruby to Diamond, 3.75 min in all), before Drone Click Rate speeds them up
const MERCHANT_FIRST_STEP: float = 3.0
const MERCHANT_STEP_GROWTH: float = 1.5
#Merchant Drones on the core: each of their beams adds this share to the credits it pays
const MERCHANT_APPRAISAL: float = 0.1
#Lapidary: Merchant Drones polish Gem Cubes, one polish click per this many seconds of beam time, before Drone
#Click Rate speeds them up
const LAPIDARY_SKILL: SkillNodeData = preload("res://resources/skills/lapidary.tres")
const MERCHANT_POLISH_TIME: float = 1.0
#Zealot Drones: each one diving into the exposed core deals this share of its max HP (and adds 1 Core Shard to the run)
const ZEALOT_CORE_DAMAGE: float = 0.01
#cubes an Incendiary strafing run reaches before Drone Click Rate speeds drones up
const STRAFE_CUBES: int = 3
#an Incendiary Drone hovering over cubes burns them faster by this share of your crit multiplier (all of it with
#Mercenary Contracts). Its flames never crit
const FLAME_HOLD_SHARE: float = 0.5
#endregion

#region - COUNTS
static func has_drones() -> bool:
	return GameState.has_skill(GameState.CLICKER_DRONE_SKILL)

static func get_bought(type: DroneTypeData) -> int:
	return GameState.drone_counts.get(type.id, 0)

static func get_bought_total() -> int:
	var total := 0
	for type in TYPES:
		total += get_bought(type)
	return total

static func has_free_drone() -> bool:
	#Clicker Drone's free Basic Drone, until it's sold
	return has_drones() and not GameState.free_drone_sold

static func get_owned(type: DroneTypeData) -> int:
	#the ones bought, plus the free Basic Drone from Clicker Drone
	if not has_drones():
		return 0
	return get_bought(type) + (1 if type == BASIC and has_free_drone() else 0)

static func get_total() -> int:
	if not has_drones():
		return 0
	return get_bought_total() + (1 if has_free_drone() else 0)

static func is_unlocked(type: DroneTypeData) -> bool:
	return has_drones() and (type.required_skill == null or GameState.has_skill(type.required_skill))

static func has_other_types() -> bool:
	#any type besides Basic is unlocked, so the shop opens the Drones menu instead of just buying Basic Drones
	for type in TYPES:
		if type != BASIC and is_unlocked(type):
			return true
	return false
#endregion

#region - BUYING AND SELLING
static func get_price(type: DroneTypeData, bought_before: int) -> float:
	#what a drone of this type costs once `bought_before` drones (of any type) have been bought, with Bulk Discount
	return GameState.get_level_cost(GameState.BUY_DRONE_UPGRADE, bought_before) * type.price_mult

static func get_buy_count(type: DroneTypeData) -> int:
	#drones the next press buys: the shop's bulk amount, or with Max as many as you can afford
	#(at least 1, so there's a price to show)
	var amount := GameState.get_buy_amount()
	if amount != GameState.BULK_MAX:
		return amount
	var bought := get_bought_total()
	var count := 0
	var total := 0.0
	while count < GameState.BULK_MAX_LEVELS:
		total += get_price(type, bought + count)
		if total > GameState.credits:
			break
		count += 1
	return maxi(count, 1)

static func get_buy_cost(type: DroneTypeData, count: int) -> float:
	var bought := get_bought_total()
	var total := 0.0
	for i in count:
		total += get_price(type, bought + i)
	return total

static func can_buy(type: DroneTypeData) -> bool:
	#the next press of this type's Buy button would work
	return is_unlocked(type) and GameState.credits >= get_buy_cost(type, get_buy_count(type))

static func can_buy_any() -> bool:
	for type in TYPES:
		if can_buy(type):
			return true
	return false

static func buy(type: DroneTypeData) -> bool:
	if not can_buy(type):
		return false
	var count := get_buy_count(type)
	GameState.credits -= get_buy_cost(type, count)
	GameState.drone_counts[type.id] = get_bought(type) + count
	Achievements.add(Achievements.DRONES_BOUGHT, count)
	announce()
	return true

static func get_sell_count(type: DroneTypeData) -> int:
	#drones the next press sells: the bulk amount (Max sells them all), up to how many you own
	var amount := GameState.get_buy_amount()
	var owned := get_owned(type)
	return owned if amount == GameState.BULK_MAX else mini(amount, owned)

static func get_sell_share() -> float:
	#half a drone's price, plus Resale Value's levels, up to all of it
	return minf(SELL_REFUND + GameState.resale_bonus, 1.0)

static func get_hatched(type: DroneTypeData) -> int:
	#Hatching (a Cosmic Perk): the Basic Drones Gem Cubes hatched, which count as bought but sell for nothing
	return mini(GameState.hatched_drones, get_bought(type)) if type == BASIC else 0

static func get_refund(type: DroneTypeData, count: int) -> float:
	#the sell share of what each of the last `count` drones would cost right now; hatched drones (sold after the
	#bought ones) and the free drone (sold last) give nothing
	var bought := get_bought_total()
	var total := 0.0
	for i in mini(count, get_bought(type) - get_hatched(type)):
		total += get_price(type, bought - 1 - i) * get_sell_share()
	return total

static func sell(type: DroneTypeData) -> bool:
	var count := get_sell_count(type)
	if count <= 0:
		return false
	GameState.credits += get_refund(type, count)
	var from_bought := mini(count, get_bought(type))
	GameState.drone_counts[type.id] = get_bought(type) - from_bought
	if type == BASIC:
		GameState.hatched_drones = mini(GameState.hatched_drones, get_bought(type))
	if count > from_bought:
		GameState.free_drone_sold = true
	announce()
	return true

static func announce() -> void:
	#the shop, the Drones menu, the drones themselves and the Stats panel all follow these
	GameState.credits_changed.emit(GameState.credits)
	GameState.upgrades_changed.emit()
#endregion

#region - STATS
static func get_tether_count() -> int:
	#Dual, Tri and Quad-Tethers: one more beam (and hit) per drone attack each
	if GameState.has_skill(GameState.QUAD_TETHERS_SKILL):
		return 4
	if GameState.has_skill(GameState.TRI_TETHERS_SKILL):
		return 3
	return 2 if GameState.has_skill(GameState.DUAL_TETHERS_SKILL) else 1

static func get_type_tethers(type: DroneTypeData) -> int:
	#the tethers (beams, flame streams or capsules) one drone of this type has: Afterburners and Carpet Bombing
	#(Cosmic Perks) add some for Incendiary and Explosive Drones
	return get_tether_count() + DronePerks.get_extra_tethers(type)

static func get_interval(type: DroneTypeData) -> float:
	#seconds between this type's attacks (Afterburners, a Cosmic Perk, halves it for Incendiary Drones)
	return GameState.drone_click_interval * type.interval_mult / DronePerks.get_attack_mult(type)

static func get_damage(type: DroneTypeData, is_crit: bool = false) -> float:
	#one hit (beam or capsule) for this type: a Basic Drone's is your click damage times Drone Damage, and an
	#Explosive Drone's is that times half your Explosion Damage. Command Link (a Cosmic Perk) adds a share of your
	#click damage for a few seconds after each click
	var base := GameState.click_damage * GameState.drone_damage_mult + CosmicPerks.get_command_link_bonus()
	#Stare Down (a Cosmic Perk) builds up while the core is exposed and you leave it alone
	var damage := base * type.damage_mult * CosmicPerks.get_stare_down_mult()
	if type.explosion_share > 0.0:
		damage *= GameState.explosion_damage_mult * type.explosion_share
	return damage * get_crit_mult() if is_crit else damage

static func get_speed_up() -> float:
	#how much Drone Click Rate speeds drones up (1 to 4)
	return GameState.BASE_DRONE_CLICK_INTERVAL / GameState.drone_click_interval

static func get_flame_dps(type: DroneTypeData) -> float:
	#what one flame stream deals each second to the cube under it while strafing: the type's hit times Burn Damage,
	#sped up by Drone Click Rate. Hovering over cubes, it's faster still (get_flame_hold_mult). It never crits
	return get_damage(type) * GameState.burn_dps_fraction * get_speed_up() * DronePerks.get_attack_mult(type)

static func get_flame_hold_mult() -> float:
	#an Incendiary Drone hovering over cubes (once everything burns, or on the core): each stream burns this many
	#times faster, half your crit multiplier, or all of it with Mercenary Contracts
	if GameState.has_skill(GameState.MERC_CONTRACTS_SKILL):
		return GameState.crit_mult
	return GameState.crit_mult * FLAME_HOLD_SHARE

static func get_crit_factor() -> float:
	#how much crits add to drone damage on average: 1 without Mercenary Contracts
	if not GameState.has_skill(GameState.MERC_CONTRACTS_SKILL):
		return 1.0
	return 1.0 + GameState.crit_chance * GameState.MERC_CRIT_SHARE * (get_crit_mult() - 1.0)

static func get_merchant_step_time(step: int) -> float:
	#seconds a Merchant Drone takes to turn a cube from ladder step `step` to the next (0: plain to Copper)
	return MERCHANT_FIRST_STEP * pow(MERCHANT_STEP_GROWTH, step) / get_speed_up()

static func get_merchant_polish_time() -> float:
	#Lapidary: seconds of one beam's time for each polish click on a Gem Cube
	return MERCHANT_POLISH_TIME / get_speed_up()

static func roll_crit() -> bool:
	#drones only crit with Mercenary Contracts, at half your crit chance
	return GameState.has_skill(GameState.MERC_CONTRACTS_SKILL) and randf() < GameState.crit_chance * GameState.MERC_CRIT_SHARE

static func get_crit_mult() -> float:
	#half your crit multiplier, but never below x2
	return maxf(GameState.crit_mult * GameState.MERC_CRIT_SHARE, GameState.MERC_MIN_CRIT_MULT)

static func get_strafe_length() -> int:
	#cubes an Incendiary strafing run reaches: 3, times how much Drone Click Rate speeds drones up, rounded down
	return floori(STRAFE_CUBES * get_speed_up() + 0.001)

static func get_average_damage(type: DroneTypeData) -> float:
	#the average damage of one attack including crits and every tether's hit (beam or capsule)
	return get_damage(type) * get_crit_factor() * get_type_tethers(type)

static func get_type_dps(type: DroneTypeData) -> float:
	#what one drone of this type deals per second on average, every tether included (not splash or fire).
	#Flame drones count their streams as always on and hovering, as they are once everything burns. Merchant
	#Drones deal nothing
	if type.attack_style == DroneTypeData.AttackStyle.FLAME:
		return get_flame_dps(type) * get_flame_hold_mult() * get_type_tethers(type)
	if type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE:
		return 0.0
	return get_average_damage(type) / get_interval(type)

static func get_dps() -> float:
	#what all your drones deal per second on average, for the Stats panel and offline earnings
	var dps := 0.0
	for type in TYPES:
		dps += get_owned(type) * get_type_dps(type)
	return dps
#endregion

#region - COLLAPSE
static func get_kept_total() -> int:
	#Eternal Swarm keeps every drone bought, Crusading Swarm keeps half (rounded up)
	var bought := get_bought_total()
	if GameState.has_skill(GameState.ETERNAL_SWARM_SKILL):
		return bought
	if GameState.has_skill(GameState.CRUSADING_SWARM_SKILL):
		return ceili(bought / 2.0)
	return 0

static func get_kept_counts(kept_skills: Array[StringName]) -> Dictionary[StringName, int]:
	#the drones a Collapse keeps, by type: the priciest types first. A type whose perk isn't kept comes back as
	#Basic Drones
	var left := get_kept_total()
	var kept: Dictionary[StringName, int] = {}
	var by_price := TYPES.duplicate()
	by_price.sort_custom(func(a: DroneTypeData, b: DroneTypeData) -> bool: return a.price_mult > b.price_mult)
	for type: DroneTypeData in by_price:
		var count := mini(get_bought(type), left)
		if count <= 0:
			continue
		left -= count
		var stays := type.required_skill == null or type.required_skill.id in kept_skills
		var kept_as := type if stays else BASIC
		kept[kept_as.id] = kept.get(kept_as.id, 0) + count
	return kept
#endregion

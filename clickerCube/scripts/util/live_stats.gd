extends RefCounted
class_name LiveStats
#the numbers behind the Stats panel (Telemetry): measured rates of credits, clicks and damage, averaged over
#the last WINDOW seconds, and the average-hit math. Everything is static, so any script can report to it

#region - CONSTS
#what dealt a hit, so damage per second can be split by source
#(PERK: Cosmic Perks that strike on their own, like Lightning, Wrecking Ball and Irradiate)
enum DamageSource { CLICK, SPLASH, DRONE, BURN, EXPLOSION, PERK }
const DAMAGE_SOURCE_NAMES: Array[String] = ["Clicks", "Splash", "Drones", "Fire", "Explosions", "Cosmic Perks"]
#measured rates are averaged over this many seconds
const WINDOW: int = 10
#endregion

#region - VARS
static var credits := RateTracker.new(WINDOW)
static var clicks := RateTracker.new(WINDOW)
#one per DamageSource, in the same order
static var damage: Array[RateTracker] = [RateTracker.new(WINDOW), RateTracker.new(WINDOW),
	RateTracker.new(WINDOW), RateTracker.new(WINDOW), RateTracker.new(WINDOW), RateTracker.new(WINDOW)]
#endregion

#region - MEASURED
static func record_damage(source: DamageSource, amount: float) -> void:
	#called by every cube hit, with the damage it actually took
	damage[source].add(amount)

static func clear_damage() -> void:
	#a new layer: damage rates start over, so they only count this layer (Clicks reads 0 until you click on it)
	for tracker in damage:
		tracker.clear()

static func record_click() -> void:
	clicks.add(1.0)

static func get_damage_rate(source: DamageSource) -> float:
	return damage[source].get_rate()

static func get_total_damage_rate() -> float:
	var total := 0.0
	for tracker in damage:
		total += tracker.get_rate()
	return total
#endregion

#region - EXPECTED
static func get_click_crit_odds() -> float:
	#the share of click hits that crit, counting Static Charge's sure crits
	var every := int(GameState.get_radiation_perk_value(GameState.STATIC_CHARGE_PERK))
	if every <= 0:
		return GameState.crit_chance
	return clampf(GameState.crit_chance + (1.0 - GameState.crit_chance) / every, 0.0, 1.0)

static func get_average_click_hit() -> float:
	#one click hit on average, crits included (no Fracture, splash or fire)
	return GameState.get_click_damage(false) * (1.0 + get_click_crit_odds() * (GameState.crit_mult - 1.0))

static func get_average_click_damage() -> float:
	#one click on average: every Echo hit, crits included
	return get_average_click_hit() * GameState.get_click_hits()

static func get_rare_family_chance(types: Array[CubeTypeData]) -> float:
	#how likely a new cube is to be any of these types (before Transmutation)
	var total := 0.0
	for cube_type in types:
		total += RareCubes.get_rare_chance(cube_type)
	return minf(total, 1.0)
#endregion

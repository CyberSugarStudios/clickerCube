class_name ShopPerks
extends RefCounted
#the Cosmic Perks that work on the shop: Bargain Bin's cheapest upgrade, Insider Trading's best damage for its
#price, and the Autobuyer. CosmicPerks keeps their state (the shop's upgrades, the ticked ones). Everything is static

#region - CONSTS
#Insider Trading: clicks a second it assumes you make, and cubes one splash reaches, when it scores damage
const SCORE_CLICKS_PER_SECOND: float = 5.0
const SCORE_SPLASH_CUBES: float = 8.0
#Autobuyer: how often it shops (seconds), and the most it buys at once
const AUTOBUY_TICK: float = 0.25
const AUTOBUY_MAX: int = 10
#endregion

#region - SHOWN UPGRADES
static func is_shown(upgrade: UpgradeData) -> bool:
	#on sale in the shop right now: its skill is owned and it isn't at its cap
	if upgrade.required_skill and not GameState.has_skill(upgrade.required_skill):
		return false
	return not GameState.is_upgrade_maxed(upgrade)

static func get_discount(upgrade: UpgradeData) -> float:
	#what the next level of this upgrade costs, as a share (Bargain Bin and Insider Trading stack)
	var mult := 1.0
	if is_bargain(upgrade):
		mult *= CosmicPerks.get_value(CosmicPerks.BARGAIN_BIN)
	if is_insider_pick(upgrade):
		mult *= 1.0 - CosmicPerks.get_value(CosmicPerks.INSIDER_TRADING)
	return mult

static func get_tags(upgrade: UpgradeData) -> String:
	#what the shop button adds after its cost
	var tags := ""
	if is_bargain(upgrade):
		tags += " (Bargain!)"
	if is_insider_pick(upgrade):
		tags += " (Insider tip!)"
	return tags
#endregion

#region - BARGAIN BIN
static func is_bargain(upgrade: UpgradeData) -> bool:
	#the upgrade the shop shows whose next level costs least (before any discount)
	if not CosmicPerks.has(CosmicPerks.BARGAIN_BIN):
		return false
	var best: UpgradeData = null
	var best_cost := INF
	for shown in CosmicPerks.shop_upgrades:
		if not is_shown(shown):
			continue
		var cost := shown.get_cost(GameState.get_level(shown))
		if cost < best_cost:
			best_cost = cost
			best = shown
	return best == upgrade
#endregion

#region - INSIDER TRADING
static func is_insider_pick(upgrade: UpgradeData) -> bool:
	if not CosmicPerks.has(CosmicPerks.INSIDER_TRADING):
		return false
	if CosmicPerks.insider_dirty:
		CosmicPerks.insider_dirty = false
		CosmicPerks.insider_pick = find_insider_pick()
	return CosmicPerks.insider_pick == upgrade

static func find_insider_pick() -> UpgradeData:
	#tries one more level of each upgrade on sale and keeps the one that adds the most damage for its price.
	#Upgrades that add no damage (credits, fire time, offline) never win
	var base := get_damage_score()
	var best: UpgradeData = null
	var best_value := 0.0
	for upgrade in CosmicPerks.shop_upgrades:
		if not is_shown(upgrade) or upgrade.has_level_names():
			continue
		var had := GameState.upgrade_levels.has(upgrade.id)
		var level := GameState.get_level(upgrade)
		GameState.upgrade_levels[upgrade.id] = level + 1
		GameState.recalc_stats()
		var gain := get_damage_score() - base
		if had:
			GameState.upgrade_levels[upgrade.id] = level
		else:
			GameState.upgrade_levels.erase(upgrade.id)
		var value := gain / maxf(upgrade.get_cost(level), 1.0)
		if gain > 0.0 and value > best_value:
			best_value = value
			best = upgrade
	GameState.recalc_stats()
	return best

static func get_damage_score() -> float:
	#a rough damage per second, only for comparing upgrades: a few clicks a second (with crits and splash) and every
	#damage drone you own
	var hit := GameState.click_damage * (1.0 + clampf(GameState.crit_chance, 0.0, 1.0) * (GameState.crit_mult - 1.0))
	if GameState.has_skill(GameState.SPLASH_SKILL):
		hit *= 1.0 + GameState.splash_fraction * SCORE_SPLASH_CUBES
	var score := hit * SCORE_CLICKS_PER_SECOND
	var tethers := Drones.get_tether_count()
	for type in Drones.TYPES:
		var owned := Drones.get_owned(type)
		if owned <= 0 or type.attack_style == DroneTypeData.AttackStyle.TRANSMUTE:
			continue
		if type.attack_style == DroneTypeData.AttackStyle.FLAME:
			score += owned * Drones.get_flame_dps(type)
		else:
			score += owned * tethers * Drones.get_damage(type) * Drones.get_crit_factor() / Drones.get_interval(type)
	return score
#endregion

#region - AUTOBUYER
static func tick_autobuyer(delta: float) -> void:
	#buys the cheapest ticked upgrade it can afford, a few at a time, like pressing its button
	if not CosmicPerks.has(CosmicPerks.AUTOBUYER) or CosmicPerks.auto_upgrades.is_empty() or GameState.run_waiting:
		return
	CosmicPerks.autobuy_timer += delta
	if CosmicPerks.autobuy_timer < AUTOBUY_TICK:
		return
	CosmicPerks.autobuy_timer = 0.0
	for _buy in AUTOBUY_MAX:
		var best: UpgradeData = null
		var best_cost := INF
		for upgrade in CosmicPerks.shop_upgrades:
			if not CosmicPerks.auto_upgrades.has(upgrade.id) or not is_shown(upgrade):
				continue
			var count := GameState.get_buy_count(upgrade)
			if count <= 0:
				continue
			var cost := GameState.get_levels_cost(upgrade, count)
			if cost < best_cost:
				best_cost = cost
				best = upgrade
		if best == null or GameState.credits < best_cost or not GameState.try_buy(best):
			return
#endregion

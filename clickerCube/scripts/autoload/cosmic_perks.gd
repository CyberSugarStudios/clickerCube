extends Node
#Dark Matter, the currency only the Big Bang pays, and the Cosmic Perks it buys. Each perk changes how the game
#plays, and each rank needs its own achievement unlocked. Perks last until the next Big Bang, which hands back every
#bit of Dark Matter spent on them on top of its payout, so each universe starts with a fresh loadout from a bigger
#budget. Saved in its own file (like Achievements), so the Big Bang can't wipe it. This autoload comes after
#Achievements, so the achievements are loaded by the time it starts

##Dark Matter or a perk's rank changed (a purchase, a refund, a Big Bang)
signal changed

#region - CONSTS
const SAVE_PATH := "user://cosmic_perks.json"
const TEMP_PATH := "user://cosmic_perks.tmp"
const SAVE_VERSION: int = 1
const PERKS_DIR: String = "res://resources/cosmic_perks/"
const CURRENCY_NAME: String = "Dark Matter"

#the perks the code reads by name (the rest are listed, but not built yet)
const MOMENTUM: StringName = &"momentum"
const BULLSEYE: StringName = &"bullseye"
const HOT_STREAK: StringName = &"hot_streak"
const CRUMBLE: StringName = &"crumble"
const COMMAND_LINK: StringName = &"command_link"
const HIVE_MIND: StringName = &"hive_mind"
const PYROMANIA: StringName = &"pyromania"
const PATIENCE: StringName = &"patience"
const SHADOWBOXING: StringName = &"shadowboxing"
const OVERFLOW: StringName = &"overflow"
const RICOCHET: StringName = &"ricochet"
const SECOND_WIND: StringName = &"second_wind"
const DEEP_THOUGHT: StringName = &"deep_thought"
const TANTRUM: StringName = &"tantrum"
const BRUISER: StringName = &"bruiser"
const GOLDEN_CLICKS: StringName = &"golden_clicks"
const OVERCRIT: StringName = &"overcrit"
const FOUR_LEAF_CLOVER: StringName = &"four_leaf_clover"
const ARMOR_BREAK: StringName = &"armor_break"
const UNDER_PRESSURE: StringName = &"under_pressure"
const CLUTCH: StringName = &"clutch"
const SHATTERPOINT: StringName = &"shatterpoint"
const JACKPOT: StringName = &"jackpot"
const VOLATILE: StringName = &"volatile"
const METEOR_SHOWER: StringName = &"meteor_shower"
const MIDAS_SWARM: StringName = &"midas_swarm"
const SPAGHETTIFICATION: StringName = &"spaghettification"
const SCRAP_FUEL: StringName = &"scrap_fuel"
const STARE_DOWN: StringName = &"stare_down"
const RESURRECTION: StringName = &"resurrection"
const IRRADIATE: StringName = &"irradiate"
const LIGHTNING: StringName = &"lightning"
const AFTERSHOCK: StringName = &"aftershock"
const SHOCKWAVE: StringName = &"shockwave"
const FAULT_LINES: StringName = &"fault_lines"
const WRECKING_BALL: StringName = &"wrecking_ball"
const INTEREST: StringName = &"interest"
const MONOPOLY: StringName = &"monopoly"
const DRAGONS_HOARD: StringName = &"dragons_hoard"
const QUICKSILVER: StringName = &"quicksilver"
const SMELTER: StringName = &"smelter"
const HOLD_FIRE: StringName = &"hold_fire"
const SWIPE: StringName = &"swipe"
const PHANTOM_HAND: StringName = &"phantom_hand"
const MIRROR_IMAGE: StringName = &"mirror_image"
const PIERCING: StringName = &"piercing"
const HAMMER_FALL: StringName = &"hammer_fall"
const METEOR: StringName = &"meteor"
const CHEAT_CODE: StringName = &"cheat_code"
const BARGAIN_BIN: StringName = &"bargain_bin"
const HEAD_START: StringName = &"head_start"
const REBOUND: StringName = &"rebound"
const FAST_TRACK: StringName = &"fast_track"
const ETERNAL_RETURN: StringName = &"eternal_return"
const SECOND_THOUGHTS: StringName = &"second_thoughts"
const GEM_CUTTER: StringName = &"gem_cutter"
const PATINA: StringName = &"patina"
#Rebound: how fast the game plays in its runs
const REBOUND_SPEED: float = 2.0
#Second Thoughts: the most it adds to a Collapse's reward, and how often a cancel can add to it (msec)
const SECOND_THOUGHTS_MAX: float = 0.25
const SECOND_THOUGHTS_MSEC: int = 60000
#Interest: the most it adds in a run, as a share of the credits the run has earned
const INTEREST_CAP: float = 0.1

#Command Link: how long a click's boost to drone hits lasts
const COMMAND_LINK_SECONDS: float = 3.0
#Pyromania: burning cubes past this many add nothing more
const PYROMANIA_MAX_CUBES: int = 100
#endregion

#region - VARS
#every perk, in the panel's order
var all_perks: Array[CosmicPerkData] = []
var perks_by_id: Dictionary[StringName, CosmicPerkData] = {}
var achievements_by_id: Dictionary[StringName, AchievementData] = {}
#Dark Matter not spent yet
var dark_matter: int = 0
#the rank of each perk bought this universe
var ranks: Dictionary[StringName, int] = {}
#what the last universe had bought, so the panel can buy it all again in one go after a Big Bang
var last_loadout: Dictionary[StringName, int] = {}
#false until the file is loaded, so an early save can't write over it with nothing
var loaded: bool = false

#live only, never saved
#Command Link: when the last click landed (Time.get_ticks_msec), -1 before the first
var last_click_msec: int = -1
#Hot Streak: click crits in a row
var hot_streak: int = 0
#Stare Down: what drone damage is multiplied by right now (GridPerks works it out)
var stare_down_mult: float = 1.0
#Quicksilver: clicks left that hit twice
var quicksilver_clicks: int = 0
#Interest: credits earned this run (from add_credits), and the interest paid on top so far
var run_earned: float = 0.0
var interest_paid: float = 0.0
#Bargain Bin: every upgrade the shop shows (its buttons add them)
var shop_upgrades: Array[UpgradeData] = []
#saved with the perks, and reset by a Big Bang: Rebound's runs left, the run Fast Track lasts until, and Second
#Thoughts' bonus on the next Collapse
var rebound_runs: int = 0
var fast_track_run: int = 0
var second_thoughts: float = 0.0
var last_cancel_msec: int = -1
#endregion

func _ready() -> void:
	for achievement in Achievements.all_achievements:
		achievements_by_id[achievement.id] = achievement
	load_catalog()
	load_file()
	loaded = true
	GameState.run_started.connect(_on_run_started)
	GameState.run_completed.connect(_on_run_completed)

func _process(_delta: float) -> void:
	#Rebound: its runs play faster (not while you're between runs)
	var speed := REBOUND_SPEED if is_rebounding() else 1.0
	if Engine.time_scale != speed:
		Engine.time_scale = speed

func _on_run_started() -> void:
	#Head Start: a share of what the last run earned, before this run's count starts
	if has(HEAD_START) and run_earned > 0.0:
		GameState.credits += run_earned * get_value(HEAD_START)
		GameState.credits_dirty = true
	run_earned = 0.0
	interest_paid = 0.0

func _on_run_completed(shards: int) -> void:
	#Rebound counts down on finished runs (an abandoned one pays nothing, and doesn't count)
	if shards > 0 and rebound_runs > 0:
		rebound_runs -= 1
		save_file()

#region - RANKS
func get_perk(id: StringName) -> CosmicPerkData:
	return perks_by_id.get(id)

func get_rank(id: StringName) -> int:
	return ranks.get(id, 0)

func has(id: StringName) -> bool:
	return get_rank(id) > 0

func get_value(id: StringName) -> float:
	#the owned rank's number, 0 when the perk isn't bought
	var perk := get_perk(id)
	return perk.get_value(get_rank(id)) if perk else 0.0

func get_rank_achievement(perk: CosmicPerkData, rank: int) -> AchievementData:
	#the achievement a rank needs (1 is the first)
	return achievements_by_id.get(perk.get_achievement(rank))

func is_rank_unlocked(perk: CosmicPerkData, rank: int) -> bool:
	var achievement := get_rank_achievement(perk, rank)
	return achievement != null and Achievements.is_unlocked(achievement)

func is_maxed(perk: CosmicPerkData) -> bool:
	return get_rank(perk.id) >= perk.get_max_rank()

func get_next_cost(perk: CosmicPerkData) -> int:
	return perk.get_cost(get_rank(perk.id) + 1)

func can_buy(perk: CosmicPerkData) -> bool:
	#built, not maxed, the next rank's achievement unlocked, and enough Dark Matter
	if not perk.built or is_maxed(perk):
		return false
	var next := get_rank(perk.id) + 1
	return is_rank_unlocked(perk, next) and dark_matter >= perk.get_cost(next)

func try_buy(perk: CosmicPerkData) -> bool:
	if not buy_rank(perk):
		return false
	save_file()
	changed.emit()
	return true

func buy_rank(perk: CosmicPerkData) -> bool:
	#one rank, without saving or telling anyone (try_buy and restore_loadout do that once)
	if not can_buy(perk):
		return false
	var next := get_rank(perk.id) + 1
	dark_matter -= perk.get_cost(next)
	ranks[perk.id] = next
	return true

func get_spent() -> int:
	#Dark Matter in the perks bought this universe: what the next Big Bang hands back
	var total := 0
	for id in ranks:
		var perk := get_perk(id)
		if perk:
			total += perk.get_spent(ranks[id])
	return total

func get_owned_count() -> int:
	return ranks.size()
#endregion

#region - BIG BANG
func get_big_bang_payout() -> int:
	#the square root of the Radiation earned this universe, rounded down
	return floori(sqrt(maxf(GameState.lifetime_radiation, 0.0)))

func big_bang() -> int:
	#called by Prestige.big_bang before the universe resets (it reads this universe's Radiation): pays out,
	#refunds every perk, and remembers them as the last loadout. Returns the payout
	var payout := get_big_bang_payout()
	dark_matter += get_spent() + payout
	if not ranks.is_empty():
		last_loadout.assign(ranks)
	ranks.clear()
	hot_streak = 0
	last_click_msec = -1
	rebound_runs = 0
	fast_track_run = 0
	second_thoughts = 0.0
	save_file()
	changed.emit()
	return payout

func can_restore_loadout() -> bool:
	#something from the last loadout that isn't owned yet can be bought right now
	for id in last_loadout:
		var perk := get_perk(id)
		if perk and get_rank(id) < last_loadout[id] and can_buy(perk):
			return true
	return false

func get_loadout_cost() -> int:
	#Dark Matter to buy back everything in the last loadout that isn't owned yet
	var total := 0
	for id in last_loadout:
		var perk := get_perk(id)
		if perk:
			total += perk.get_spent(last_loadout[id]) - perk.get_spent(get_rank(id))
	return total

func restore_loadout() -> void:
	#buys the last universe's perks again, in the panel's order, as far as Dark Matter goes
	var bought := false
	for perk in all_perks:
		var wanted: int = last_loadout.get(perk.id, 0)
		while get_rank(perk.id) < wanted and buy_rank(perk):
			bought = true
	if bought:
		save_file()
		changed.emit()
#endregion

#region - EFFECTS
func note_click() -> void:
	#Command Link: a click lands
	last_click_msec = Time.get_ticks_msec()

func get_command_link_bonus() -> float:
	#Command Link: what each drone hit gets on top for a few seconds after a click
	if last_click_msec < 0 or not has(COMMAND_LINK):
		return 0.0
	if (Time.get_ticks_msec() - last_click_msec) / 1000.0 > COMMAND_LINK_SECONDS:
		return 0.0
	return GameState.click_damage * get_value(COMMAND_LINK)

func get_hive_mind_mult() -> float:
	#Hive Mind: click damage for every drone you own
	if not has(HIVE_MIND):
		return 1.0
	return 1.0 + get_value(HIVE_MIND) * Drones.get_total()

func get_pyromania_mult(burning: int) -> float:
	#Pyromania: how much harder (and, separately, how much faster) Incendiary flames burn with this many cubes on fire
	if not has(PYROMANIA):
		return 1.0
	return 1.0 + get_value(PYROMANIA) * mini(burning, PYROMANIA_MAX_CUBES)

func get_click_crit_bonus() -> float:
	#Hot Streak: crit chance added to clicks by the crits in a row so far
	return hot_streak * get_value(HOT_STREAK)

func note_click_crit(is_crit: bool) -> void:
	#Hot Streak: a crit extends the streak, anything else ends it
	hot_streak = hot_streak + 1 if is_crit and has(HOT_STREAK) else 0

func get_stare_down_mult() -> float:
	return stare_down_mult if has(STARE_DOWN) else 1.0

func take_quicksilver() -> bool:
	#Quicksilver: true (and one fewer left) if this click hits twice
	if quicksilver_clicks <= 0 or not has(QUICKSILVER):
		return false
	quicksilver_clicks -= 1
	return true

func note_earned(amount: float) -> void:
	run_earned += amount

func pay_interest(amount: float) -> void:
	#Interest: added straight to your credits (no credit bonuses on it), up to its cap for the run. Earnings from
	#before the game was last started don't count toward the cap
	amount = minf(amount, run_earned * INTEREST_CAP - interest_paid)
	if amount <= 0.0:
		return
	interest_paid += amount
	GameState.credits += amount
	GameState.credits_dirty = true

func is_rebounding() -> bool:
	return rebound_runs > 0 and has(REBOUND) and not GameState.run_waiting

func get_hp_mult() -> float:
	#Fast Track: cubes have less HP until you're back to the run you last Collapsed on
	if has(FAST_TRACK) and GameState.run_number < fast_track_run:
		return get_value(FAST_TRACK)
	return 1.0

func get_collapse_mult() -> float:
	#Second Thoughts: what the next Collapse's reward is multiplied by
	return 1.0 + second_thoughts if has(SECOND_THOUGHTS) else 1.0

func note_collapse_cancel() -> void:
	#Second Thoughts: each cancel of the Collapse dialog adds to the reward, at most once a minute
	if not has(SECOND_THOUGHTS) or second_thoughts >= SECOND_THOUGHTS_MAX:
		return
	var now := Time.get_ticks_msec()
	if last_cancel_msec >= 0 and now - last_cancel_msec < SECOND_THOUGHTS_MSEC:
		return
	last_cancel_msec = now
	second_thoughts = minf(second_thoughts + get_value(SECOND_THOUGHTS), SECOND_THOUGHTS_MAX)
	save_file()

func note_collapse(run_number: int) -> void:
	#called by Prestige.collapse before the run resets: Fast Track lasts until this run comes around again,
	#Rebound's runs start, and Second Thoughts' bonus is used up
	fast_track_run = run_number
	rebound_runs = int(get_value(REBOUND)) if has(REBOUND) else 0
	second_thoughts = 0.0
	save_file()

func get_kept_skills() -> Array[SkillNodeData]:
	#Eternal Return: owned skill perks up to its tier, kept through a Collapse
	var kept: Array[SkillNodeData] = []
	if not has(ETERNAL_RETURN):
		return kept
	var top := int(get_value(ETERNAL_RETURN))
	for skill in GameState.all_skills:
		if skill.tier <= top and GameState.has_skill(skill):
			kept.append(skill)
	return kept

func add_shop_upgrade(upgrade: UpgradeData) -> void:
	if upgrade and not shop_upgrades.has(upgrade):
		shop_upgrades.append(upgrade)

func is_bargain(upgrade: UpgradeData) -> bool:
	#Bargain Bin: the upgrade the shop shows whose next level costs least (before any discount)
	if not has(BARGAIN_BIN):
		return false
	var best: UpgradeData = null
	var best_cost := INF
	for shown in shop_upgrades:
		if shown.required_skill and not GameState.has_skill(shown.required_skill):
			continue
		if GameState.is_upgrade_maxed(shown):
			continue
		var cost := shown.get_cost(GameState.get_level(shown))
		if cost < best_cost:
			best_cost = cost
			best = shown
	return best == upgrade

func add_hoard(mix: Array[int]) -> void:
	#Dragon's Hoard: a finished run pays one more Core Shard of each color for every so many of it you hold
	if not has(DRAGONS_HOARD):
		return
	var per := maxf(get_value(DRAGONS_HOARD), 1.0)
	for kind in mix.size():
		mix[kind] += floori(GameState.core_shards[kind] / per)
#endregion

#region - SAVE & LOAD
func load_catalog() -> void:
	all_perks.clear()
	perks_by_id.clear()
	for file_name in ResourceLoader.list_directory(PERKS_DIR):
		if not file_name.ends_with(".tres"):
			continue
		var perk := load(PERKS_DIR + file_name) as CosmicPerkData
		if perk == null:
			continue
		if perks_by_id.has(perk.id):
			push_warning("Two Cosmic Perks share the id %s, skipping %s" % [perk.id, file_name])
			continue
		if OS.is_debug_build():
			check_perk(perk, file_name)
		perks_by_id[perk.id] = perk
		all_perks.append(perk)
	all_perks.sort_custom(func(a: CosmicPerkData, b: CosmicPerkData) -> bool: return a.order < b.order)

func check_perk(perk: CosmicPerkData, file_name: String) -> void:
	#a debug build warns about a perk that doesn't line up: a cost, text and number for each rank, real achievements
	var count := perk.get_max_rank()
	if count == 0 or perk.costs.size() != count or perk.values.size() != count or perk.rank_texts.size() != count:
		push_warning("%s needs one achievement, cost, text and value for each rank" % file_name)
	for id in perk.achievements:
		if not achievements_by_id.has(id):
			push_warning("%s needs the achievement %s, which doesn't exist" % [file_name, id])

func load_file() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		push_error("Cosmic Perks file unreadable, keeping it at %s and starting a new one" % SAVE_PATH)
		DirAccess.rename_absolute(SAVE_PATH, SAVE_PATH + ".corrupt")
		return
	dark_matter = maxi(0, int(data.get("dark_matter", 0)))
	ranks = read_ranks(data.get("ranks", {}))
	last_loadout = read_ranks(data.get("last_loadout", {}))
	rebound_runs = maxi(0, int(data.get("rebound_runs", 0)))
	fast_track_run = maxi(0, int(data.get("fast_track_run", 0)))
	second_thoughts = clampf(float(data.get("second_thoughts", 0.0)), 0.0, SECOND_THOUGHTS_MAX)

func read_ranks(saved: Variant) -> Dictionary[StringName, int]:
	#perks that are gone from the catalog are dropped; a rank past a perk's top (its ranks were cut) is lowered
	var read: Dictionary[StringName, int] = {}
	if not saved is Dictionary:
		return read
	for key in saved:
		var perk := get_perk(StringName(key))
		var rank := int(saved[key])
		if perk and rank > 0:
			read[perk.id] = mini(rank, perk.get_max_rank())
	return read

func save_file() -> void:
	#saved whenever something changes (a purchase or a Big Bang), which is rare
	if not loaded:
		return
	var data := {"version": SAVE_VERSION, "dark_matter": dark_matter, "ranks": ranks, "last_loadout": last_loadout,
		"rebound_runs": rebound_runs, "fast_track_run": fast_track_run, "second_thoughts": second_thoughts}
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Cosmic Perks save failed: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH)
#endregion

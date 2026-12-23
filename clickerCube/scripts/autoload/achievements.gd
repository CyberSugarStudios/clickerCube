extends Node
#achievements: the stats they follow, which are unlocked, and the +% credits they add. They have a save file of
#their own, so nothing else resets them: they survive every Collapse and the Big Bang

signal unlocked(achievement: AchievementData)

#region - CONSTS
const SAVE_PATH := "user://achievements.json"
const TEMP_PATH := "user://achievements.tmp"
#2: the perk sets (Full Arsenal and the rest) need every perk at max rank, so a file from before is checked again
const SAVE_VERSION: int = 2
const ACHIEVEMENTS_DIR: String = "res://resources/achievements/"

#the stats achievements follow. Most are counts; the ones marked "most" keep the highest value seen, and the
#ones marked "once" are 1 once it has happened
const CLICKS: StringName = &"clicks"
const CUBES_BROKEN: StringName = &"cubes_broken"
const CREDITS_EARNED: StringName = &"credits_earned"
#most: damage from a single click hit
const CLICK_DAMAGE: StringName = &"click_damage"
const CRITS: StringName = &"crits"
#most: the size of the biggest grid cleared
const GRID_CLEARED: StringName = &"grid_cleared"
const CORES: StringName = &"cores"
const DRONES_BOUGHT: StringName = &"drones_bought"
#most: drones owned at once
const DRONES_OWNED: StringName = &"drones_owned"
#most: drones of one type owned at once (Own 25 of each type)
const OWNED_BASIC: StringName = &"owned_basic"
const OWNED_INCENDIARY: StringName = &"owned_incendiary"
const OWNED_EXPLOSIVE: StringName = &"owned_explosive"
const OWNED_MERCHANT: StringName = &"owned_merchant"
const OWNED_ZEALOT: StringName = &"owned_zealot"
#most: cubes one chain of explosions broke
const CHAIN: StringName = &"chain"
const METAL_BROKEN: StringName = &"metal_broken"
const GEM_BROKEN: StringName = &"gem_broken"
#each Metal and Gem type also counts its own breaks, as this plus its id (broken_copper, broken_golden...; see
#get_type_stat)
const TYPE_BROKEN_PREFIX: String = "broken_"
#once: every perk of the set owned at the same time
const ALL_MILITANT: StringName = &"all_militant"
const ALL_ECONOMIC: StringName = &"all_economic"
const ALL_RELIGIOUS: StringName = &"all_religious"
const ALL_BRIDGES: StringName = &"all_bridges"
const COLLAPSES: StringName = &"collapses"
const RADIATION: StringName = &"radiation"
const BIG_BANGS: StringName = &"big_bangs"
#most: the longest time away, in seconds
const OFFLINE_SECONDS: StringName = &"offline_seconds"
#the secret ones
const LOCKED_CLICKS: StringName = &"locked_clicks"
const EMPTY_CLICKS: StringName = &"empty_clicks"
const DRONE_CLICKS: StringName = &"drone_clicks"
const ABYSS: StringName = &"abyss"
const NIGHT_OWL: StringName = &"night_owl"
const LEAP_DAY: StringName = &"leap_day"
const BACK_SOON: StringName = &"back_soon"
const EARLY_BIRD: StringName = &"early_bird"
const SO_CLOSE: StringName = &"so_close"
const RAGE_QUIT: StringName = &"rage_quit"
const COLLAPSE_CANCELS: StringName = &"collapse_cancels"
const OVERKILL: StringName = &"overkill"
#most: crits missed in a row at CRIT_STREAK_CHANCE or more
const CRIT_MISSES: StringName = &"crit_misses"
const THE_ANSWER: StringName = &"the_answer"
#most: unspent Core Shards held at once
const SHARDS_HELD: StringName = &"shards_held"
const STATS: Array[StringName] = [CLICKS, CUBES_BROKEN, CREDITS_EARNED, CLICK_DAMAGE, CRITS, GRID_CLEARED, CORES,
	DRONES_BOUGHT, DRONES_OWNED, OWNED_BASIC, OWNED_INCENDIARY, OWNED_EXPLOSIVE, OWNED_MERCHANT, OWNED_ZEALOT, CHAIN,
	METAL_BROKEN, GEM_BROKEN, ALL_MILITANT, ALL_ECONOMIC, ALL_RELIGIOUS, ALL_BRIDGES, COLLAPSES, RADIATION, BIG_BANGS, OFFLINE_SECONDS, LOCKED_CLICKS, EMPTY_CLICKS, DRONE_CLICKS, ABYSS,
	NIGHT_OWL, LEAP_DAY, BACK_SOON, EARLY_BIRD, SO_CLOSE, RAGE_QUIT, COLLAPSE_CANCELS, OVERKILL, CRIT_MISSES,
	THE_ANSWER, SHARDS_HELD]

#The Abyss Stares Back: how long the run's core has to be left alone
const ABYSS_SECONDS: float = 60.0
#Back so soon?: coming back within this many seconds of leaving
const BACK_SOON_SECONDS: float = 60.0
#Rage Quit: abandoning within this many seconds of the run starting
const RAGE_QUIT_SECONDS: float = 5.0
#Overkill: one click for this many times the cube's max HP
const OVERKILL_MULT: float = 100.0
#Statistically Unlikely: missed crits only count in a row while Crit Chance is at least this
const CRIT_STREAK_CHANCE: float = 0.75
#The Answer
const ANSWER_DRONES: int = 42
#the hours (local time, from the first up to but not including the second) for Night Owl and Did you get the worm?
const NIGHT_HOURS: Vector2i = Vector2i(1, 4)
const MORNING_HOURS: Vector2i = Vector2i(6, 8)
#how often the clock is checked for those two and 20 In a Lifetime
const CLOCK_CHECK_SECONDS: float = 60.0
#stats saved under an old name move to the new one as the file loads
const RENAMED_STATS: Dictionary[StringName, StringName] = {&"gold_broken": &"broken_golden"}
#the perk set stats: a file older than SAVE_VERSION 2 forgets them (and their unlocks), and they're checked again
const PERK_SETS: Array[StringName] = [ALL_MILITANT, ALL_ECONOMIC, ALL_RELIGIOUS, ALL_BRIDGES]
#endregion

#region - VARS
var all_achievements: Array[AchievementData] = []
#every stat's value so far, saved
var stats: Dictionary[StringName, float] = {}
#when each unlocked achievement was unlocked (Unix time), by id, saved
var unlocked_at: Dictionary[StringName, float] = {}
#the achievements still locked, by the stat they follow, lowest goal first, so a stat only checks its next one
var waiting: Dictionary[StringName, Array] = {}
#each Metal and Gem type's own break stat (see get_type_stat)
var type_stats: Dictionary[CubeTypeData, StringName] = {}
#the +% credits from every unlocked achievement, kept up to date as they unlock
var credit_bonus_percent: float = 0.0
#unlocked before anything was listening (as the game starts), so the toasts can show them once they're ready
var unseen: Array[AchievementData] = []
#when the current run started (Time.get_ticks_msec), -1 when it didn't start this session
var run_started_msec: int = -1
#crits missed in a row at CRIT_STREAK_CHANCE or more
var crit_miss_streak: int = 0
#false until the file is loaded, so an early save can't write over it with nothing
var loaded: bool = false
#endregion

func _ready() -> void:
	#this autoload comes after SaveManager, so the game's save is already loaded
	for cube_type in RareCubes.CUBE_LADDER:
		type_stats[cube_type] = StringName(TYPE_BROKEN_PREFIX + String(cube_type.id))
	load_catalog()
	var had_file := load_file()
	loaded = true
	sort_waiting()
	if not had_file:
		seed_from_game()
	check_offline()
	check_clock()
	check_perks()
	check_drones()
	note_shards()

	var timer := Timer.new()
	timer.wait_time = CLOCK_CHECK_SECONDS
	timer.autostart = true
	timer.timeout.connect(check_clock)
	add_child(timer)

	GameState.run_started.connect(_on_run_started)
	GameState.skills_changed.connect(check_perks)
	GameState.skills_changed.connect(check_drones)
	GameState.upgrades_changed.connect(check_drones)
	GameState.core_shards_changed.connect(note_shards.unbind(1))

#region - STATS
func add(stat: StringName, amount: float = 1.0) -> void:
	#a count goes up
	var value: float = stats.get(stat, 0.0) + amount
	stats[stat] = value
	check(stat, value)

func note_max(stat: StringName, value: float) -> void:
	#a "most" stat: kept only when it's higher than before
	if value <= stats.get(stat, 0.0):
		return
	stats[stat] = value
	check(stat, value)

func note_once(stat: StringName) -> void:
	#a "once" stat: it happened
	note_max(stat, 1.0)

func get_stat(stat: StringName) -> float:
	return stats.get(stat, 0.0)

func check(stat: StringName, value: float) -> void:
	var next: Array = waiting.get(stat, [])
	while not next.is_empty() and value >= (next[0] as AchievementData).goal:
		unlock(next.pop_front())
#endregion

#region - UNLOCKS
func unlock(achievement: AchievementData) -> void:
	if is_unlocked(achievement):
		return
	unlocked_at[achievement.id] = Time.get_unix_time_from_system()
	credit_bonus_percent += achievement.reward_percent
	if unlocked.get_connections().is_empty():
		unseen.append(achievement)
	unlocked.emit(achievement)
	#Rich and the rest of the credits stats count up quickly; an unlock is rare, so saving then costs nothing
	save_file()

func is_unlocked(achievement: AchievementData) -> bool:
	return unlocked_at.has(achievement.id)

func get_unlocked_count() -> int:
	return unlocked_at.size()

func get_credit_mult() -> float:
	#what every unlocked achievement adds to all credits earned
	return 1.0 + credit_bonus_percent / 100.0

func take_unseen() -> Array[AchievementData]:
	var taken: Array[AchievementData] = []
	taken.assign(unseen)
	unseen.clear()
	return taken
#endregion

#region - CHECKS
func note_click_crit(is_crit: bool) -> void:
	#Lucky Strike and Critical Mass, and Statistically Unlikely's missed crits in a row
	if is_crit:
		add(CRITS)
		crit_miss_streak = 0
	elif GameState.crit_chance >= CRIT_STREAK_CHANCE:
		crit_miss_streak += 1
		note_max(CRIT_MISSES, crit_miss_streak)
	else:
		crit_miss_streak = 0

func note_broken(cube_type: CubeTypeData) -> void:
	#Demolitions, Metallurgist, Gemologist, and each Metal and Gem type's own achievements
	add(CUBES_BROKEN)
	if RareCubes.is_metal(cube_type):
		add(METAL_BROKEN)
	elif RareCubes.is_gem(cube_type):
		add(GEM_BROKEN)
	else:
		return
	var type_stat := get_type_stat(cube_type)
	if type_stat != &"":
		add(type_stat)

func get_type_stat(cube_type: CubeTypeData) -> StringName:
	#the stat counting this Metal or Gem type's breaks
	return type_stats.get(cube_type, &"")

func note_abandon(at_core: bool) -> void:
	#So Close and Rage Quit
	if at_core:
		note_once(SO_CLOSE)
	if run_started_msec >= 0 and Time.get_ticks_msec() - run_started_msec < RAGE_QUIT_SECONDS * 1000.0:
		note_once(RAGE_QUIT)

func note_shards() -> void:
	note_max(SHARDS_HELD, CoreShards.get_total())

func check_drones() -> void:
	#Swarm, The Answer and the Own 25 of each type ones
	var owned := Drones.get_total()
	note_max(DRONES_OWNED, owned)
	note_max(OWNED_BASIC, Drones.get_owned(Drones.BASIC))
	note_max(OWNED_INCENDIARY, Drones.get_owned(Drones.INCENDIARY))
	note_max(OWNED_EXPLOSIVE, Drones.get_owned(Drones.EXPLOSIVE))
	note_max(OWNED_MERCHANT, Drones.get_owned(Drones.MERCHANT))
	note_max(OWNED_ZEALOT, Drones.get_owned(Drones.ZEALOT))
	if owned == ANSWER_DRONES:
		note_once(THE_ANSWER)

func check_perks() -> void:
	#Full Arsenal, Market Cornered, True Believer and Diplomat: every perk of the set owned at once, each at its
	#max rank
	var missing: Dictionary[StringName, bool] = {}
	for skill in GameState.all_skills:
		if not GameState.is_skill_maxed(skill):
			missing[get_perk_set(skill)] = true
	for perk_set in PERK_SETS:
		if not missing.has(perk_set):
			note_once(perk_set)

func get_perk_set(skill: SkillNodeData) -> StringName:
	if skill.is_bridge():
		return ALL_BRIDGES
	match skill.faction:
		SkillNodeData.Faction.MILITANT:
			return ALL_MILITANT
		SkillNodeData.Faction.ECONOMIC:
			return ALL_ECONOMIC
	return ALL_RELIGIOUS

func check_offline() -> void:
	#Patient, Long Nap, Long Time..., ...No See and Back so soon?, from the time since the game last saved
	var away := GameState.offline_seconds
	if away <= 0.0:
		return
	note_max(OFFLINE_SECONDS, away)
	if away < BACK_SOON_SECONDS:
		note_once(BACK_SOON)

func check_clock() -> void:
	#Night Owl, Did you get the worm? and 20 In a Lifetime, by the computer's local time
	var now := Time.get_datetime_dict_from_system()
	var hour: int = now.hour
	if hour >= NIGHT_HOURS.x and hour < NIGHT_HOURS.y:
		note_once(NIGHT_OWL)
	if hour >= MORNING_HOURS.x and hour < MORNING_HOURS.y:
		note_once(EARLY_BIRD)
	if now.month == 2 and now.day == 29:
		note_once(LEAP_DAY)

func _on_run_started() -> void:
	run_started_msec = Time.get_ticks_msec()
#endregion

#region - SAVE & LOAD
func load_catalog() -> void:
	all_achievements.clear()
	var ids: Dictionary[StringName, bool] = {}
	for file_name in ResourceLoader.list_directory(ACHIEVEMENTS_DIR):
		if not file_name.ends_with(".tres"):
			continue
		var achievement := load(ACHIEVEMENTS_DIR + file_name) as AchievementData
		if achievement == null:
			continue
		if ids.has(achievement.id):
			push_warning("Two achievements share the id %s, skipping %s" % [achievement.id, file_name])
			continue
		if OS.is_debug_build() and achievement.stat not in STATS and achievement.stat not in type_stats.values():
			push_warning("%s follows %s, which isn't in Achievements.STATS or a Metal or Gem type's stat" % [file_name, achievement.stat])
		ids[achievement.id] = true
		all_achievements.append(achievement)
	all_achievements.sort_custom(func(a: AchievementData, b: AchievementData) -> bool: return a.order < b.order)

func sort_waiting() -> void:
	#the locked achievements by stat, lowest goal first, and the bonus from the unlocked ones
	waiting.clear()
	credit_bonus_percent = 0.0
	for achievement in all_achievements:
		if is_unlocked(achievement):
			credit_bonus_percent += achievement.reward_percent
			continue
		if not waiting.has(achievement.stat):
			waiting[achievement.stat] = []
		waiting[achievement.stat].append(achievement)
	for stat in waiting:
		waiting[stat].sort_custom(func(a: AchievementData, b: AchievementData) -> bool: return a.goal < b.goal)
	#a stat that's already past a goal (a goal lowered since) unlocks it now
	for stat in stats.keys():
		check(stat, stats[stat])

func load_file() -> bool:
	#false when there's no file yet
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		push_error("Achievements file unreadable, keeping it at %s and starting a new one" % SAVE_PATH)
		DirAccess.rename_absolute(SAVE_PATH, SAVE_PATH + ".corrupt")
		return false
	var saved_stats: Dictionary = data.get("stats", {})
	for stat in saved_stats:
		var stat_name := StringName(stat)
		stats[RENAMED_STATS.get(stat_name, stat_name)] = float(saved_stats[stat])
	var saved_unlocks: Dictionary = data.get("unlocked", {})
	for id in saved_unlocks:
		unlocked_at[StringName(id)] = float(saved_unlocks[id])
	if int(data.get("version", 1)) < 2:
		forget_perk_sets()
	return true

func forget_perk_sets() -> void:
	#files from before the perk sets needed max ranks: they unlock again (in _ready) only if they still qualify
	for achievement in all_achievements:
		if achievement.stat in PERK_SETS:
			unlocked_at.erase(achievement.id)
	for perk_set in PERK_SETS:
		stats.erase(perk_set)

func save_file() -> void:
	#SaveManager saves this whenever it saves the game, and an unlock saves it right away
	if not loaded:
		return
	var data := {"version": SAVE_VERSION, "stats": stats, "unlocked": unlocked_at}
	var file := FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Achievements save failed: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH)

func seed_from_game() -> void:
	#the first time, from a game saved before achievements: what the save shows was done already (counts it can't
	#know, like clicks, start at 0)
	note_max(COLLAPSES, GameState.collapse_count)
	note_max(RADIATION, GameState.lifetime_radiation)
	note_max(CREDITS_EARNED, GameState.credits)
	note_max(DRONES_BOUGHT, Drones.get_bought_total())
	#every Collapse took at least one run short of the Collapse run, and the runs before this one were cleared
	var runs_done := maxi(0, GameState.run_number - 1)
	note_max(CORES, runs_done + GameState.collapse_count * (GameState.COLLAPSE_MIN_RUN - 1))
	var biggest := 0
	if GameState.collapse_count > 0:
		biggest = (GameState.COLLAPSE_MIN_RUN - 1) * 2 + 1
	if runs_done > 0:
		biggest = maxi(biggest, runs_done * 2 + 1)
	#this run's smaller grids, when it has grown past them
	if GameState.current_grid_size > 1:
		biggest = maxi(biggest, GameState.current_grid_size - 2)
	note_max(GRID_CLEARED, biggest)
	save_file()
#endregion

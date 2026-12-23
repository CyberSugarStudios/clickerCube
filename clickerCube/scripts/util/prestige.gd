class_name Prestige
extends RefCounted
#the big resets: Collapse (Radiation for everything but the Religious perks), and the Big Bang

#region - COLLAPSE
static func can_collapse() -> bool:
	return GameState.run_waiting and GameState.run_number >= GameState.COLLAPSE_MIN_RUN

static func get_collapse_reward() -> int:
	var reward := sqrt(float(GameState.cycle_shards_earned))
	if GameState.has_skill(GameState.HALLOWED_RADIATION_SKILL):
		reward *= GameState.HALLOWED_RADIATION_MULT
	#Second Thoughts (a Cosmic Perk): grows each time you cancel
	return floori(reward * CosmicPerks.get_collapse_mult())

static func get_kept_perks() -> Array[SkillNodeData]:
	#owned perks that survive a Collapse on their own (Religious and Religious + Militant bridges)
	var kept: Array[SkillNodeData] = []
	for skill in GameState.all_skills:
		if skill.is_kept_through_collapse() and GameState.has_skill(skill):
			kept.append(skill)
	return kept

static func get_base_kept_ids() -> Array[StringName]:
	#what a Collapse keeps before any Reliquary: Religious and bridge perks, Clicker Drone with Faithful Drones, and
	#the low tiers with Eternal Return (a Cosmic Perk)
	var kept: Array[StringName] = []
	for skill in get_kept_perks():
		kept.append(skill.id)
	for skill in CosmicPerks.get_kept_skills():
		if not kept.has(skill.id):
			kept.append(skill.id)
	if GameState.has_skill(GameState.FAITHFUL_DRONES_SKILL) and not kept.has(GameState.CLICKER_DRONE_SKILL.id):
		kept.append(GameState.CLICKER_DRONE_SKILL.id)
	return kept

static func get_reliquary_options(reliquary: int, kept: Array[StringName]) -> Array[SkillNodeData]:
	#owned Militant or Economic perks within this Reliquary's tiers that aren't kept already
	#(by the base perks or the Reliquaries below it). Their prerequisites don't need to be kept
	var options: Array[SkillNodeData] = []
	var tiers := GameState.RELIQUARY_TIERS[reliquary]
	for skill in GameState.all_skills:
		if skill.tier < tiers.x or skill.tier > tiers.y:
			continue
		if skill.is_bridge() or skill.is_kept_through_collapse() or not GameState.has_skill(skill):
			continue
		if kept.has(skill.id):
			continue
		options.append(skill)
	return options

static func get_embassy_options(kept: Array[StringName]) -> Array[SkillNodeData]:
	#Embassy: owned Militant or Economic perks of any tier that nothing else keeps. It needs a Reliquary
	var options: Array[SkillNodeData] = []
	if not CosmicPerks.has(CosmicPerks.EMBASSY) or not GameState.has_skill(GameState.RELIQUARY_SKILLS[0]):
		return options
	for skill in GameState.all_skills:
		if skill.is_bridge() or skill.is_kept_through_collapse() or not GameState.has_skill(skill):
			continue
		if not kept.has(skill.id):
			options.append(skill)
	return options

static func get_embassy_pick(kept: Array[StringName]) -> StringName:
	for skill in get_embassy_options(kept):
		if skill.id == CosmicPerks.embassy_pick:
			return skill.id
	return &""

static func get_memory_options() -> Array[UpgradeData]:
	#Cycle Memory: every shop upgrade with a level to keep
	var options: Array[UpgradeData] = []
	if not CosmicPerks.has(CosmicPerks.CYCLE_MEMORY):
		return options
	for upgrade in CosmicPerks.shop_upgrades:
		if GameState.get_level(upgrade) > 0:
			options.append(upgrade)
	return options

static func get_memory_pick() -> UpgradeData:
	for upgrade in get_memory_options():
		if upgrade.id == CosmicPerks.memory_pick:
			return upgrade
	return null

static func get_kept_credit_fraction() -> float:
	#the share of credits a Collapse keeps: Coffers at its current rank plus Dormant Shards' Purple, at most all of them
	var fraction := GameState.get_dormant_bonus(CoreShards.Kind.PURPLE)
	var rank := GameState.get_skill_rank(GameState.COFFERS_SKILL)
	if rank > 0:
		fraction += GameState.COFFERS_FRACTIONS[mini(rank, GameState.COFFERS_FRACTIONS.size()) - 1]
	return minf(fraction, 1.0)

static func get_kept_credits() -> float:
	#the credits a Collapse keeps (Coffers and Dormant Shards)
	return GameState.credits * get_kept_credit_fraction()

static func collapse(reliquary_picks: Array[StringName] = []) -> void:
	if not can_collapse():
		return
	#work out everything that stays before anything is reset
	var kept_skills := get_base_kept_ids()
	#reliquary_picks holds one perk id per Reliquary, lowest first; each is checked against what's kept below it
	for i in mini(GameState.RELIQUARY_SKILLS.size(), reliquary_picks.size()):
		if not GameState.has_skill(GameState.RELIQUARY_SKILLS[i]):
			continue
		for skill in get_reliquary_options(i, kept_skills):
			if skill.id == reliquary_picks[i]:
				kept_skills.append(skill.id)
				break
	#Embassy (a Cosmic Perk) keeps one more perk; Cycle Memory keeps one upgrade's levels
	var embassy := get_embassy_pick(kept_skills)
	if embassy != &"":
		kept_skills.append(embassy)
	var memory := get_memory_pick()
	var memory_level := GameState.get_level(memory) if memory else 0
	var kept_credits := get_kept_credits()
	var kept_drones := Drones.get_kept_counts(kept_skills)

	var reward := get_collapse_reward()
	GameState.radiation += reward
	GameState.lifetime_radiation += reward
	GameState.collapse_count += 1
	Achievements.add(Achievements.COLLAPSES)
	Achievements.add(Achievements.RADIATION, reward)

	#Fast Track, Rebound and Second Thoughts (Cosmic Perks) note the Collapse while the run it happened on is known
	CosmicPerks.note_collapse(GameState.run_number)
	GameState.credits = kept_credits
	GameState.core_shards.assign([0, 0, 0])
	GameState.cycle_shards_earned = 0
	GameState.upgrade_levels.clear()
	if memory and memory_level > 0:
		GameState.upgrade_levels[memory.id] = memory_level
	GameState.drone_counts = kept_drones
	GameState.hatched_drones = mini(GameState.hatched_drones, Drones.get_bought(Drones.BASIC))
	GameState.free_drone_sold = false
	GameState.unlocked_skills = kept_skills
	#ranks only stay for the perks that stay
	for id in GameState.skill_ranks.keys():
		if id not in kept_skills:
			GameState.skill_ranks.erase(id)
	GameState.run_number = 1
	if GameState.has_skill(GameState.PILGRIMAGE_SKILL):
		#Pilgrimage skips the first runs, but still pays their Core Shards
		for run in range(1, GameState.PILGRIMAGE_START_RUN):
			CoreShards.add(CoreShards.get_mix(run, CoreShards.get_random_lean(), randi()))
		GameState.cycle_shards_earned = CoreShards.get_total()
		GameState.run_number = GameState.PILGRIMAGE_START_RUN
	#you stay in the galaxy to spend the new Radiation; Continue then offers black holes for the
	#first run, which is played as if abandoned (run_number doesn't go up)
	GameState.choice_seed = randi()
	GameState.run_waiting = true
	GameState.run_abandoned = true
	GameState.current_grid_size = 0
	GameState.current_layer = -1
	GameState.recalc_stats()

	GameState.credits_changed.emit(GameState.credits)
	GameState.core_shards_changed.emit(CoreShards.get_total())
	GameState.radiation_changed.emit(GameState.radiation)
	GameState.upgrades_changed.emit()
	GameState.skills_changed.emit()
	GameState.collapsed.emit()
#endregion

#region - BIG BANG
static func big_bang() -> void:
	#the universe starts over on the first run, a single cube: credits, Core Shards, every perk, Radiation and its
	#perks, cap raises and Collapses all reset. Achievements and Cosmic Perks keep their own files, so they're all
	#that's left (and the Stats panel's open sections, which are only how you like it laid out)
	#Dark Matter first, while this universe's Radiation is still there to pay it; every Cosmic Perk is refunded
	CosmicPerks.big_bang()
	GameState.get_tree().call_group(CubeGrid.GROUP, "clear_grid")
	SaveManager.take_saved_cubes()
	var closed_sections := GameState.stats_closed_sections.duplicate()
	#an empty save is a new game; these keys keep it from being read as a save from before they existed
	GameSave.load_data({"skill_ranks": {}, "cycle_shards_earned": 0, "lifetime_radiation": 0,
		"stats_open": GameState.stats_open, "stats_closed_sections": closed_sections})
	GameState.click_hits_landed = 0
	#between runs, with run 1 still to play: the Cosmic Perks panel opens to spend the Dark Matter first (see
	#GalaxyScreen), and a game closed before then starts run 1 when it loads
	GameState.run_waiting = true
	GameState.run_abandoned = true
	Achievements.add(Achievements.BIG_BANGS)

	GameState.credits_changed.emit(GameState.credits)
	GameState.core_shards_changed.emit(CoreShards.get_total())
	GameState.radiation_changed.emit(GameState.radiation)
	GameState.radiation_perks_changed.emit()
	GameState.upgrades_changed.emit()
	GameState.skills_changed.emit()
	GameState.big_banged.emit()
#endregion

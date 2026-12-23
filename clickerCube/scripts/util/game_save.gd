class_name GameSave
extends RefCounted
#GameState's part of the save: what's written, and reading it back. Old saves are read too: renamed and removed
#perks and upgrades move to their new ids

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

static func get_data() -> Dictionary:
	return {
		"credits": GameState.credits,
		"core_shards": GameState.core_shards,
		"run_lean": GameState.run_lean,
		"run_seed": GameState.run_seed,
		"choice_seed": GameState.choice_seed,
		"run_number": GameState.run_number,
		"run_waiting": GameState.run_waiting,
		"run_abandoned": GameState.run_abandoned,
		"collapse_count": GameState.collapse_count,
		"radiation": GameState.radiation,
		"lifetime_radiation": GameState.lifetime_radiation,
		"cycle_shards_earned": GameState.cycle_shards_earned,
		"upgrade_levels": GameState.upgrade_levels,
		"drone_counts": GameState.drone_counts,
		"free_drone_sold": GameState.free_drone_sold,
		"hatched_drones": GameState.hatched_drones,
		"cap_raises": GameState.cap_raises,
		"radiation_perks": GameState.radiation_perk_levels,
		"bulk_amount": GameState.bulk_amount,
		"unlocked_skills": GameState.unlocked_skills,
		"skill_ranks": GameState.skill_ranks,
		"stats_open": GameState.stats_open,
		"stats_closed_sections": GameState.stats_closed_sections,
		"reliquary_memory": GameState.reliquary_memory,
		"current_grid_size": GameState.current_grid_size,
		"current_layer": GameState.current_layer,
	}

static func load_data(data: Dictionary) -> void:
	# Saves from before the Credits rename stored credits as "gold".
	GameState.credits = float(data.get("credits", data.get("gold", 0.0)))
	GameState.core_shards = CoreShards.from_save(data.get("core_shards", 0))
	GameState.run_lean = int(data.get("run_lean", CoreShards.get_random_lean())) as CoreShards.Kind
	GameState.run_seed = int(data.get("run_seed", randi()))
	GameState.choice_seed = int(data.get("choice_seed", randi()))
	GameState.run_number = int(data.get("run_number", 1))
	GameState.run_waiting = bool(data.get("run_waiting", false))
	GameState.run_abandoned = bool(data.get("run_abandoned", false))
	GameState.collapse_count = int(data.get("collapse_count", 0))
	GameState.radiation = int(data.get("radiation", 0))
	# Saves from before Radiation could be spent: everything earned is still unspent.
	GameState.lifetime_radiation = int(data.get("lifetime_radiation", GameState.radiation))
	# Saves from before Collapse existed: assume every run so far paid its shards (1 + 2 + ... + run).
	@warning_ignore("integer_division")
	var shards_so_far := GameState.run_number * (GameState.run_number + 1) / 2
	GameState.cycle_shards_earned = int(data.get("cycle_shards_earned", shards_so_far))

	# Saves from before the Metal and Gem rework: renamed upgrades and perks move to their new ids.
	GameState.upgrade_levels.clear()
	var levels: Dictionary = data.get("upgrade_levels", {})
	for id in levels:
		GameState.upgrade_levels[RENAMED_UPGRADES.get(StringName(id), StringName(id))] = int(levels[id])

	# Saves from before drone types bought drones as a shop upgrade: they're all Basic Drones now.
	GameState.drone_counts.clear()
	var drones: Dictionary = data.get("drone_counts", {Drones.BASIC.id: GameState.upgrade_levels.get(GameState.BUY_DRONE_UPGRADE.id, 0)})
	for id in drones:
		GameState.drone_counts[StringName(id)] = int(drones[id])
	GameState.upgrade_levels.erase(GameState.BUY_DRONE_UPGRADE.id)
	GameState.free_drone_sold = bool(data.get("free_drone_sold", false))
	GameState.hatched_drones = int(data.get("hatched_drones", 0))

	GameState.cap_raises.clear()
	var raises: Dictionary = data.get("cap_raises", {})
	for id in raises:
		GameState.cap_raises[RENAMED_UPGRADES.get(StringName(id), StringName(id))] = int(raises[id])

	GameState.radiation_perk_levels.clear()
	var perks: Dictionary = data.get("radiation_perks", {})
	for id in perks:
		GameState.radiation_perk_levels[StringName(id)] = int(perks[id])
	GameState.bulk_amount = int(data.get("bulk_amount", 1))
	if GameState.bulk_amount not in GameState.BULK_AMOUNTS:
		GameState.bulk_amount = 1

	GameState.unlocked_skills.clear()
	GameState.skill_ranks.clear()
	var ranks: Dictionary = data.get("skill_ranks", {})
	for id in ranks:
		GameState.skill_ranks[StringName(id)] = int(ranks[id])
	# Saves from before Coffers (they have no skill ranks): Tithe I-III become Coffers ranks 1-3,
	# and "tithe" is now the passive-income perk, so it can't be read as an id there.
	var from_before_coffers := not data.has("skill_ranks")
	var old_tithe_rank := 0
	for id in data.get("unlocked_skills", []):
		var skill_id := StringName(id)
		if from_before_coffers and skill_id in GameState.OLD_TITHE_IDS:
			old_tithe_rank = maxi(old_tithe_rank, GameState.OLD_TITHE_IDS.find(skill_id) + 1)
			continue
		skill_id = RENAMED_SKILLS.get(skill_id, skill_id)
		if REMOVED_SKILLS.has(skill_id):
			refund_removed_skill(skill_id)
		elif skill_id not in GameState.unlocked_skills:
			GameState.unlocked_skills.append(skill_id)
	if old_tithe_rank > 0:
		GameState.unlocked_skills.append(GameState.COFFERS_SKILL.id)
		GameState.skill_ranks[GameState.COFFERS_SKILL.id] = old_tithe_rank
	# Saves from before Crusading Swarm: the old Eternal Swarm now sits on top of it, so grant it too.
	if GameState.has_skill(GameState.ETERNAL_SWARM_SKILL) and not GameState.has_skill(GameState.CRUSADING_SWARM_SKILL):
		GameState.unlocked_skills.append(GameState.CRUSADING_SWARM_SKILL.id)
	# Saves from before Golden Core had ranks: its old 4 shards buy ranks 1 and 2 (a Silver core).
	if GameState.has_skill(GameState.GOLDEN_CORE_SKILL) and not GameState.skill_ranks.has(GameState.GOLDEN_CORE_SKILL.id):
		GameState.skill_ranks[GameState.GOLDEN_CORE_SKILL.id] = 2

	GameState.stats_open = bool(data.get("stats_open", true))
	GameState.stats_closed_sections.clear()
	for section in data.get("stats_closed_sections", []):
		GameState.stats_closed_sections.append(str(section))
	GameState.reliquary_memory.clear()
	for id in data.get("reliquary_memory", []):
		GameState.reliquary_memory.append(RENAMED_SKILLS.get(StringName(str(id)), StringName(str(id))))

	GameState.current_grid_size = int(data.get("current_grid_size", 0))
	GameState.current_layer = int(data.get("current_layer", -1))

	# Offline time always counts as Auto-Continue: a run left waiting starts the next one.
	if GameState.run_waiting:
		if not GameState.run_abandoned:
			GameState.run_number += 1
		GameState.choose_black_hole(-1)
		GameState.run_waiting = false
		GameState.run_abandoned = false
		GameState.current_grid_size = 0
		GameState.current_layer = -1

	GameState.resume_pending = GameState.current_grid_size > 0
	GameState.recalc_stats()

static func refund_removed_skill(skill_id: StringName) -> void:
	#a save that owns a perk taken out of the game gets its Core Shards back, half in Red and half in Yellow
	var cost: int = REMOVED_SKILLS[skill_id]
	GameState.core_shards[CoreShards.Kind.RED] += ceili(cost / 2.0)
	GameState.core_shards[CoreShards.Kind.YELLOW] += floori(cost / 2.0)
	GameState.skill_ranks.erase(skill_id)

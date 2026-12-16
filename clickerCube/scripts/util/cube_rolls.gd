class_name CubeRolls
extends RefCounted
#what type a new cube turns out as: Explosive, a metal or gem you own, or plain. The odds are worked out once a
#frame (a new layer rolls thousands of cubes at once)

static var odds_frame: int = -1
static var explosive: float = 0.0
static var types: Array[CubeTypeData] = []
static var chances: PackedFloat64Array = []
static var total: float = 0.0
static var gems: Array[CubeTypeData] = []
static var transmutes: bool = false

static func update_odds() -> void:
	var frame := Engine.get_process_frames()
	if frame == odds_frame:
		return
	odds_frame = frame
	explosive = GameState.explosive_chance if GameState.has_skill(GameState.EXPLOSIVE_CUBES_SKILL) else 0.0
	types = RareCubes.get_rollable_rare_types()
	chances.resize(types.size())
	total = 0.0
	for i in types.size():
		chances[i] = RareCubes.get_rare_chance(types[i])
		total += chances[i]
	gems = RareCubes.get_unlocked_gems()
	transmutes = not gems.is_empty() and GameState.has_skill(RareCubes.TRANSMUTATION_SKILL)

static func choose_cube_type() -> CubeTypeData:
	#null for a plain cube
	update_odds()
	if explosive > 0.0 and randf() < explosive:
		return GameState.EXPLOSIVE_TYPE
	var rare := choose_rare_type()
	#Transmutation: metal cubes can turn out as one of your unlocked gems instead
	if transmutes and RareCubes.is_metal(rare) and randf() < RareCubes.TRANSMUTATION_CHANCE:
		return RareCubes.pick_weighted_type(gems)
	return rare

static func choose_rare_type() -> CubeTypeData:
	#one roll for every metal and gem you own: each type takes a slice of 0..1 the size of its chance,
	#and a roll past all the slices means a plain cube. If the slices add up past 1, they're scaled to fit
	update_odds()
	var roll := randf() * maxf(total, 1.0)
	for i in types.size():
		roll -= chances[i]
		if roll < 0.0:
			return types[i]
	return null

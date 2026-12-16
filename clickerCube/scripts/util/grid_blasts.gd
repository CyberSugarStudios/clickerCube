class_name GridBlasts
extends RefCounted
#Explosive Cubes' blasts: each goes off a moment (CubeGrid.explosion_delay) after its cube breaks, hitting the
#cubes around it in bands, and every Explosive Cube it breaks carries the chain on

const BLAST_SCENE: PackedScene = preload("res://scenes/fx/blast.tscn")
#each band of an Explosive Cube's blast, innermost first, takes this share of the Explosive Cube's max HP, by the
#blast's radius (each Explosion Radius level adds a band). An Explosive Cube has half a plain cube's HP, so only the
#200% band breaks plain cubes, and Metal and Gem Cubes outlast every band
const BAND_SHARES: Array[Array] = [[], [2.0], [2.0, 0.5], [2.0, 1.0, 0.5], [2.0, 1.0, 0.5, 0.25]]
#blast damage pays this many times the credits other damage does
const CREDITS_MULT: float = 1.5
#how long (microseconds) a frame spends on blasts at most. A long chain sets off hundreds at once; the ones past
#this wait for the next frame, so the chain plays out a little slower instead of the game freezing
const BUDGET_USEC: int = 5000

#every grid step from a blast's center out to its radius, for each radius (see get_offsets)
static var offsets: Dictionary[int, Array] = {}

var grid: CubeGrid
#blasts waiting to go off, oldest first (from head on), each due explosion_delay after its cube broke. clock is
#the time they're due by
var queue: Array[Dictionary] = []
var head: int = 0
var clock: float = 0.0
#how many blast flashes are showing (CubeGrid.max_blast_effects at most)
var showing: int = 0
#Chain Reaction: each blast belongs to a chain, numbered from 1; an Explosive Cube that a blast breaks joins that
#blast's chain. chain_breaks counts the cubes each chain has broken, and blasting is the chain going off right now
#(0 between blasts, when a blast starts a chain of its own)
var chain_breaks: Dictionary[int, int] = {}
var last_chain: int = 0
var blasting: int = 0

func _init(owner: CubeGrid) -> void:
	grid = owner

static func explodes(cube: Cube) -> bool:
	#only Explosive Cubes explode
	return cube.cube_type != null and cube.cube_type.explodes

static func get_reach(radius: int) -> int:
	#a cube is inside a blast of this radius when its squared distance (in grid steps) from the center is at most
	#this, which rounds the blast off like a spell's radius: radius 1 is the 3x3 square, bigger ones lose their corners
	return radius * (radius + 1)

static func get_offsets(radius: int) -> Array[Vector3i]:
	#every grid step from a blast's center out to its radius, worked out once per radius
	if offsets.has(radius):
		return offsets[radius]
	var found: Array[Vector3i] = []
	var reach := get_reach(radius)
	for x in range(-radius, radius + 1):
		for y in range(-radius, radius + 1):
			for z in range(-radius, radius + 1):
				var step := Vector3i(x, y, z)
				if step != Vector3i.ZERO and step.length_squared() <= reach:
					found.append(step)
	offsets[radius] = found
	return found

static func get_band(step: Vector3i) -> int:
	#0 for the cubes right around a blast's center (the 3x3), 1 for the band past those, and on out
	var band := 0
	while step.length_squared() > get_reach(band + 1):
		band += 1
	return band

static func get_band_shares(radius: int) -> Array[float]:
	#BAND_SHARES for this radius; past the last one listed, each band out is half the one before
	var shares: Array[float] = []
	shares.assign(BAND_SHARES[clampi(radius, 0, BAND_SHARES.size() - 1)])
	while shares.size() < radius:
		shares.append(shares[-1] * 0.5)
	return shares

func add(cube: Cube) -> void:
	#an Explosive Cube broke: its blast goes off once explosion_delay is up
	var chain := blasting
	if chain == 0:
		last_chain += 1
		chain = last_chain
	queue.append({"center": cube.grid_pos, "at": cube.position, "frame": Engine.get_process_frames(),
			"radius": GameState.explosion_radius, "hp": cube.max_hp, "due": clock + grid.explosion_delay,
			"chain": chain})

func tick(delta: float) -> void:
	#the blasts that are due, until the frame's budget runs out (a blast can queue more: a chain)
	clock += delta
	var start := Time.get_ticks_usec()
	while head < queue.size() and Time.get_ticks_usec() - start < BUDGET_USEC:
		var blast: Dictionary = queue[head]
		if blast.due > clock:
			break
		head += 1
		blasting = blast.chain
		explode(blast.center, blast.at, blast.frame, blast.radius, blast.hp)
		blasting = 0
	if head >= queue.size():
		clear()
	elif head > 256:
		queue = queue.slice(head)
		head = 0

func clear() -> void:
	#a new grid: blasts from the old one don't go off. With none waiting, every chain is over
	queue.clear()
	head = 0
	chain_breaks.clear()

func explode(center: Vector3i, at: Vector3, broke_frame: int, radius: int, blast_hp: float) -> void:
	play(at, radius)
	#each band out from the Explosive Cube takes its share of the Explosive Cube's max HP (blast_hp), and every
	#Explosive Cube in the blast breaks and carries the chain on. Blast damage pays more (CREDITS_MULT), and
	#Fiery Explosions sets the cubes it doesn't break on fire. It reaches every layer that was open when the
	#Explosive Cube broke (Deep Breach can have more than one), not ones that opened since
	var shares := get_band_shares(radius)
	var fiery := GameState.has_skill(GameState.FIERY_EXPLOSIONS_SKILL)
	var fire_damage := GameState.click_damage * GameState.explosion_damage_mult
	for step: Vector3i in get_offsets(radius):
		var cube: Cube = grid.cells.get(center + step)
		if cube == null or not grid.is_open_since(cube, broke_frame):
			continue
		var hit: float = cube.cur_hp if explodes(cube) else blast_hp * shares[get_band(step)]
		grid.payout_mult = CREDITS_MULT
		var landed := cube.take_damage(hit, LiveStats.DamageSource.EXPLOSION)
		grid.payout_mult = 1.0
		if not landed:
			continue
		if cube.is_broken:
			count_break()
		if grid.damage_numbers:
			grid.damage_numbers.spawn(hit, cube.global_position, false)
		if fiery and not cube.is_broken:
			grid.fires.burn_from_hit(cube, fire_damage, 1.0)

func count_break() -> void:
	#Chain Reaction: a blast broke a cube, one more for its chain
	var breaks: int = chain_breaks.get(blasting, 0) + 1
	chain_breaks[blasting] = breaks
	Achievements.note_max(Achievements.CHAIN, breaks)

func play(at: Vector3, radius: int) -> void:
	#an Explosive Cube's flash and shock ring, sized to its radius. A long chain only shows so many at once
	if showing >= grid.max_blast_effects:
		return
	var blast := BLAST_SCENE.instantiate() as Blast
	grid.get_effects_root().add_child(blast)
	blast.position = at
	blast.play(radius + 0.5)
	showing += 1
	blast.tree_exited.connect(func() -> void: showing -= 1)

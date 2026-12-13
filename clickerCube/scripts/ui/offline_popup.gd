extends AcceptDialog
class_name OfflinePopup
#welcome back: plays out the time you were away as if the game had been left running (see OfflineSim), moves the
#cube on to where it got to, and pays what it earned (credits and Core Shards) cut to your offline efficiency

const MIN_SECONDS: float = 60.0

@export var grid: CubeGrid

#the credit lines, filled in as they're paid
var earned_text: String = ""

func _ready() -> void:
	var away := GameState.offline_seconds
	var counted := minf(away, GameState.offline_cap_hours * 3600.0)
	if counted < MIN_SECONDS:
		return
	var result := OfflineSim.simulate(grid, counted)
	var efficiency := GameState.get_offline_efficiency()
	var shards := cut_shards(result.shards, efficiency)
	if result.get_credits() <= 0.0 and not result.has_progress():
		return
	move_on(result, shards)
	var text := "You were away for %s.\n" % format_duration(away)
	if away - counted >= MIN_SECONDS:
		text += "(Only the first %s away counts.)\n" % format_duration(counted)
	text += "\nWhile you were gone, at %d%% efficiency:\n" % roundi(efficiency * 100.0)
	if result.runs_finished > 0:
		text += "• %s finished, now on Run %d\n" % [plural(result.runs_finished, "run"), result.run_number]
		text += "• %s Core Shards (%s)\n" % [CoreShards.sum(shards), CoreShards.describe(shards)]
	elif result.layers_cleared > 0:
		text += "• %s broken\n" % plural(result.layers_cleared, "layer")
	add_credits(result.drone_credits * efficiency, "• %s credits from breaking cubes\n")
	add_credits(result.tithe_credits * efficiency, "• %s credits from Tithe\n")
	add_credits(result.zealot_credits * efficiency, "• %s credits from Zealot sacrifices\n")
	dialog_text = (text + earned_text).strip_edges()
	popup_centered.call_deferred()

func add_credits(amount: float, line: String) -> void:
	if amount <= 0.0:
		return
	earned_text += line % NumFormat.short(GameState.add_credits(amount, false))

func move_on(result: OfflineSim.Result, shards: Array[int]) -> void:
	#the runs it finished pay their (cut) Core Shards, and the cube is rebuilt where it got to
	if result.runs_finished > 0:
		CoreShards.add(shards)
		GameState.cycle_shards_earned += CoreShards.sum(shards)
		GameState.choice_seed = randi()
		GameState.core_shards_changed.emit(CoreShards.get_total())
	GameState.run_number = result.run_number
	GameState.run_lean = result.run_lean
	GameState.run_seed = result.run_seed
	if result.layers_cleared > 0:
		grid.clear_grid()
		grid.grid_size = result.grid_size
		grid.build_grid(result.grid_size, result.layer)
	grid.wear_active_layer(result.layer_progress)

static func cut_shards(shards: Array[int], efficiency: float) -> Array[int]:
	#each color times efficiency, rounded so the total is too: the leftovers go to the colors that lost the most
	var cut: Array[int] = [0, 0, 0]
	var left := roundi(CoreShards.sum(shards) * efficiency)
	var kinds: Array[int] = []
	for kind in shards.size():
		cut[kind] = floori(shards[kind] * efficiency)
		left -= cut[kind]
		kinds.append(kind)
	kinds.sort_custom(func(a: int, b: int) -> bool:
		return shards[a] * efficiency - cut[a] > shards[b] * efficiency - cut[b])
	for kind in kinds:
		if left <= 0:
			break
		cut[kind] += 1
		left -= 1
	return cut

static func plural(count: int, noun: String) -> String:
	return "%d %s%s" % [count, noun, "" if count == 1 else "s"]

static func format_duration(seconds: float) -> String:
	var total_minutes := int(seconds / 60.0)
	@warning_ignore("integer_division")
	var hours := total_minutes / 60
	var minutes := total_minutes % 60
	return "%dh %dm" % [hours, minutes] if hours > 0 else "%dm" % minutes

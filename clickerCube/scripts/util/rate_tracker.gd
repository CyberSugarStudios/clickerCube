extends RefCounted
class_name RateTracker
#adds up an amount (credits, damage, clicks) in one-second buckets and gives its average per second
#over the last few seconds, for the Stats panel. The second in progress isn't counted until it's over

var seconds: int
#one more bucket than the window, for the second in progress
var slots: int
var totals: PackedFloat64Array = []
#which second each bucket belongs to, so old buckets can be told apart from current ones
var stamps: PackedInt64Array = []
#the second the tracker started, so the average isn't watered down before it has a full window
var started_at: int

func _init(window_seconds: int = 10) -> void:
	seconds = maxi(window_seconds, 1)
	slots = seconds + 1
	totals.resize(slots)
	stamps.resize(slots)
	stamps.fill(-1)
	started_at = now()

func now() -> int:
	@warning_ignore("integer_division")
	return Time.get_ticks_msec() / 1000

func add(amount: float) -> void:
	var second := now()
	var slot := second % slots
	if stamps[slot] != second:
		stamps[slot] = second
		totals[slot] = 0.0
	totals[slot] += amount

func get_rate() -> float:
	#the average per second over the finished seconds in the window
	var second := now()
	var sum := 0.0
	for slot in slots:
		var age := second - stamps[slot]
		if stamps[slot] >= 0 and age >= 1 and age <= seconds:
			sum += totals[slot]
	var counted := clampi(second - started_at, 1, seconds)
	return sum / counted

func clear() -> void:
	stamps.fill(-1)
	started_at = now()

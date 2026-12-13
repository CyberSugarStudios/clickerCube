extends RefCounted
class_name RateTracker
#adds up an amount (credits, damage, clicks) in half-second buckets and gives its average per second
#over the last few seconds, for the Stats panel. The half second in progress isn't counted until it's over

const BUCKETS_PER_SECOND: int = 2

var seconds: int
#the window's buckets, plus one more for the one in progress
var buckets: int
var slots: int
var totals: PackedFloat64Array = []
#which half second each bucket belongs to, so old buckets can be told apart from current ones
var stamps: PackedInt64Array = []
#the half second the tracker started (or was cleared), so the average isn't watered down before it has a full window
var started_at: int

func _init(window_seconds: int = 10) -> void:
	seconds = maxi(window_seconds, 1)
	buckets = seconds * BUCKETS_PER_SECOND
	slots = buckets + 1
	totals.resize(slots)
	stamps.resize(slots)
	stamps.fill(-1)
	started_at = now()

func now() -> int:
	#the current half second
	@warning_ignore("integer_division")
	return Time.get_ticks_msec() / (1000 / BUCKETS_PER_SECOND)

func add(amount: float) -> void:
	var bucket := now()
	var slot := bucket % slots
	if stamps[slot] != bucket:
		stamps[slot] = bucket
		totals[slot] = 0.0
	totals[slot] += amount

func get_rate() -> float:
	#the average per second over the finished half seconds in the window
	var bucket := now()
	var sum := 0.0
	for slot in slots:
		var age := bucket - stamps[slot]
		if stamps[slot] >= 0 and age >= 1 and age <= buckets:
			sum += totals[slot]
	var counted := clampi(bucket - started_at, 1, buckets)
	return sum * BUCKETS_PER_SECOND / counted

func clear() -> void:
	stamps.fill(-1)
	started_at = now()

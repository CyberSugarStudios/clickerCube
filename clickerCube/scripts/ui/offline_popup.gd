extends AcceptDialog

const MIN_SECONDS: float = 60.0

@export var grid: CubeGrid

func _ready() -> void:
	var away := GameState.offline_seconds
	var counted := minf(away, GameState.offline_cap_hours * 3600.0)
	var raw_credits := calculate_offline_credits(counted)
	if raw_credits <= 0.0:
		return
	var earned := GameState.add_credits(raw_credits)
	var text := "You were away for %s.\n" % format_duration(away)
	if counted < away:
		text += "(Drones only work for %s while you're away.)\n" % format_duration(counted)
	text += "Your drones earned %s credits at %d%% efficiency." % [NumFormat.short(earned), roundi(GameState.get_offline_efficiency() * 100.0)]
	dialog_text = text
	popup_centered.call_deferred()

func calculate_offline_credits(seconds: float) -> float:
	if seconds < MIN_SECONDS:
		return 0.0
	var drones := GameState.get_drone_count()
	if drones == 0:
		return 0.0
	var damage_per_second := drones * GameState.get_drone_average_damage() / GameState.drone_click_interval
	return damage_per_second * seconds * grid.get_credits_per_hp() * GameState.get_offline_efficiency()

func format_duration(seconds: float) -> String:
	var total_minutes := int(seconds / 60.0)
	@warning_ignore("integer_division")
	var hours := total_minutes / 60
	var minutes := total_minutes % 60
	return "%dh %dm" % [hours, minutes] if hours > 0 else "%dm" % minutes

extends Resource
class_name AchievementData
#one achievement: it unlocks once its stat reaches the goal, survives every Collapse and the Big Bang, and adds its
#reward to every credit earned from then on

##what kind of number the Achievements panel shows for its progress
enum Progress { COUNT, HOURS, NONE }

@export var id: StringName
@export var display_name: String
##what it asks for, shown under its name in the Achievements panel
@export_multiline var requirement: String
##the Achievements stat it follows (one of the Achievements.STAT_ names)
@export var stat: StringName
##it unlocks once the stat reaches this
@export var goal: float = 1.0
##the +% credits it adds once unlocked
@export var reward_percent: float = 1.0
##a secret achievement shows as ??? until it's unlocked
@export var secret: bool = false
##the Achievements panel lists them by this, lowest first
@export var order: int = 0
@export var progress: Progress = Progress.COUNT

func get_progress_text(value: float) -> String:
	#how far along it is, for the Achievements panel. Nothing for a one-off (a goal of 1)
	if progress == Progress.NONE or goal <= 1.0:
		return ""
	if progress == Progress.HOURS:
		return "%s / %s hours" % [String.num(minf(value, goal) / 3600.0, 1), NumFormat.short(goal / 3600.0)]
	return "%s / %s" % [NumFormat.short(floorf(minf(value, goal))), NumFormat.short(goal)]

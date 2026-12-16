extends VBoxContainer
class_name AchievementToasts
#a short note at the top of the screen for each achievement unlocked. A few show at once; the rest wait their turn

#region - EXPORTS
@export var max_shown: int = 3
@export var fade_time: float = 0.25
@export var show_time: float = 4.0
@export var toast_width: float = 420.0
@export var name_color: Color = Color(1.0, 0.86, 0.4)
@export var reward_color: Color = Color(0.78, 0.92, 0.7)
@export var background_color: Color = Color(0.06, 0.04, 0.1, 0.94)
@export var border_color: Color = Color(1.0, 0.8, 0.3, 1.0)
#endregion

var queued: Array[AchievementData] = []
var panel_style: StyleBoxFlat

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	panel_style = StyleBoxFlat.new()
	panel_style.bg_color = background_color
	panel_style.border_color = border_color
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(6)
	panel_style.set_content_margin_all(10)
	Achievements.unlocked.connect(_on_unlocked)
	#the ones unlocked as the game started, before this was listening
	for achievement in Achievements.take_unseen():
		_on_unlocked(achievement)

func _on_unlocked(achievement: AchievementData) -> void:
	queued.append(achievement)
	show_next()

func show_next() -> void:
	while not queued.is_empty() and get_child_count() < max_shown:
		add_toast(queued.pop_front())

func add_toast(achievement: AchievementData) -> void:
	var toast := PanelContainer.new()
	toast.mouse_filter = MOUSE_FILTER_IGNORE
	toast.custom_minimum_size.x = toast_width
	toast.add_theme_stylebox_override("panel", panel_style)
	var layout := VBoxContainer.new()
	layout.mouse_filter = MOUSE_FILTER_IGNORE
	toast.add_child(layout)
	var title := Label.new()
	title.text = "Achievement unlocked: %s" % achievement.display_name
	title.add_theme_color_override("font_color", name_color)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)
	var reward := Label.new()
	reward.text = "%s   (+%s%% credits)" % [achievement.requirement, String.num(achievement.reward_percent)]
	reward.add_theme_color_override("font_color", reward_color)
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(reward)
	add_child(toast)

	toast.modulate.a = 0.0
	var tween := toast.create_tween()
	tween.tween_property(toast, "modulate:a", 1.0, fade_time)
	tween.tween_interval(show_time)
	tween.tween_property(toast, "modulate:a", 0.0, fade_time)
	tween.tween_callback(_on_toast_done.bind(toast))

func _on_toast_done(toast: Control) -> void:
	remove_child(toast)
	toast.queue_free()
	show_next()

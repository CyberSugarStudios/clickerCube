extends Control
class_name AchievementsPanel
#every achievement, unlocked or not, with its progress and reward, and the total credit bonus they add.
#Secret ones show as ??? until they're unlocked

#region - EXPORTS
@export var fade_in_time: float = 0.2
@export var unlocked_color: Color = Color(1.0, 0.86, 0.4)
@export var locked_color: Color = Color(0.62, 0.6, 0.7)
@export var detail_color: Color = Color(0.72, 0.7, 0.82)
@export var progress_width: float = 170.0
@export var secret_name: String = "???"
@export var secret_requirement: String = "A secret achievement."
#endregion

#region - ONREADY
@onready var dim: ColorRect = $Dim
@onready var summary_label: Label = %SummaryLabel
@onready var list: VBoxContainer = %List
@onready var scroll: ScrollContainer = %Scroll
@onready var close_button: Button = %CloseButton
#endregion

#region - VARS
#each achievement's row: its name, requirement and progress labels
var name_labels: Dictionary[AchievementData, Label] = {}
var detail_labels: Dictionary[AchievementData, Label] = {}
var progress_labels: Dictionary[AchievementData, Label] = {}
var fade_tween: Tween
#endregion

func _ready() -> void:
	hide()
	dim.gui_input.connect(_on_dim_input)
	close_button.pressed.connect(close)
	Achievements.unlocked.connect(refresh.unbind(1))
	build_rows()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

#region - OPEN & CLOSE
func open() -> void:
	refresh()
	scroll.scroll_vertical = 0
	show()
	if fade_tween:
		fade_tween.kill()
	modulate.a = 0.0
	fade_tween = create_tween()
	fade_tween.tween_property(self, "modulate:a", 1.0, fade_in_time)

func close() -> void:
	hide()

func _on_dim_input(event: InputEvent) -> void:
	#clicking the dark area around the panel closes it
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close()
#endregion

#region - ROWS
func build_rows() -> void:
	for achievement in Achievements.all_achievements:
		var row := HBoxContainer.new()
		var words := VBoxContainer.new()
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(words)
		var title := Label.new()
		words.add_child(title)
		var detail := Label.new()
		detail.add_theme_color_override("font_color", detail_color)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(detail)
		var progress := Label.new()
		progress.custom_minimum_size.x = progress_width
		progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		progress.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(progress)
		list.add_child(row)
		list.add_child(HSeparator.new())
		name_labels[achievement] = title
		detail_labels[achievement] = detail
		progress_labels[achievement] = progress

func refresh() -> void:
	if not is_node_ready():
		return
	summary_label.text = "%d / %d unlocked   (+%s%% credits)" % [Achievements.get_unlocked_count(),
		Achievements.all_achievements.size(), String.num(Achievements.credit_bonus_percent)]
	for achievement in Achievements.all_achievements:
		refresh_row(achievement)

func refresh_row(achievement: AchievementData) -> void:
	var done := Achievements.is_unlocked(achievement)
	var still_secret := achievement.secret and not done
	var title := name_labels[achievement]
	title.text = secret_name if still_secret else achievement.display_name
	title.add_theme_color_override("font_color", unlocked_color if done else locked_color)
	detail_labels[achievement].text = secret_requirement if still_secret else "%s   (+%s%% credits)" % [
		achievement.requirement, String.num(achievement.reward_percent)]
	var progress := progress_labels[achievement]
	if done:
		progress.text = "Unlocked"
		return
	var so_far := "" if still_secret else achievement.get_progress_text(Achievements.get_stat(achievement.stat))
	progress.text = so_far if so_far != "" else "Locked"
#endregion

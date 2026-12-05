extends Label
class_name DamageNumber

@export var rise_distance: float = 40.0
@export var rise_time: float = 0.4
@export var fade_time: float = 0.2

func setup(amount: float, screen_pos: Vector2, is_crit: bool, color: Color = Color.WHITE, small: bool = false) -> void:
	text = NumFormat.short(amount)
	var jitter := Vector2(randf_range(-15.0, 15.0), 0.0)
	position = screen_pos - custom_minimum_size / 2.0 + jitter
	if is_crit:
		add_theme_font_size_override("font_size", 40)
		add_theme_color_override("font_color", Color.RED)
	else:
		add_theme_color_override("font_color", color)
	if small:
		add_theme_font_size_override("font_size", 16)
		add_theme_constant_override("outline_size", 4)
		rise_distance *= 0.5

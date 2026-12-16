extends CanvasLayer
class_name BigBangEffect
#the Big Bang: the galaxy's black hole implodes to a point, the screen bursts white, and the new universe fades in.
#Made by the galaxy screen, over everything else, and frees itself when it's done

##the screen is all white: the reset happens behind it
signal flashed

const LAYER: int = 100
#the black hole shrinking and spinning down to a point
const IMPLODE_TIME: float = 0.8
const SPIN: float = TAU * 1.5
#the white burst, how long it holds, and the fade back to the game
const FLASH_TIME: float = 0.2
const HOLD_TIME: float = 0.25
const FADE_TIME: float = 1.0

var white: ColorRect

func _ready() -> void:
	layer = LAYER
	white = ColorRect.new()
	white.color = Color(1.0, 1.0, 1.0, 0.0)
	#clicks stop here until the new run has faded in
	white.mouse_filter = Control.MOUSE_FILTER_STOP
	white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(white)

func play(black_hole: Control) -> void:
	var tween := create_tween()
	if black_hole:
		black_hole.pivot_offset = black_hole.size / 2.0
		tween.tween_property(black_hole, "scale", Vector2.ZERO, IMPLODE_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(black_hole, "rotation", SPIN, IMPLODE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(white, "color:a", 1.0, FLASH_TIME).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_callback(flashed.emit)
	tween.tween_interval(HOLD_TIME)
	tween.tween_property(white, "color:a", 0.0, FADE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(queue_free)

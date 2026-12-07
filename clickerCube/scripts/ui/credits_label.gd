extends Label

func _ready() -> void:
	GameState.credits_changed.connect(_on_credits_changed)
	_on_credits_changed(GameState.credits)

func _on_credits_changed(new_amount: float) -> void:
	text = "Credits: " + NumFormat.short(new_amount)

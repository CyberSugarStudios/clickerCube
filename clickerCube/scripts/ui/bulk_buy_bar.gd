extends HBoxContainer
#Bulk Buying's x1 / x5 / x10 / Max buttons above the shop, hidden until that Radiation perk is bought

var buttons: Dictionary[int, Button] = {}

func _ready() -> void:
	var group := ButtonGroup.new()
	for amount in GameState.BULK_AMOUNTS:
		var button := Button.new()
		button.text = "Max" if amount == GameState.BULK_MAX else "x%d" % amount
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(GameState.set_buy_amount.bind(amount))
		add_child(button)
		buttons[amount] = button
	GameState.radiation_perks_changed.connect(refresh)
	GameState.upgrades_changed.connect(refresh)
	refresh()

func refresh() -> void:
	visible = GameState.has_radiation_perk(GameState.BULK_BUYING_PERK)
	var current := GameState.get_buy_amount()
	if buttons.has(current):
		buttons[current].set_pressed_no_signal(true)

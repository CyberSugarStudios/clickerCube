extends Button

@export var upgrade: UpgradeData

func _ready() -> void:
	#the sci-fi font runs wide, so long names wrap instead of stretching the shop
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pressed.connect(_on_pressed)
	GameState.credits_changed.connect(refresh.unbind(1))
	GameState.upgrades_changed.connect(refresh)
	GameState.skills_changed.connect(refresh)
	refresh()

func refresh() -> void:
	#hidden until its skill is unlocked, and hidden again once it reaches its current cap
	var unlocked := upgrade.required_skill == null or GameState.has_skill(upgrade.required_skill)
	visible = unlocked and not GameState.is_upgrade_maxed(upgrade)
	if not visible:
		return
	var level := GameState.get_level(upgrade)
	var max_level := GameState.get_max_level(upgrade)
	var level_text := "Lv %d" % level
	if max_level >= 0:
		level_text = "Lv %d/%d" % [level, max_level]
	var cost := GameState.get_upgrade_cost(upgrade)
	text = "%s (%s)\nCost: %s" % [upgrade.display_name, level_text, NumFormat.short(cost)]
	disabled = GameState.credits < cost

func _on_pressed() -> void:
	GameState.try_buy(upgrade)

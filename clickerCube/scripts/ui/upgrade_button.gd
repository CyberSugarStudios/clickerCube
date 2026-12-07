extends Button

@export var upgrade: UpgradeData

func _ready() -> void:
	pressed.connect(_on_pressed)
	GameState.credits_changed.connect(refresh.unbind(1))
	GameState.upgrades_changed.connect(refresh)
	GameState.skills_changed.connect(refresh)
	refresh()

func refresh() -> void:
	#hidden until its skill is unlocked, and hidden again once it's maxed
	var level := GameState.get_level(upgrade)
	var unlocked := upgrade.required_skill == null or GameState.has_skill(upgrade.required_skill)
	visible = unlocked and not upgrade.is_maxed(level)
	if not visible:
		return
	var level_text := "Lv %d" % level
	if upgrade.max_level > 0:
		level_text = "Lv %d/%d" % [level, upgrade.max_level]
	var cost := GameState.get_upgrade_cost(upgrade)
	text = "%s (%s)\nCost: %s" % [upgrade.display_name, level_text, NumFormat.short(cost)]
	disabled = GameState.credits < cost

func _on_pressed() -> void:
	GameState.try_buy(upgrade)

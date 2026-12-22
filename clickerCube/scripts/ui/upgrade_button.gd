extends Button

@export var upgrade: UpgradeData

func _ready() -> void:
	#the sci-fi font runs wide, so long names wrap instead of stretching the shop
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	#Bargain Bin (a Cosmic Perk) looks through every upgrade the shop shows
	CosmicPerks.add_shop_upgrade(upgrade)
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
	#with Bulk Buying, one press can buy several levels; show how many and what they cost together
	var count := GameState.get_buy_count(upgrade)
	var cost := GameState.get_levels_cost(upgrade, count)
	var count_text := " x%d" % count if GameState.get_buy_amount() != 1 and not upgrade.has_level_names() else ""
	#upgrades that unlock something each level say what the next level unlocks instead
	var name_text := "%s (%s)" % [upgrade.display_name, level_text]
	if upgrade.has_level_names():
		name_text = upgrade.get_level_name(level)
	var bargain_text := " (Bargain!)" if CosmicPerks.is_bargain(upgrade) else ""
	text = "%s\nCost%s: %s%s" % [name_text, count_text, NumFormat.short(cost), bargain_text]
	disabled = GameState.credits < cost

func _on_pressed() -> void:
	GameState.try_buy(upgrade)

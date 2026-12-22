extends Button

#Autobuyer (a Cosmic Perk): the tick box in the button's corner
const AUTO_BOX_MARGIN: float = 4.0

@export var upgrade: UpgradeData

var auto_box: CheckBox

func _ready() -> void:
	#the sci-fi font runs wide, so long names wrap instead of stretching the shop
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	#Bargain Bin (a Cosmic Perk) looks through every upgrade the shop shows
	CosmicPerks.add_shop_upgrade(upgrade)
	add_auto_box()
	CosmicPerks.changed.connect(refresh)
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
	#Bargain Bin and Insider Trading (Cosmic Perks) mark the upgrade they cut the price of
	text = "%s\nCost%s: %s%s" % [name_text, count_text, NumFormat.short(cost), ShopPerks.get_tags(upgrade)]
	auto_box.visible = CosmicPerks.has(CosmicPerks.AUTOBUYER)
	auto_box.set_pressed_no_signal(CosmicPerks.is_auto_bought(upgrade))
	disabled = GameState.credits < cost

func add_auto_box() -> void:
	#a small tick box in the top right corner; it takes its own clicks, so ticking it doesn't buy
	auto_box = CheckBox.new()
	auto_box.tooltip_text = "Autobuyer: buy this whenever it's the cheapest ticked upgrade you can afford."
	auto_box.focus_mode = Control.FOCUS_NONE
	add_child(auto_box)
	auto_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(AUTO_BOX_MARGIN))
	auto_box.toggled.connect(_on_auto_toggled)
	auto_box.visible = false

func _on_auto_toggled(on: bool) -> void:
	CosmicPerks.set_auto_bought(upgrade, on)

func _on_pressed() -> void:
	GameState.try_buy(upgrade)

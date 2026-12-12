extends Button
class_name DroneShopButton
#the shop's Drones button, shown once Clicker Drone is bought: opens the Drones menu beside the shop, where
#each type of drone is bought and sold

@export var menu: DroneMenu

func _ready() -> void:
	#the sci-fi font runs wide, so long text wraps instead of stretching the shop
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pressed.connect(_on_pressed)
	GameState.skills_changed.connect(refresh)
	GameState.upgrades_changed.connect(refresh)
	refresh()

func refresh() -> void:
	visible = Drones.has_drones()
	if not visible:
		return
	#the price of one more Basic Drone, the cheapest type
	text = "Drones (%d)\nBuy from %s" % [Drones.get_total(), NumFormat.short(Drones.get_buy_cost(Drones.BASIC, 1))]

func _on_pressed() -> void:
	menu.open(self)

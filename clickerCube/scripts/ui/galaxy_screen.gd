extends Control
class_name GalaxyScreen
#the galaxy between runs: the faction perk tree, Continue, and the black hole at its center,
#which opens the Black Hole panel (Collapse, Radiation, cap raises, the Big Bang and its Cosmic Perks). After a Collapse you stay here
#to spend what you have. Except before the very first run, Continue offers black holes to choose from. Each faction's Core Shards show in its column header, and Exchange
#(bottom left) trades one color for another

@onready var black_hole_button: Button = $BlackHoleButton
@onready var continue_button: Button = $ContinueButton
@onready var info_label: Label = $InfoLabel
@onready var black_hole_panel: BlackHolePanel = $BlackHolePanel
@onready var cosmic_perks_panel: CosmicPerksPanel = $CosmicPerksPanel
@onready var black_hole_choice: BlackHoleChoice = $BlackHoleChoice
@onready var exchange_button: Button = $ExchangeButton
@onready var exchange_dialog: ExchangeDialog = $ExchangeDialog

#right after a Big Bang: closing the Cosmic Perks panel starts the new universe's first run
var launch_after_perks: bool = false

func _ready() -> void:
	hide()
	black_hole_button.pressed.connect(black_hole_panel.open)
	continue_button.pressed.connect(_on_continue_pressed)
	exchange_button.pressed.connect(exchange_dialog.open)
	black_hole_choice.picked.connect(start_run)
	black_hole_panel.big_bang_confirmed.connect(play_big_bang)
	black_hole_panel.cosmic_perks_requested.connect(cosmic_perks_panel.open.bind(false))
	cosmic_perks_panel.closed.connect(_on_cosmic_perks_closed)
	GameState.core_shards_changed.connect(refresh.unbind(1))
	GameState.radiation_changed.connect(refresh.unbind(1))
	GameState.run_completed.connect(refresh.unbind(1))
	GameState.collapsed.connect(refresh)
	refresh()

func open() -> void:
	black_hole_panel.hide()
	cosmic_perks_panel.hide()
	refresh()
	show()

func refresh() -> void:
	#one line, so the perk tree can use the rest of the screen
	info_label.text = "%s: %d   (lifetime bonus +%d%%)" % [
		GameState.COLLAPSE_CURRENCY_NAME, GameState.radiation, GameState.get_lifetime_bonus_percent()]
	#the black hole hints when a Collapse is ready
	black_hole_button.tooltip_text = "The Black Hole: Collapse is ready" if Prestige.can_collapse() else "The Black Hole"
	exchange_button.disabled = not CoreShards.can_exchange()
	exchange_button.tooltip_text = "Trade %d Core Shards of one color for 1 of another" % CoreShards.EXCHANGE_RATE
	if exchange_button.disabled:
		exchange_button.tooltip_text += "\n(needs %d of one color)" % CoreShards.EXCHANGE_RATE

func _on_continue_pressed() -> void:
	if CoreShards.has_choice():
		black_hole_choice.open()
	else:
		start_run(-1)

func start_run(lean: int) -> void:
	launch_after_perks = false
	hide()
	GameState.start_next_run(lean)

func _on_cosmic_perks_closed() -> void:
	#after a Big Bang, you spend your Dark Matter first, then the first run starts
	if launch_after_perks:
		start_run(-1)

func play_big_bang() -> void:
	#the black hole implodes and the screen goes white; behind the white, everything resets and the Cosmic Perks
	#panel opens to spend the new Dark Matter (closing it starts run 1)
	var effect := BigBangEffect.new()
	get_tree().root.add_child(effect)
	effect.flashed.connect(_on_big_bang_flashed)
	effect.play(black_hole_button)

func _on_big_bang_flashed() -> void:
	black_hole_button.scale = Vector2.ONE
	black_hole_button.rotation = 0.0
	Prestige.big_bang()
	open()
	launch_after_perks = true
	cosmic_perks_panel.open(true)

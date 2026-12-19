extends PanelContainer
#the Stats panel just under the three HP bars (left of the Restart and Abandon buttons), unlocked by the Telemetry Radiation perk: live damage, income, odds
#and progress. The header button opens and closes the whole panel and each section folds on its own;
#both are saved. Measured numbers ("per second") come from LiveStats, averaged over its last WINDOW seconds

#region - CONSTS
#top to bottom; a section only shows once it has something in it
const SECTIONS: Array[String] = ["Damage", "Clicking", "Drones", "Income", "Special Cubes", "Fire", "Progress"]
const OPEN_ARROW: String = "▼"
const CLOSED_ARROW: String = "▶"
#endregion

#region - EXPORTS
@export var grid: CubeGrid
##the panel sits just below this (the row of run buttons under the HP bars), lined up with its left edge, and
##follows it if it moves
@export var below: Control
@export var gap: float = 6.0
##room kept free at the bottom of the screen; past that, the stats scroll
@export var bottom_margin: float = 8.0
##seconds between updates while the panel is open
@export var refresh_interval: float = 0.5
@export var row_font_size: int = 12
@export var section_font_size: int = 13
@export var name_color: Color = Color(0.68, 0.76, 0.86)
@export var value_color: Color = Color(0.92, 0.97, 1.0)
@export var section_color: Color = Color(0.55, 0.85, 1.0)
#endregion

#region - ONREADY
@onready var header: Button = $Layout/Header
@onready var scroll: ScrollContainer = $Layout/Scroll
@onready var sections_box: VBoxContainer = $Layout/Scroll/Sections
#endregion

#region - VARS
var refresh_timer: float = 0.0
#each section's fold button and its grid of name and value labels
var section_buttons: Dictionary[String, Button] = {}
var section_grids: Dictionary[String, GridContainer] = {}
#this update's stats, by section: each row is [name, value, tooltip]
var rows: Dictionary[String, Array] = {}
var adding_to: String = ""
#endregion

func _ready() -> void:
	for section in SECTIONS:
		make_section(section)
	header.pressed.connect(_on_header_pressed)
	GameState.radiation_perks_changed.connect(refresh)
	GameState.skills_changed.connect(refresh)
	GameState.upgrades_changed.connect(refresh)
	sections_box.minimum_size_changed.connect(queue_fit)
	get_viewport().size_changed.connect(queue_fit)
	if below:
		below.item_rect_changed.connect(follow_below)
	follow_below()
	refresh()

func _process(delta: float) -> void:
	if not visible or not GameState.stats_open:
		return
	refresh_timer -= delta
	if refresh_timer <= 0.0:
		refresh_timer = refresh_interval
		fill_stats()

func refresh() -> void:
	#shown once Telemetry is bought; the stats only update while the panel is open
	visible = GameState.has_radiation_perk(GameState.TELEMETRY_PERK)
	header.text = "Stats %s" % (OPEN_ARROW if GameState.stats_open else CLOSED_ARROW)
	scroll.visible = GameState.stats_open
	if visible and GameState.stats_open:
		fill_stats()
	queue_fit()

#region - LAYOUT
func make_section(section: String) -> void:
	#a flat button with the section's name that folds it, over a two-column grid of stats
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override(&"font_size", section_font_size)
	for color_name in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(color_name, section_color)
	button.pressed.connect(_on_section_pressed.bind(section))
	sections_box.add_child(button)
	section_buttons[section] = button

	var stat_grid := GridContainer.new()
	stat_grid.columns = 2
	stat_grid.add_theme_constant_override(&"h_separation", 12)
	stat_grid.add_theme_constant_override(&"v_separation", 1)
	sections_box.add_child(stat_grid)
	section_grids[section] = stat_grid

func make_label(color: Color, align: HorizontalAlignment, expand: bool) -> Label:
	#hover text wraps, so long explanations stay on screen
	var label := WrapTooltipLabel.new()
	#the name column takes the spare width, so the values line up on the right
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override(&"font_size", row_font_size)
	label.add_theme_color_override(&"font_color", color)
	label.horizontal_alignment = align
	#labels ignore the mouse by default; these pass it on so their tooltips work
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	return label

func follow_below() -> void:
	#the bar is inside the HP bars box, so go by where it is on screen
	if below:
		global_position = below.global_position + Vector2(0.0, below.size.y + gap)
	queue_fit()

func queue_fit() -> void:
	#sizes settle at the end of the frame, so measure then
	fit_height.call_deferred()

func fit_height() -> void:
	#the list is as tall as its stats, but stops short of the bottom of the screen and scrolls past that
	var content := sections_box.get_combined_minimum_size().y
	var fixed := get_combined_minimum_size().y - scroll.custom_minimum_size.y
	var room := get_viewport_rect().size.y - bottom_margin - position.y - fixed
	scroll.custom_minimum_size.y = clampf(content, 0.0, maxf(room, 0.0)) if GameState.stats_open else 0.0
	reset_size()
#endregion

#region - SHOWING STATS
func fill_stats() -> void:
	rows.clear()
	add_damage_stats()
	add_click_stats()
	add_drone_stats()
	add_income_stats()
	add_special_cube_stats()
	add_fire_stats()
	add_progress_stats()
	for section in SECTIONS:
		show_section(section, rows.get(section, []))

func show_section(section: String, list: Array) -> void:
	var button := section_buttons[section]
	var stat_grid := section_grids[section]
	var is_open := is_section_open(section)
	button.visible = not list.is_empty()
	button.text = "%s %s" % [OPEN_ARROW if is_open else CLOSED_ARROW, section]
	stat_grid.visible = is_open and not list.is_empty()
	if not stat_grid.visible:
		return
	#labels are made as needed and reused; spare ones are hidden
	while stat_grid.get_child_count() < list.size() * 2:
		stat_grid.add_child(make_label(name_color, HORIZONTAL_ALIGNMENT_LEFT, true))
		stat_grid.add_child(make_label(value_color, HORIZONTAL_ALIGNMENT_RIGHT, false))
	@warning_ignore("integer_division")
	for i in stat_grid.get_child_count() / 2:
		var name_label := stat_grid.get_child(i * 2) as Label
		var value_label := stat_grid.get_child(i * 2 + 1) as Label
		var shown := i < list.size()
		name_label.visible = shown
		value_label.visible = shown
		if shown:
			var row: Array = list[i]
			name_label.text = row[0]
			value_label.text = row[1]
			name_label.tooltip_text = row[2]
			value_label.tooltip_text = row[2]
			value_label.add_theme_color_override(&"font_color", row[3])

func start_section(section: String) -> void:
	adding_to = section
	if not rows.has(section):
		rows[section] = []

func add(stat_name: String, value: String, tooltip: String = "", color: Color = Color.TRANSPARENT) -> void:
	#the value is drawn in value_color unless the row brings its own (the Core Shard colors)
	rows[adding_to].append([stat_name, value, tooltip, value_color if color == Color.TRANSPARENT else color])
#endregion

#region - THE STATS
func add_damage_stats() -> void:
	start_section("Damage")
	var total := LiveStats.get_total_damage_rate()
	add("Total per second", num(total), "All damage dealt on this layer (over its last %d seconds), from every source." % LiveStats.WINDOW)
	for source: LiveStats.DamageSource in LiveStats.DamageSource.values():
		if not is_source_unlocked(source):
			continue
		var rate := LiveStats.get_damage_rate(source)
		var share := rate / total if total > 0.0 else 0.0
		add("  " + LiveStats.DAMAGE_SOURCE_NAMES[source], "%s (%s)" % [num(rate), pct(share)],
			"Damage per second from %s, and its share of the total." % LiveStats.DAMAGE_SOURCE_NAMES[source].to_lower())
	if grid:
		add("Layer cleared in", duration(grid.get_active_layer_hp(), total), "At the current damage per second.")
		add("Cube cleared in", duration(grid.total_hp, total), "Every layer left, at the current damage per second.")

func add_click_stats() -> void:
	start_section("Clicking")
	add("Damage per hit", num(GameState.get_click_damage(false)))
	add("Crit chance", pct(GameState.crit_chance))
	add("Crit damage", mult(GameState.crit_mult))
	var static_every := int(GameState.get_radiation_perk_value(GameState.STATIC_CHARGE_PERK))
	if static_every > 0:
		add("Sure crit", "every %s hit" % ordinal(static_every), "Static Charge.")
	var hits := GameState.get_click_hits()
	if hits > 1:
		add("Hits per click", str(hits), "Echo: each hit rolls its own crit.")
	add("Average per click", num(LiveStats.get_average_click_damage()),
		"Crits%s included. Fracture, splash and fire come on top." % (" and every Echo hit" if hits > 1 else ""))
	var fracture := GameState.get_radiation_perk_value(GameState.FRACTURE_PERK)
	if fracture > 0.0:
		add("Fracture", "+%s%% max HP" % trim(fracture), "Each click hit also deals this share of the block's max HP (not the core).")
	if GameState.has_skill(GameState.SPLASH_SKILL):
		add("Splash", pct(GameState.splash_fraction), "Of each hit's damage, to every touching block (Explosive Drones' capsules too).")
	if GameState.has_radiation_perk(GameState.EVENT_HORIZON_PERK):
		add("Damage to core", mult(GameState.get_core_click_mult()), "Event Horizon.")
	add("Clicks per second", trim(LiveStats.clicks.get_rate()),
		"Over the last %d seconds." % LiveStats.WINDOW)

func add_drone_stats() -> void:
	var drones := Drones.get_total()
	if drones == 0:
		return
	start_section("Drones")
	add("Drones", str(drones))
	if GameState.resale_bonus > 0.0:
		add("Sell value", pct(Drones.get_sell_share()), "Resale Value: the share of a drone's price that selling gives back.")
	if Drones.get_owned(Drones.BASIC) == drones:
		add("Attacks per second", trim(1.0 / Drones.get_interval(Drones.BASIC)), "For each drone.")
	else:
		#with more than one type, a row each: how many, and how often each one attacks
		for type in Drones.TYPES:
			if Drones.get_owned(type) == 0:
				continue
			if type.attack_style == DroneTypeData.AttackStyle.FLAME:
				add("  %ss" % type.display_name, "%d, nonstop" % Drones.get_owned(type),
					"How many you own; their flames never stop. " + type.description)
			else:
				add("  %ss" % type.display_name, "%d at %s/s" % [Drones.get_owned(type), trim(1.0 / Drones.get_interval(type))],
					"How many you own, and attacks per second for each. " + type.description)
	var tethers := Drones.get_tether_count()
	if tethers > 1:
		add("Tethers", str(tethers), "Every attack: beams for each Basic Drone, capsules for each Explosive Drone, "
			+ "side-by-side flame streams for each Incendiary Drone, and cubes turned at once for each Merchant Drone.")
	if Drones.get_owned(Drones.MERCHANT) > 0:
		add("Merchant steps", "%ss to %ss" % [trim(Drones.get_merchant_step_time(0)), trim(Drones.get_merchant_step_time(RareCubes.CUBE_LADDER.size() - 1))],
			"How long one Merchant beam takes to turn a cube one step up: plain to Copper first, Ruby to Diamond last. Each tether holds a cube of its own (beams that have to share a cube add up their time), and Drone Click Rate speeds it up.")
		if GameState.has_skill(Drones.LAPIDARY_SKILL):
			add("Merchant polishing", "%ss a click" % trim(Drones.get_merchant_polish_time()),
				"Lapidary: how long one Merchant beam takes for each polish click on a Gem Cube. They polish a gem before turning it up, finish polishing one they turned up, and polish Diamonds once there's nothing left to turn up.")
		var beams := Drones.get_owned(Drones.MERCHANT) * tethers
		add("Merchant appraisal", "+%s core credits" % pct(beams * Drones.MERCHANT_APPRAISAL),
			"Once only the core is left, Merchant Drones join the ring around it and appraise it: each of their beams on it adds %s to the credits it pays (with all %d on)." % [pct(Drones.MERCHANT_APPRAISAL), beams])
	if Drones.get_owned(Drones.ZEALOT) > 0:
		var zealots := Drones.get_owned(Drones.ZEALOT)
		add("Zealot dive", "%s of core, +%d shards" % [pct(Drones.ZEALOT_CORE_DAMAGE * zealots), zealots],
			"Once the run's core is exposed, each Zealot Drone dives into it for %s of its max HP and is gone until the next run. Each one also adds 1 Core Shard to the run." % pct(Drones.ZEALOT_CORE_DAMAGE))
	if Drones.get_owned(Drones.INCENDIARY) > 0:
		add("Incendiary strafe", "%d cubes" % Drones.get_strafe_length(),
			"Cubes each Incendiary strafing run reaches: 3, times your Drone Click Rate speed-up. Every one catches fire.")
	add("Damage per hit", num(Drones.get_damage(Drones.BASIC)), "A Basic Drone's beam.")
	if Drones.get_owned(Drones.EXPLOSIVE) > 0:
		add("  Explosive hit", num(Drones.get_damage(Drones.EXPLOSIVE)),
			"A Basic Drone's hit times half your Explosion Damage (x%s)." % trim(GameState.explosion_damage_mult))
		add("  Explosive splash", "%s (%s)" % [num(Drones.get_damage(Drones.EXPLOSIVE) * GameState.splash_fraction), pct(GameState.splash_fraction)],
			"Each capsule also hits every touching block for your splash strength's share of its hit.")
	if Drones.get_owned(Drones.INCENDIARY) > 0:
		add("  Incendiary flame", "%s/s" % num(Drones.get_flame_dps(Drones.INCENDIARY)),
			"Each flame stream, to the cube under it while strafing: a Basic Drone's hit times your Burn Damage, every second, sped up by Drone Click Rate. It never crits.")
		add("  Hovering flame speed", mult(Drones.get_flame_hold_mult()),
			"Once everything burns (or on the core), an Incendiary Drone hovers over cubes and each stream hits this many times as often, each hit as big as a strafing one: half your crit multiplier, or all of it with Mercenary Contracts.")
	if GameState.has_skill(GameState.MERC_CONTRACTS_SKILL):
		add("Crit chance", pct(GameState.crit_chance * GameState.MERC_CRIT_SHARE), "Mercenary Contracts. Incendiary flames never crit.")
		add("Crit damage", mult(Drones.get_crit_mult()))
	add("Drone damage per second", num(Drones.get_dps()),
		"What all your drones deal on average, crits and every hit and flame included (not splash or fire). Merchant Drones deal none.")

func add_income_stats() -> void:
	start_section("Income")
	add("Credits per second", num(LiveStats.credits.get_rate()),
		"Everything earned over the last %d seconds." % LiveStats.WINDOW)
	var credit_mult := GameState.get_credit_mult()
	if grid and GameState.tithe_rate > 0.0:
		add("Tithe per second", num(grid.get_tithe_per_second() * credit_mult),
			"%s of this layer's average block worth (%s), every second." % [pct(GameState.tithe_rate), num(grid.get_layer_average_value() * credit_mult)])
	add("Credit bonus", mult(credit_mult), "Lifetime Radiation, achievements, Appraisal, Spoils of War and Dormant Shards, on all credits.")
	if grid:
		add("Plain block worth", num(grid.get_layer_cube_credits() * credit_mult), "A plain block in this layer, with your credit bonus.")
	if Drones.get_total() > 0 or GameState.tithe_rate > 0.0:
		add("Offline efficiency", pct(GameState.get_offline_efficiency()))
		add("Offline limit", "%s h" % trim(GameState.offline_cap_hours))

func add_special_cube_stats() -> void:
	start_section("Special Cubes")
	if GameState.has_skill(GameState.EXPLOSIVE_CUBES_SKILL):
		add("Explosive chance", pct(GameState.explosive_chance))
		add("Explosion radius", str(GameState.explosion_radius),
			"An Explosive Cube's blast hits every unlocked cube this close to it, and sets off the Explosive ones.")
		var bands := GridBlasts.get_band_shares(GameState.explosion_radius).map(func(share: float) -> String:
			return trim(share * 100.0))
		add("Blast bands", "/".join(bands) + "%", "Each band out from an Explosive Cube takes this share of its max HP. "
			+ "It has half a plain cube's HP, so only the inner band breaks plain cubes.")
		add("Blast payout", mult(GridBlasts.CREDITS_MULT), "Blast damage pays this much more credits.")
		add("Explosion damage", num(GameState.click_damage * GameState.explosion_damage_mult),
			"Fiery Explosions' fires burn for a share of this every second (Burn Damage raises it), and Explosive Drones use it.")
	add_rare_family("Metal", RareCubes.get_unlocked_metals(), GameState.metal_payout_bonus)
	if GameState.has_skill(RareCubes.MIDAS_TOUCH_SKILL):
		var reach := " Midas' Reach: each Metal Cube your click splash hits rolls it too." \
				if GameState.has_skill(CubeGrid.MIDAS_REACH_SKILL) else ""
		add("Midas Touch chance", pct(RareCubes.get_midas_chance()),
			"Each click on a Metal Cube may turn it into the next metal up: Copper, Silver, Gold, then Iridium." + reach)
		if GameState.has_skill(GridFires.FLAMES_OF_MIDAS_SKILL):
			add("Flames of Midas chance", pct(RareCubes.get_midas_chance() * GridFires.MIDAS_SHARE),
				"Each burn tick (every %ss) on a burning Metal Cube may turn it into the next metal up." % trim(GameState.BURN_TICK))
	add_rare_family("Gem", RareCubes.get_unlocked_gems(), GameState.gem_payout_bonus)
	if GameState.has_skill(RareCubes.POLISHING_SKILL):
		add("Polished gem payout", mult(RareCubes.POLISHED_CREDITS_MULT),
			"Clicks polish a Gem Cube before they damage it: 2 for Amethyst, up to 10 for Diamond.")
	if GameState.has_skill(RareCubes.BOUNTY_SKILL):
		add("Bounty payout", mult(GameState.bounty_mult), "The last block in each layer.")
	var core_type := RareCubes.get_core_type()
	if core_type:
		add("Core", core_type.display_name, "Golden Core: the black hole core counts as this type for HP and credits.")

func add_rare_family(family: String, types: Array[CubeTypeData], payout_bonus: float) -> void:
	if types.is_empty():
		return
	var names: Array[String] = []
	for cube_type in types:
		names.append("%s %s" % [cube_type.display_name, pct(RareCubes.get_rare_chance(cube_type))])
	add("%s chance" % family, pct(LiveStats.get_rare_family_chance(types)), ", ".join(names))
	if payout_bonus > 0.0:
		add("%s payout" % family, "+%s" % pct(payout_bonus))

func add_fire_stats() -> void:
	if not is_source_unlocked(LiveStats.DamageSource.BURN):
		return
	start_section("Fire")
	add("Burn damage", "%s of hit/s" % pct(GameState.burn_dps_fraction),
		"Drone fires burn at half strength. Incendiary flames deal this share of a Basic Drone's hit every second.")
	add("Burn time", "%s s" % trim(GameState.burn_duration))
	add("Spread chance", pct(GameState.burn_spread_chance), "Each burn tick, to one touching block.")

func add_progress_stats() -> void:
	start_section("Progress")
	add("Run", str(GameState.run_number))
	if grid and grid.active_layer >= 0:
		add("Layer", "%d of %d" % [grid.grid_half - grid.active_layer + 1, grid.grid_half + 1], "Counting from the outside in.")
		if grid.active_layer > grid.inner_layer:
			add("Open layers", str(grid.active_layer - grid.inner_layer + 1),
				"Deep Breach: the layers open at once. Cubes in the inner ones are in reach once a cube over one of their faces is gone.")
	for kind: CoreShards.Kind in CoreShards.Kind.values():
		var faction := Factions.get_display_name(CoreShards.get_faction(kind))
		add("%s Shards" % CoreShards.NAMES[kind], str(GameState.core_shards[kind]),
			"Spent on %s perks and the bridges beside them." % faction, CoreShards.get_color(kind))
	if GameState.has_radiation_perk(GameState.DORMANT_SHARDS_PERK):
		add("Dormant damage", "+" + pct(GameState.get_dormant_bonus(CoreShards.Kind.RED)), "Dormant Shards: from unspent Red Shards.")
		add("Dormant credits", "+" + pct(GameState.get_dormant_bonus(CoreShards.Kind.YELLOW)), "Dormant Shards: from unspent Yellow Shards.")
	if Prestige.get_kept_credit_fraction() > 0.0:
		add("Collapse keeps", "%s of credits" % pct(Prestige.get_kept_credit_fraction()), "Coffers, and Dormant Shards from unspent Purple Shards.")
	var pays := CoreShards.get_run_mix()
	add("This run pays", CoreShards.describe(pays, true), "%s Core Shards, when its core breaks." % CoreShards.describe(pays))
	if GameState.run_number >= GameState.COLLAPSE_MIN_RUN:
		add("Collapse pays", "%d Radiation" % Prestige.get_collapse_reward(), "If you Collapse now.")
	else:
		add("Collapse", "from run %d" % GameState.COLLAPSE_MIN_RUN)
	if GameState.lifetime_radiation > 0:
		add("Radiation bonus", "+%d%%" % GameState.get_lifetime_bonus_percent(), "Damage, credits and offline efficiency, from every Radiation ever earned.")
	if GameState.collapse_count > 0:
		add("Collapses", str(GameState.collapse_count))

func is_source_unlocked(source: LiveStats.DamageSource) -> bool:
	#damage sources you can have, so their rows don't pop in and out as fights come and go
	if source == LiveStats.DamageSource.SPLASH:
		return GameState.has_skill(GameState.SPLASH_SKILL) or GameState.has_skill(GameState.DRONE_SPLASH_SKILL)
	if source == LiveStats.DamageSource.DRONE:
		return Drones.get_total() > 0
	if source == LiveStats.DamageSource.BURN:
		return GameState.has_skill(GameState.INCENDIARY_CLICKS_SKILL) or GameState.has_skill(GameState.INCENDIARY_DRONES_SKILL) \
			or GameState.has_skill(GameState.FIERY_EXPLOSIONS_SKILL)
	if source == LiveStats.DamageSource.EXPLOSION:
		return GameState.has_skill(GameState.EXPLOSIVE_CUBES_SKILL)
	return true
#endregion

#region - FORMATTING
func num(value: float) -> String:
	return NumFormat.short(value)

func pct(fraction: float) -> String:
	#one decimal below 10%, whole numbers above, and "<0.1%" for a sliver that would round to nothing
	var value := fraction * 100.0
	if value > 0.0 and value < 0.05:
		return "<0.1%"
	if value < 10.0 and not is_equal_approx(value, roundf(value)):
		return "%.1f%%" % value
	return "%d%%" % roundi(value)

func mult(value: float) -> String:
	return "x" + trim(value)

func trim(value: float) -> String:
	#up to two decimals, without trailing zeros ("2", "2.5", "2.25")
	var rounded := snappedf(value, 0.01)
	if is_equal_approx(rounded, roundf(rounded)):
		return str(roundi(rounded))
	return String.num(rounded, 2)

func ordinal(value: int) -> String:
	var suffix := "th"
	if value % 100 < 11 or value % 100 > 13:
		match value % 10:
			1:
				suffix = "st"
			2:
				suffix = "nd"
			3:
				suffix = "rd"
	return "%d%s" % [value, suffix]

func duration(hp: float, per_second: float) -> String:
	#how long `hp` takes at `per_second`, or "-" when nothing is dealing damage
	if hp <= 0.0 or per_second <= 0.0:
		return "-"
	var seconds := hp / per_second
	if seconds >= 360000.0:
		return "100 h+"
	var whole := int(ceilf(seconds))
	@warning_ignore("integer_division")
	var hours := whole / 3600
	@warning_ignore("integer_division")
	var minutes := (whole % 3600) / 60
	if hours > 0:
		return "%dh %02dm" % [hours, minutes]
	if minutes > 0:
		return "%dm %02ds" % [minutes, whole % 60]
	return "%ds" % whole
#endregion

#region - FOLDING
func is_section_open(section: String) -> bool:
	return section not in GameState.stats_closed_sections

func toggle_section(section: String) -> void:
	if section in GameState.stats_closed_sections:
		GameState.stats_closed_sections.erase(section)
	else:
		GameState.stats_closed_sections.append(section)

func _on_header_pressed() -> void:
	GameState.stats_open = not GameState.stats_open
	refresh()

func _on_section_pressed(section: String) -> void:
	toggle_section(section)
	fill_stats()

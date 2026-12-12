extends Control
#builds the galaxy perk tree from every perk resource: one column per faction with the bridges between them,
#tier 1 at the bottom and higher tiers above, leaving room at the bottom for the black hole

#region - CONSTS
const SKILL_PIP_SCENE: PackedScene = preload("res://scenes/ui/skill_pip.tscn")
const COLUMN_COUNT: int = 5
const MIN_TIERS: int = 5
const PIP_GAP: float = 8.0
const BAND_INSET: float = 6.0
const BAND_ALPHA: float = 0.06
const HEADER_SYMBOL_RADIUS: float = 8.0
const HEADER_SYMBOL_GAP: float = 8.0
const HEADER_FONT_SIZE: int = 13
#prereq lines are thin and faint, and stop at the pips' edges instead of running under them
const LINE_UNOWNED := Color(0.55, 0.6, 0.75, 0.22)
const LINE_OWNED_ALPHA: float = 0.6
const LINE_WIDTH: float = 1.5
#pip text scales with the row height, within these limits
const PIP_FONT_SCALE: float = 0.36
const PIP_FONT_MIN: int = 9
const PIP_FONT_MAX: int = 13
#endregion

#region - EXPORTS
##asks how to pay for a bridge perk, which takes either of its two factions' Core Shards
@export var bridge_pay_dialog: BridgePayDialog
#room above the headers for the info text, and below the tree for the black hole
@export var top_margin: float = 40.0
@export var header_height: float = 26.0
@export var bottom_margin: float = 118.0
#the largest a pip gets; rows shrink them to fit every tier on screen
@export var pip_size: Vector2 = Vector2(180.0, 40.0)
#endregion

#region - VARS
var pips: Array[SkillPip] = []
var tier_count: int = MIN_TIERS
#endregion

func _ready() -> void:
	for skill in GameState.all_skills:
		var pip := SKILL_PIP_SCENE.instantiate() as SkillPip
		pip.skill = skill
		add_child(pip)
		pips.append(pip)
		if bridge_pay_dialog:
			pip.bridge_buy_requested.connect(bridge_pay_dialog.open)
		tier_count = maxi(tier_count, skill.tier)
	GameState.skills_changed.connect(queue_redraw)
	#the headers show each faction's Core Shards
	GameState.core_shards_changed.connect(queue_redraw.unbind(1))
	resized.connect(layout_pips)
	layout_pips()

#region - LAYOUT
func layout_pips() -> void:
	#group the perks by column and tier, then lay out each group
	var cells: Dictionary[Vector2i, Array] = {}
	for pip in pips:
		var cell := Vector2i(pip.skill.faction, pip.skill.tier)
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(pip)
	for cell in cells:
		place_cell(cells[cell], get_cell_rect(cell.x, cell.y))
	queue_redraw()

func place_cell(group: Array, rect: Rect2) -> void:
	#perks that share a column and tier sit side by side, shrinking to fit
	var count := group.size()
	var width := minf(pip_size.x, (rect.size.x - PIP_GAP * (count + 1)) / count)
	var height := clampf(rect.size.y - PIP_GAP, 1.0, pip_size.y)
	var cell_pip_size := Vector2(width, height)
	var font_size := clampi(roundi(height * PIP_FONT_SCALE), PIP_FONT_MIN, PIP_FONT_MAX)
	var row_width := width * count + PIP_GAP * (count - 1)
	var start := rect.get_center() - Vector2(row_width, cell_pip_size.y) / 2.0
	for i in count:
		var pip: SkillPip = group[i]
		pip.set_pip_size(cell_pip_size, font_size)
		pip.position = start + Vector2(i * (width + PIP_GAP), 0.0)

func get_column_width() -> float:
	return size.x / COLUMN_COUNT

func get_tree_top() -> float:
	return top_margin + header_height

func get_tree_bottom() -> float:
	return size.y - bottom_margin

func get_cell_rect(column: int, tier: int) -> Rect2:
	var row_height := (get_tree_bottom() - get_tree_top()) / tier_count
	var top := get_tree_bottom() - tier * row_height
	return Rect2(column * get_column_width(), top, get_column_width(), row_height)
#endregion

#region - DRAWING
func _draw() -> void:
	draw_columns()
	draw_prereq_lines()

func draw_columns() -> void:
	#a faint band in each faction's color, with its symbol, name and Core Shards on top, in the buttons' font
	var font := get_theme_font(&"font", &"Button")
	var font_size := HEADER_FONT_SIZE
	var column_width := get_column_width()
	var header_middle := top_margin + header_height / 2.0
	for column in COLUMN_COUNT:
		var color := Factions.get_color(column)
		var left := column * column_width
		var band := Rect2(left + BAND_INSET, top_margin, column_width - BAND_INSET * 2.0, get_tree_bottom() - top_margin)
		draw_rect(band, Color(color, BAND_ALPHA))

		var title := get_header_text(column)
		var title_width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var symbol_width := Factions.get_symbol_width(column, HEADER_SYMBOL_RADIUS)
		var x := left + (column_width - symbol_width - HEADER_SYMBOL_GAP - title_width) / 2.0
		Factions.draw_symbol(self, column, Vector2(x + symbol_width / 2.0, header_middle), HEADER_SYMBOL_RADIUS)
		var baseline := header_middle + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
		draw_string(font, Vector2(x + symbol_width + HEADER_SYMBOL_GAP, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func get_header_text(column: int) -> String:
	#"Religious: 3 Purple"; bridges spend their neighbors' shards, so they just say "Bridge"
	if Factions.is_bridge(column):
		return Factions.get_header(column)
	var kind := CoreShards.get_kind(column)
	return "%s: %d %s" % [Factions.get_header(column), GameState.core_shards[kind], CoreShards.NAMES[kind]]

func draw_prereq_lines() -> void:
	#each line runs between the facing edges of the two pips, so none of it hides behind a button
	for pip in pips:
		for required: SkillNodeData in pip.skill.prereqs:
			var other := find_pip(required)
			if other == null:
				continue
			var from := get_edge_point(other.get_rect(), get_pip_center(pip))
			var to := get_edge_point(pip.get_rect(), get_pip_center(other))
			draw_line(from, to, line_color(pip.skill), LINE_WIDTH, true)

func find_pip(skill: SkillNodeData) -> SkillPip:
	for pip in pips:
		if pip.skill == skill:
			return pip
	return null

func get_pip_center(pip: SkillPip) -> Vector2:
	return pip.position + pip.size / 2.0

func get_edge_point(rect: Rect2, toward: Vector2) -> Vector2:
	#where a line from the rect's center toward a point leaves the rect
	var center := rect.get_center()
	var direction := toward - center
	var half := rect.size / 2.0
	var reach := INF
	if not is_zero_approx(direction.x):
		reach = half.x / absf(direction.x)
	if not is_zero_approx(direction.y):
		reach = minf(reach, half.y / absf(direction.y))
	if is_inf(reach):
		return center
	return center + direction * minf(reach, 1.0)

func line_color(skill: SkillNodeData) -> Color:
	if GameState.has_skill(skill):
		return Color(Factions.get_color(skill.faction), LINE_OWNED_ALPHA)
	return LINE_UNOWNED
#endregion

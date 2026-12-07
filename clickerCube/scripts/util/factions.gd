class_name Factions
#names, colors and symbols for each galaxy column, so a faction looks the same everywhere it appears

#region - CONSTS
const RELIGIOUS: int = SkillNodeData.Faction.RELIGIOUS
const RELIGIOUS_MILITANT: int = SkillNodeData.Faction.RELIGIOUS_MILITANT
const MILITANT: int = SkillNodeData.Faction.MILITANT
const MILITANT_ECONOMIC: int = SkillNodeData.Faction.MILITANT_ECONOMIC
const ECONOMIC: int = SkillNodeData.Faction.ECONOMIC

const RELIGIOUS_COLOR := Color(0.75, 0.55, 1.0)
const MILITANT_COLOR := Color(1.0, 0.4, 0.35)
const ECONOMIC_COLOR := Color(1.0, 0.8, 0.3)
#bridge symbols are drawn as a pair, this far from the center (in radii)
const BRIDGE_SYMBOL_OFFSET: float = 1.15
#endregion

#region - NAMES
static func get_display_name(faction: int) -> String:
	match faction:
		RELIGIOUS:
			return "Religious"
		RELIGIOUS_MILITANT:
			return "Religious + Militant Bridge"
		MILITANT_ECONOMIC:
			return "Militant + Economic Bridge"
		ECONOMIC:
			return "Economic"
	return "Militant"

static func get_header(faction: int) -> String:
	return "Bridge" if is_bridge(faction) else get_display_name(faction)

static func is_bridge(faction: int) -> bool:
	return faction == RELIGIOUS_MILITANT or faction == MILITANT_ECONOMIC

static func get_parents(faction: int) -> Array[int]:
	#a bridge belongs to both of its neighbors, a faction only to itself
	var parents: Array[int] = [faction]
	if faction == RELIGIOUS_MILITANT:
		parents = [RELIGIOUS, MILITANT]
	elif faction == MILITANT_ECONOMIC:
		parents = [MILITANT, ECONOMIC]
	return parents
#endregion

#region - COLORS
static func get_color(faction: int) -> Color:
	#bridges blend the colors of the two factions they join
	var parents := get_parents(faction)
	if parents.size() == 2:
		return get_base_color(parents[0]).lerp(get_base_color(parents[1]), 0.5)
	return get_base_color(faction)

static func get_base_color(faction: int) -> Color:
	match faction:
		RELIGIOUS:
			return RELIGIOUS_COLOR
		ECONOMIC:
			return ECONOMIC_COLOR
	return MILITANT_COLOR
#endregion

#region - SYMBOLS
static func get_symbol_width(faction: int, radius: float) -> float:
	if is_bridge(faction):
		return radius * (2.0 + BRIDGE_SYMBOL_OFFSET * 2.0)
	return radius * 2.0

static func draw_symbol(canvas: CanvasItem, faction: int, center: Vector2, radius: float) -> void:
	#call this from inside a _draw(); a bridge shows both of its factions' symbols side by side
	var parents := get_parents(faction)
	if parents.size() == 2:
		var offset := Vector2(radius * BRIDGE_SYMBOL_OFFSET, 0.0)
		draw_shape(canvas, parents[0], center - offset, radius)
		draw_shape(canvas, parents[1], center + offset, radius)
	else:
		draw_shape(canvas, faction, center, radius)

static func draw_shape(canvas: CanvasItem, faction: int, center: Vector2, radius: float) -> void:
	#Religious is a ring, Militant a triangle, Economic a diamond
	var color := get_base_color(faction)
	match faction:
		RELIGIOUS:
			canvas.draw_arc(center, radius * 0.8, 0.0, TAU, 24, color, radius * 0.35, true)
			canvas.draw_circle(center, radius * 0.3, color)
		ECONOMIC:
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0.0, -radius),
				center + Vector2(radius * 0.75, 0.0),
				center + Vector2(0.0, radius),
				center + Vector2(-radius * 0.75, 0.0),
			]), color)
		_:
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0.0, -radius),
				center + Vector2(radius * 0.9, radius * 0.75),
				center + Vector2(-radius * 0.9, radius * 0.75),
			]), color)
#endregion

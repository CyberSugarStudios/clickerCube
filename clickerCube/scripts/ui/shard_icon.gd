extends Control
class_name ShardIcon
#a Core Shard color's faction symbol (ring, triangle or diamond), drawn rather than typed, so it needs no font glyph

var faction: int
var radius: float

func _init(kind: CoreShards.Kind, icon_radius: float) -> void:
	faction = CoreShards.get_faction(kind)
	radius = icon_radius
	custom_minimum_size = Vector2(radius, radius) * 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	Factions.draw_shape(self, faction, size / 2.0, radius)

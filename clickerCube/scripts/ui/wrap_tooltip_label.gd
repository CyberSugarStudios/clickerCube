extends Label
class_name WrapTooltipLabel
#a label whose hover text wraps at max_tooltip_width instead of running off the screen in one long line

const MAX_TOOLTIP_WIDTH: float = 320.0
const TOOLTIP_FONT_SIZE: int = 13

func _make_custom_tooltip(for_text: String) -> Object:
	if for_text.is_empty():
		return null
	var tip := Label.new()
	tip.text = for_text
	tip.add_theme_font_size_override(&"font_size", TOOLTIP_FONT_SIZE)
	#short text keeps its own width; longer text wraps
	var font := tip.get_theme_default_font()
	var natural := font.get_string_size(for_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TOOLTIP_FONT_SIZE).x
	tip.custom_minimum_size.x = minf(ceilf(natural) + 2.0, MAX_TOOLTIP_WIDTH)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return tip

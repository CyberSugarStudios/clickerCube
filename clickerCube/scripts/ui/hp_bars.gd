extends VBoxContainer
#the HP bars over the cube: the whole cube, each open layer (one bar, split into one per layer as Deep Breach opens
#more), and the block you clicked last

@export var grid: CubeGrid

@onready var cube_bar: ProgressBar = $CubeBar
@onready var layer_row: HBoxContainer = $LayerRow
@onready var layer_bar: ProgressBar = $LayerRow/LayerBar
@onready var block_bar: ProgressBar = $BlockBar

#the bars in the layer row, the scene's LayerBar first; copies of it are added when more layers open at once
var layer_bars: Array[ProgressBar] = []

func _ready() -> void:
	layer_bars.append(layer_bar)
	grid.hp_changed.connect(refresh)
	refresh()

func refresh() -> void:
	set_bar(cube_bar, "Cube", grid.total_hp, grid.total_max_hp)
	refresh_layers()
	var target := grid.player_target
	if is_instance_valid(target):
		set_bar(block_bar, get_block_name(target), maxf(target.cur_hp, 0.0), target.max_hp)
	else:
		set_bar(block_bar, "Block", 0.0, 0.0)

func refresh_layers() -> void:
	#one bar per open layer, outermost on the left, sharing the row evenly. Between grids, one empty bar
	var open := grid.get_open_layer_list()
	while layer_bars.size() < open.size():
		var bar := layer_bar.duplicate() as ProgressBar
		layer_row.add_child(bar)
		layer_bars.append(bar)
	for i in layer_bars.size():
		var bar := layer_bars[i]
		bar.visible = i < open.size() or i == 0
		if i < open.size():
			var layer := open[i]
			set_bar(bar, get_layer_name(layer), grid.layer_hp[layer], grid.layer_max_hp[layer])
	if open.is_empty():
		set_bar(layer_bar, "Layer", 0.0, 0.0)

func get_layer_name(layer: int) -> String:
	#layers count down to the core: the outermost of a 9x9x9 cube is Layer 4, then 3, 2, 1, and the Core
	return "Core" if layer == 0 else "Layer %d" % layer

func get_block_name(target: Cube) -> String:
	#"Copper Block", "Explosive Block", or just "Block"; the core is "Core" ("Diamond Core" with Golden Core)
	var noun := "Core" if target.layer == 0 else "Block"
	return noun if target.cube_type == null else "%s %s" % [target.cube_type.display_name, noun]

func set_bar(bar: ProgressBar, label_name: String, value: float, max_value: float) -> void:
	bar.max_value = maxf(max_value, 1.0)
	bar.value = maxf(value, 0.0)
	var label := bar.get_node("Text") as Label
	label.text = "%s: %s / %s" % [label_name, NumFormat.short(maxf(ceilf(value), 0.0)), NumFormat.short(max_value)]

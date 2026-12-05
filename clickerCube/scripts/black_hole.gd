extends MeshInstance3D
class_name BlackHole
#draws the core cube as a black hole: follows the cube's hit squash, and fades in and out as a whole

var follow_model: Node3D
var presence: float = 0.0

var black_hole_material: ShaderMaterial

func _ready() -> void:
	#each black hole gets its own copy of the material, so its settings don't affect any other one
	black_hole_material = material_override.duplicate() as ShaderMaterial
	material_override = black_hole_material

func _process(_delta: float) -> void:
	var squash := follow_model.scale.x if follow_model else 1.0
	black_hole_material.set_shader_parameter("cube_scale", squash)
	black_hole_material.set_shader_parameter("presence", presence)

func fade_to(target: float, duration: float) -> void:
	create_tween().tween_property(self, "presence", target, duration)

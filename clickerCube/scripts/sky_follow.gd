extends WorldEnvironment

@export var grid: Node3D

var sky_material: ShaderMaterial
var last_basis: Basis = Basis.IDENTITY

func _ready() -> void:
	sky_material = environment.sky.sky_material as ShaderMaterial

func _process(_delta: float) -> void:
	var grid_basis := grid.global_transform.basis
	if grid_basis.is_equal_approx(last_basis):
		return
	last_basis = grid_basis
	sky_material.set_shader_parameter("sky_rotation", grid_basis.inverse())

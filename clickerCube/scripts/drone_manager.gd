extends Node3D

#region - CONSTS
const DRONE_SCENE: PackedScene = preload("res://scenes/drone.tscn")
#endregion

#region - EXPORTS
@export var grid: CubeGrid
@export var damage_numbers: DamageNumbers
#endregion

func _ready() -> void:
	GameState.skills_changed.connect(sync_drones)
	GameState.upgrades_changed.connect(sync_drones)
	sync_drones()

func sync_drones() -> void:
	var wanted := GameState.get_drone_count()
	while get_child_count() > wanted:
		var extra := get_child(get_child_count() - 1)
		remove_child(extra)
		extra.queue_free()
	while get_child_count() < wanted:
		var drone := DRONE_SCENE.instantiate() as Drone
		drone.grid = grid
		drone.damage_numbers = damage_numbers
		add_child(drone)

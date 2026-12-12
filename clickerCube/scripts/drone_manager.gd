extends Node3D
#keeps one Drone node for every drone owned, of the right types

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
	#one drone for each one owned, of its type: extras of a type leave, missing ones join
	var kept: Dictionary[StringName, int] = {}
	for child in get_children():
		var drone := child as Drone
		var count: int = kept.get(drone.drone_type.id, 0)
		if count >= Drones.get_owned(drone.drone_type):
			remove_child(drone)
			drone.queue_free()
			continue
		kept[drone.drone_type.id] = count + 1
	for type in Drones.TYPES:
		for i in Drones.get_owned(type) - kept.get(type.id, 0):
			add_drone(type)

func add_drone(type: DroneTypeData) -> void:
	var drone := DRONE_SCENE.instantiate() as Drone
	drone.grid = grid
	drone.damage_numbers = damage_numbers
	drone.drone_type = type
	add_child(drone)

extends Resource
class_name DroneTypeData
#one kind of drone in the shop's Drones menu: what it costs next to a Basic Drone, how it hits, and what it
#goes after. Every type shares the Drone Damage and Drone Click Rate upgrades, tethers and crits

##how a drone picks its next cube
##NEAREST: the closest cube no other drone is on, hit until it breaks.
##SPREAD: hit once, then the closest cube that isn't on fire, preferring ones its type hasn't hit yet in this layer.
##HEAVIEST: the cube with the most HP counting the cubes around it, hit until it breaks
enum Targeting { NEAREST, SPREAD, HEAVIEST }

@export var id: StringName
@export var display_name: String
##what it does, for the Drones menu
@export_multiline var description: String
##the perk that unlocks it; empty for Basic Drones, which come with Clicker Drone
@export var required_skill: SkillNodeData
##its price next to a Basic Drone's; all types share one price curve that rises with every drone owned
@export var price_mult: float = 1.0
##its time between attacks next to a Basic Drone's (1.5 = a third fewer attacks)
@export var interval_mult: float = 1.0
##its hits and their splash set cubes on fire at this share of a click's burn (0 = no fire)
@export var burn_mult: float = 0.0
##each hit also damages every touching cube, at your splash strength
@export var splash: bool = false
@export var targeting: Targeting = Targeting.NEAREST
@export var body_color: Color = Color(0.6, 0.62, 0.65)
@export var beam_color: Color = Color(0.2, 0.9, 1.0)
##the color of its damage numbers
@export var number_color: Color = Color.CYAN
##the color of its crits' damage numbers, which are also bigger
@export var crit_number_color: Color = Color(0.75, 0.4, 1.0)

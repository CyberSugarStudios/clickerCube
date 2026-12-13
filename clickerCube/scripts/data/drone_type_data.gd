extends Resource
class_name DroneTypeData
#one kind of drone in the shop's Drones menu: what it costs next to a Basic Drone, how it hits, and what it
#goes after. Every type shares the Drone Damage and Drone Click Rate upgrades, tethers and crits

##how a drone picks its next cube (Flame drones make strafing runs instead, see AttackStyle)
##NEAREST: the closest cube no other drone is on, hit until it breaks.
##SPREAD: the closest cube that isn't burning and no other fire-setting drone is on, else the closest cube.
##HEAVIEST: the cube with the most HP counting the cubes around it, hit until it breaks
enum Targeting { NEAREST, SPREAD, HEAVIEST }
##how a drone attacks
##BEAM: lightning tethers, one per tether perk, that latch on before each hit.
##FLAME: a flamethrower with a stream per tether that never stops attacking: each stream deals the type's hit
##times Burn Damage, sped up by Drone Click Rate, every second to the cube under it, and sets each cube it reaches
##on fire. With Mercenary Contracts it can crit, but only on cubes that were already burning.
##While cubes aren't burning it flies strafing runs over rows of them back to back (side by side, one per stream,
##turning over the edges; see StrafeRuns), as long as fire rate allows. Once everything burns, it holds one cube.
##CAPSULE: a capsule per tether that arcs to the cube and bursts, landing its hit when it does
##TRANSMUTE: beams that deal no damage, but all hold one cube to turn it up the Golden Core ladder (plain, Copper
##and on to Diamond), one step at a time. Every beam on a cube speeds it up. On the core, they raise the credits it
##pays instead (Merchant Drones)
enum AttackStyle { BEAM, FLAME, CAPSULE, TRANSMUTE }

@export var id: StringName
@export var display_name: String
##what it does, for the Drones menu
@export_multiline var description: String
##the perk that unlocks it; empty for Basic Drones, which come with Clicker Drone
@export var required_skill: SkillNodeData
##its price next to a Basic Drone's; all types share one price curve that rises with every drone owned
@export var price_mult: float = 1.0
##its time between attacks next to a Basic Drone's (2 = half as many attacks). Flame drones don't wait between
##attacks; theirs only sets how far a strafing run reaches
@export var interval_mult: float = 1.0
##its damage per hit next to a Basic Drone's; its splash scales with it
@export var damage_mult: float = 1.0
##its hit also scales with Explosion Damage, at this share of it (0 = not at all; Explosive Drones: half)
@export var explosion_share: float = 0.0
##how fast it flies between cubes next to a Basic Drone
@export var move_speed_mult: float = 1.0
##its attack timer keeps running while it flies to a new cube, so it attacks as soon as it latches on
##instead of losing the flight time
@export var attacks_in_flight: bool = false
##its hits and their splash set cubes on fire at this share of a click's burn (0 = no fire)
@export var burn_mult: float = 0.0
##each hit also damages every touching cube, at your splash strength
@export var splash: bool = false
##once the run's core is exposed, it dives into it for a share of its HP (and a Core Shard), and is gone until a
##new grid is up (Zealot)
@export var martyr: bool = false
@export var targeting: Targeting = Targeting.NEAREST
@export var attack_style: AttackStyle = AttackStyle.BEAM
@export var body_color: Color = Color(0.6, 0.62, 0.65)
@export var beam_color: Color = Color(0.2, 0.9, 1.0)
##the color of its damage numbers
@export var number_color: Color = Color.CYAN
##the color of its crits' damage numbers, which are also bigger
@export var crit_number_color: Color = Color(0.75, 0.4, 1.0)

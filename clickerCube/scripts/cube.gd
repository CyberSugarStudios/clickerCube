extends StaticBody3D
class_name Cube
#the base building block for the game, each cube has HP and a credit value for breaking it

#region - SIGNALS
signal broken(credit_reward: float)
signal damaged(amount: float)
#endregion

#region - CONSTS
const BLACK_HOLE_SCENE: PackedScene = preload("res://scenes/black_hole.tscn")
const BURN_GLOW_COLOR := Color(1.0, 0.35, 0.05, 0.45)
#gems are bright and colored already, so theirs is stronger: enough to turn any gem orange
const GEM_BURN_GLOW_COLOR := Color(1.0, 0.5, 0.0, 0.8)
#Irradiate (a Cosmic Perk): glowing cubes are tinted green instead, while the glow lasts
const IRRADIATE_GLOW_COLOR := Color(0.35, 1.0, 0.25, 0.5)
#Spotlight and Geode (Cosmic Perks): the gold of the cube that pays extra, and the purple of a hidden gem
const SPOTLIGHT_GLOW_COLOR := Color(1.0, 0.8, 0.2, 0.6)
const GEODE_GLOW_COLOR := Color(0.6, 0.25, 1.0, 0.45)
#Polishing: the gem shader's settings, from frosted (as the gem spawns) to fully polished. Frost and cloudiness
#clear up, and the gem gets clearer and glints more; each value goes from the gem's own to this share of it
const POLISHED_SHARES: Dictionary[StringName, float] = {
	&"frosted_amount": 0.0, &"cloudiness": 0.3, &"clarity": 1.6, &"glint_strength": 1.8, &"glint_amount": 1.8,
}
#endregion

#region - STATIC
#the glows drawn over a cube's own material (fire, Irradiate, Spotlight, Geode), one material per color shared by
#every cube showing it
static var overlays: Dictionary[Color, StandardMaterial3D] = {}
#endregion

#region - EXPORTS
@export var max_hp: float = 10
@export var credit_reward: float = 10
@export var locked_material: Material
##plain cubes with no special type use this; it's a light white-gray
@export var base_material: Material
##the lensing makes the black hole core look bigger than a cube, so it gets a round hitbox about the size of its shadow
@export var black_hole_click_radius: float = 1.0
#endregion

#region - ONREADY
@onready var model: Node3D = $Model
@onready var mesh: MeshInstance3D = $Model/Cube
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
#endregion

#region - VARS
var is_broken: bool = false
var is_locked: bool = false
var is_black_hole: bool = false
#in reach of drones and Merchants: every cube of the outermost layer, and (Deep Breach) an inner one once a cube over
#one of its faces is gone (see CubeGrid)
var is_exposed: bool = false
#which of its faces have nothing against them, a bit for each way in FaceCulling.DIRS (cubes whose open faces
#all point away from the camera are hidden)
var open_faces: int = 0
#its place in its layer's list and in the list of cubes in reach, so it can be taken out of either at once
var shell_slot: int = -1
var exposed_slot: int = -1
#false for a cube that opens under others, where it shouldn't grow in
var pop_in: bool = true
var cur_hp: float
var layer: int = 0
var grid_pos: Vector3i
var cube_type: CubeTypeData
var scale_tween: Tween
var black_hole: BlackHole
#Polishing: clicks put into polishing this gem so far, and its own copy of the gem's material to show it
var polish_clicks: int = 0
var polish_material: ShaderMaterial
var polish_source: Material
#the grid it's part of, which works out the Cosmic Perks that change what a hit deals (see take_damage)
var grid: CubeGrid
#Armor Break (a Cosmic Perk): until when drone hits on it land harder (Time.get_ticks_msec)
var armor_break_until: int = 0
#the last hit: what dealt it (Volatile breaks off explosions), and how much it was after the perks above (Overflow)
var last_source: LiveStats.DamageSource = LiveStats.DamageSource.CLICK
var last_hit: float = 0.0
#Irradiate: glowing (losing HP); Fault Lines: until when it takes double damage (Time.get_ticks_msec)
var is_glowing: bool = false
var cracked_until: int = 0
#Patina (a Cosmic Perk): when it was last hit, or spawned or changed type (Time.get_ticks_msec)
var touched_msec: int = Time.get_ticks_msec()
#which glows it has on (see refresh_overlay): on fire, Spotlight and Geode (Cosmic Perks)
var on_fire: bool = false
var is_spotlit: bool = false
var is_geode: bool = false
#endregion

func _ready() -> void:
	#set up the cube by making it small and then growing it in place, then set its HP
	cur_hp = max_hp
	if not pop_in:
		return
	model.scale = Vector3.ZERO
	scale_tween = create_tween()
	scale_tween.tween_property(model, "scale", Vector3.ONE, 0.5)

func set_locked(value: bool) -> void:
	#locked cubes are grayed out and can't be damaged
	is_locked = value
	if value:
		mesh.material_override = locked_material
	elif cube_type:
		mesh.material_override = cube_type.material
		update_polish_look()
	else:
		mesh.material_override = base_material

func become_black_hole() -> void:
	#the core of every grid is drawn as a black hole; the effect draws the cube itself, so hide the normal mesh
	is_black_hole = true
	mesh.visible = false
	black_hole = BLACK_HOLE_SCENE.instantiate() as BlackHole
	black_hole.follow_model = model
	add_child(black_hole)
	black_hole.fade_to(1.0, 0.5)
	#a new shape just for this cube; the box in the scene is shared by every cube
	var click_area := SphereShape3D.new()
	click_area.radius = black_hole_click_radius
	collision_shape.shape = click_area

#region - POLISHING
func can_polish() -> bool:
	#a Gem Cube that still needs polishing (never the core, even when Golden Core makes it count as a gem)
	return cube_type != null and polish_clicks < cube_type.polish_clicks and not is_black_hole \
			and not is_broken and not is_locked

func is_polished() -> bool:
	return cube_type != null and cube_type.polish_clicks > 0 and polish_clicks >= cube_type.polish_clicks

func polish() -> void:
	#one click's polish: the gem squashes like a hit, and its frost clears a step
	polish_clicks += 1
	play_hit_squash()
	update_polish_look()

func update_polish_look() -> void:
	#the gem's own shader settings, eased toward polished by how far along it is. A Merchant Drone raising it to
	#the next gem keeps its clicks, so it shows the new gem that far along
	if polish_clicks <= 0 or cube_type == null or cube_type.polish_clicks <= 0:
		return
	var source := cube_type.material as ShaderMaterial
	if source == null:
		return
	if polish_source != source:
		polish_source = source
		polish_material = source.duplicate() as ShaderMaterial
	var progress := clampf(float(polish_clicks) / cube_type.polish_clicks, 0.0, 1.0)
	for param: StringName in POLISHED_SHARES:
		var start := get_shader_value(source, param)
		#the shader takes glint strength up to 4, and the rest up to 1
		var polished := minf(start * POLISHED_SHARES[param], 4.0 if param == &"glint_strength" else 1.0)
		polish_material.set_shader_parameter(param, lerpf(start, polished, progress))
	if not is_locked:
		mesh.material_override = polish_material

static func get_shader_value(material: ShaderMaterial, param: StringName) -> float:
	#what the material sets this to, or the shader's default when it leaves it alone
	var value: Variant = material.get_shader_parameter(param)
	if value == null:
		value = RenderingServer.shader_get_parameter_default(material.shader.get_rid(), param)
	return float(value) if value != null else 0.0
#endregion

func set_glowing(value: bool) -> void:
	#Irradiate: glowing green while it loses HP
	is_glowing = value
	refresh_overlay()

func set_burning(value: bool) -> void:
	#burning cubes glow orange on top of their own material
	on_fire = value
	refresh_overlay()

func set_spotlit(value: bool) -> void:
	#Spotlight (a Cosmic Perk): the cube that pays extra glows gold
	is_spotlit = value
	refresh_overlay()

func set_geode(value: bool) -> void:
	#Geode (a Cosmic Perk): a plain cube with a gem inside glows purple until its first hit cracks it open
	is_geode = value
	refresh_overlay()

func refresh_overlay() -> void:
	#only one glow shows at a time, the one that matters most: Spotlight, Geode, Irradiate, then fire
	if mesh == null:
		return
	var color := Color.TRANSPARENT
	if is_spotlit:
		color = SPOTLIGHT_GLOW_COLOR
	elif is_geode:
		color = GEODE_GLOW_COLOR
	elif is_glowing:
		color = IRRADIATE_GLOW_COLOR
	elif on_fire:
		var gem := cube_type != null and cube_type.family == CubeTypeData.Family.GEM
		color = GEM_BURN_GLOW_COLOR if gem else BURN_GLOW_COLOR
	mesh.material_overlay = get_overlay(color) if color.a > 0.0 else null

static func get_overlay(color: Color) -> StandardMaterial3D:
	if not overlays.has(color):
		overlays[color] = make_burn_overlay(color)
	return overlays[color]

static func make_burn_overlay(color: Color) -> StandardMaterial3D:
	var overlay := StandardMaterial3D.new()
	overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	overlay.albedo_color = color
	#see-through cubes (gems) are sorted with their glow by distance, which is a tie for the same cube, so
	#the glow was sometimes drawn under the gem and flickered. A higher priority always draws it after
	overlay.render_priority = 1
	return overlay

func take_damage(amount: float, source: LiveStats.DamageSource) -> bool:
	#the cube takes damage unless it is already broken. source says what hit it,
	#so the Stats panel can tell clicks, splash, drones, fire and explosions apart
	if is_broken:
		return false
	if is_locked:
		#play clink locked sound
		return false
	if is_geode and grid:
		#Geode (a Cosmic Perk): the first hit cracks it open, and the gem inside takes the hit
		grid.perks.crack_geode(self)
	if grid:
		amount *= grid.get_damage_taken_mult(self, source)
		#Shatterpoint (a Cosmic Perk): a hit that would leave it nearly broken breaks it
		if grid.shatters(self, amount):
			amount = maxf(amount, cur_hp)
	last_source = source
	last_hit = amount
	touched_msec = Time.get_ticks_msec()
	var applied := minf(amount, cur_hp)
	cur_hp -= amount
	LiveStats.record_damage(source, applied)
	damaged.emit(applied)
	#clicks always squash it; other hits (blasts, fire, drones) let a squash it's already in play out
	if source == LiveStats.DamageSource.CLICK or not (scale_tween and scale_tween.is_running()):
		play_hit_squash()
	if cur_hp <= 0:
		kill_cube()
	return true

func set_shown(value: bool) -> void:
	#FaceCulling: a cube the camera can't see isn't drawn and has no physics body (disabled, it's taken out of the
	#physics world, so a big grid doesn't run out of bodies). An animation it's in skips to the end
	visible = value
	process_mode = PROCESS_MODE_INHERIT if value else PROCESS_MODE_DISABLED
	if not value and scale_tween:
		scale_tween.kill()
		scale_tween = null
		model.scale = Vector3.ONE

func play_hit_squash() -> void:
	#animation for clicking and damaging a cube; none on one that's hidden
	if not visible:
		return
	if scale_tween:
		scale_tween.kill()
	model.scale = Vector3.ONE
	scale_tween = create_tween()
	scale_tween.tween_property(model, "scale", Vector3(0.9, 0.9, 0.9), 0.05)
	scale_tween.tween_property(model, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func kill_cube() -> void:
	#after taking sufficient damage, the cube breaks, and plays it's animation
	is_broken = true
	collision_shape.set_deferred("disabled", true)
	broken.emit(credit_reward)
	#play broken cube sound
	if not visible:
		#hidden (and disabled, so it wouldn't animate): it just goes
		queue_free()
		return
	if scale_tween:
		scale_tween.kill()
	scale_tween = create_tween()
	scale_tween.tween_property(model, "scale", Vector3.ZERO, 0.15)
	scale_tween.tween_callback(queue_free)
	if black_hole:
		black_hole.fade_to(0.0, 0.15)

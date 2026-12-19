extends MeshInstance3D
class_name BullseyeReticle
#Bullseye's target (a Cosmic Perk): red and white rings lying on one cube's face, pulsing gently. ClickPerks
#places it, as a child of the grid so it turns with the cube

#region - CONSTS
const TEXTURE_SIZE: int = 64
const RINGS: int = 5
const RED := Color(0.95, 0.15, 0.15)
const WHITE := Color(1.0, 1.0, 1.0)
#how wide it is, next to a cube's 1
const SIZE: float = 0.75
#how far out from the cube's center it sits, just past the face
const FACE_OFFSET: float = 0.53
#how much it grows and shrinks, and how fast
const PULSE: float = 0.1
const PULSE_SPEED: float = 7.0
#endregion

#made once, shared by every reticle
static var texture: ImageTexture

var pulse_time: float = 0.0

func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE, SIZE)
	mesh = quad
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = get_texture()
	#drawn after the cube and its burn glow
	material.render_priority = 2
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false

func _process(delta: float) -> void:
	if not visible:
		return
	pulse_time += delta
	scale = Vector3.ONE * (1.0 + PULSE * sin(pulse_time * PULSE_SPEED))

func place(cube: Cube, normal: Vector3) -> void:
	#on the face of this cube that points along normal (grid space, one axis)
	position = cube.position + normal * FACE_OFFSET
	var up := Vector3.FORWARD if absf(normal.y) > 0.5 else Vector3.UP
	#the quad faces +Z, so its -Z looks back into the cube
	basis = Basis.looking_at(-normal, up)
	pulse_time = 0.0
	show()

static func get_texture() -> ImageTexture:
	if texture:
		return texture
	var image := Image.create_empty(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var center := (TEXTURE_SIZE - 1) / 2.0
	var radius := TEXTURE_SIZE / 2.0
	for y in TEXTURE_SIZE:
		for x in TEXTURE_SIZE:
			var r := Vector2(x - center, y - center).length() / radius
			var color := RED if int(r * RINGS) % 2 == 0 else WHITE
			#a soft outer edge
			color.a = clampf((1.0 - r) * radius, 0.0, 1.0)
			image.set_pixel(x, y, color)
	texture = ImageTexture.create_from_image(image)
	return texture


extends Node3D

var player: CharacterBody3D
var camera: Camera3D
var jump_was_down := false
var score := 0

const MOVE_SPEED := 7.0
const JUMP_FORCE := 8.5
const GRAVITY := 22.0

func _ready():
	create_environment()
	create_level()
	create_penguin()
	create_camera()
	create_hud()

func make_material(color: Color, metallic := 0.0):
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = 0.35
	return mat

func add_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color):
	var mesh_instance = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = pos
	mesh_instance.material_override = make_material(color)
	parent.add_child(mesh_instance)
	return mesh_instance

func add_sphere(parent: Node3D, radius: float, pos: Vector3, scale_value: Vector3, color: Color):
	var obj = MeshInstance3D.new()
	var mesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	obj.mesh = mesh
	obj.position = pos
	obj.scale = scale_value
	obj.material_override = make_material(color)
	parent.add_child(obj)
	return obj

func create_environment():
	var world = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.38, 0.72, 0.88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.84, 1.0)
	env.ambient_light_energy = 0.8
	world.environment = env
	add_child(world)

	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.light_energy = 1.3
	add_child(sun)

func create_level():
	add_box(
		self,
		Vector3(100, 1, 100),
		Vector3(0, -0.5, 0),
		Color(0.72, 0.91, 1.0)
	)

	var ice = Color(0.45, 0.82, 0.96)

	add_box(self, Vector3(7, 0.7, 7), Vector3(0, 0.5, -9), ice)
	add_box(self, Vector3(6, 0.7, 6), Vector3(3, 1.7, -17), Color(0.55, 0.88, 1))
	add_box(self, Vector3(6, 0.7, 6), Vector3(-2, 2.9, -25), ice)
	add_box(self, Vector3(7, 0.7, 7), Vector3(3, 4.1, -34), Color(0.55, 0.88, 1))
	add_box(self, Vector3(9, 0.7, 9), Vector3(0, 5.3, -44), ice)

	# Decorative ice formations
	for i in range(12):
		var x = -18.0 + float(i) * 3.3
		add_box(
			self,
			Vector3(1.2, 2.0 + float(i % 3), 1.2),
			Vector3(x, 1.0, -20.0 - float(i % 4) * 5.0),
			Color(0.35, 0.72, 0.9)
		)

func create_penguin():
	player = CharacterBody3D.new()
	player.name = "Penguin"
	player.position = Vector3(0, 1.2, 2)
	add_child(player)

	var capsule = CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.6

	var collision = CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.8
	player.add_child(collision)

	var body = Node3D.new()
	body.name = "PenguinModel"
	player.add_child(body)

	# Black body
	add_sphere(body, 0.55, Vector3(0, 0.85, 0), Vector3(0.85, 1.25, 0.72), Color(0.035, 0.055, 0.075))

	# White belly
	add_sphere(body, 0.48, Vector3(0, 0.78, -0.30), Vector3(0.82, 1.05, 0.45), Color(0.96, 0.98, 1))

	# Head
	add_sphere(body, 0.43, Vector3(0, 1.65, -0.03), Vector3(1, 0.95, 0.95), Color(0.025, 0.04, 0.06))

	# Eyes
	add_sphere(body, 0.065, Vector3(-0.17, 1.72, -0.42), Vector3.ONE, Color.WHITE)
	add_sphere(body, 0.065, Vector3(0.17, 1.72, -0.42), Vector3.ONE, Color.WHITE)

	add_sphere(body, 0.03, Vector3(-0.17, 1.72, -0.475), Vector3.ONE, Color.BLACK)
	add_sphere(body, 0.03, Vector3(0.17, 1.72, -0.475), Vector3.ONE, Color.BLACK)

	# Orange beak
	add_sphere(body, 0.14, Vector3(0, 1.48, -0.51), Vector3(1.2, 0.65, 1.2), Color(1, 0.42, 0.04))

	# Wings
	add_sphere(body, 0.22, Vector3(-0.52, 0.95, 0), Vector3(0.55, 1.8, 0.65), Color(0.025, 0.04, 0.06))
	add_sphere(body, 0.22, Vector3(0.52, 0.95, 0), Vector3(0.55, 1.8, 0.65), Color(0.025, 0.04, 0.06))

	# Feet
	add_sphere(body, 0.17, Vector3(-0.25, 0.12, -0.18), Vector3(1.3, 0.45, 1.7), Color(1, 0.38, 0.02))
	add_sphere(body, 0.17, Vector3(0.25, 0.12, -0.18), Vector3(1.3, 0.45, 1.7), Color(1, 0.38, 0.02))

func create_camera():
	camera = Camera3D.new()
	camera.name = "FollowCamera"
	camera.current = true
	camera.fov = 72
	add_child(camera)
	camera.position = Vector3(0, 4.5, 8)
	camera.look_at(player.global_position, Vector3.UP)

func create_hud():
	var layer = CanvasLayer.new()
	add_child(layer)

	var label = Label.new()
	label.text = "ICE GAME   |   ICE: 0"
	label.position = Vector2(25, 22)
	label.add_theme_font_size_override("font_size", 25)
	label.add_theme_color_override("font_color", Color.WHITE)
	layer.add_child(label)

func _physics_process(delta):
	if player == null:
		return

	var direction = Vector3.ZERO

	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		direction.z -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		direction.z += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		direction.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		direction.x += 1

	direction = direction.normalized()

	if direction.length() > 0:
		player.velocity.x = direction.x * MOVE_SPEED
		player.velocity.z = direction.z * MOVE_SPEED
	else:
		player.velocity.x = move_toward(player.velocity.x, 0, MOVE_SPEED * delta)
		player.velocity.z = move_toward(player.velocity.z, 0, MOVE_SPEED * delta)

	if not player.is_on_floor():
		player.velocity.y -= GRAVITY * delta

	var jump_down = Input.is_key_pressed(KEY_SPACE)

	if jump_down and not jump_was_down and player.is_on_floor():
		player.velocity.y = JUMP_FORCE

	jump_was_down = jump_down

	player.move_and_slide()

	if player.position.y < -10:
		player.position = Vector3(0, 2, 2)
		player.velocity = Vector3.ZERO

func _process(delta):
	if camera != null and player != null:
		var target = player.global_position + Vector3(0, 4.2, 7.5)
		camera.global_position = camera.global_position.lerp(target, delta * 4.0)
		camera.look_at(player.global_position + Vector3(0, 1, 0), Vector3.UP)

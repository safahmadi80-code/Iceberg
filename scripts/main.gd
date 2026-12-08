
extends Node3D

# ICE GAME - Diagnostic Edition
# Godot 4.6 | Android touch controls

var player: CharacterBody3D
var camera: Camera3D
var hud_label: Label
var diagnostic_label: Label

var score := 0
var jump_was_down := false

var touch_left := false
var touch_right := false
var touch_forward := false
var touch_back := false
var touch_jump := false

const MOVE_SPEED := 7.0
const JUMP_FORCE := 8.5
const GRAVITY := 22.0
const RESPAWN_Y := -12.0

const SNOW_WHITE := Color(0.88, 0.96, 1.0)


func _ready() -> void:
	create_diagnostic_overlay()
	await get_tree().process_frame

	set_diagnostic("STEP 1/6: ENVIRONMENT")
	await get_tree().process_frame
	create_environment()

	set_diagnostic("STEP 2/6: LEVEL AND PLATFORMS")
	await get_tree().process_frame
	create_level()

	set_diagnostic("STEP 3/6: PENGUIN")
	await get_tree().process_frame
	create_penguin()

	set_diagnostic("STEP 4/6: CAMERA")
	await get_tree().process_frame
	create_camera()

	set_diagnostic("STEP 5/6: SCORE HUD")
	await get_tree().process_frame
	create_hud()

	set_diagnostic("STEP 6/6: TOUCH CONTROLS")
	await get_tree().process_frame
	create_touch_controls()

	set_diagnostic("READY | ICE: 0")


func create_diagnostic_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DiagnosticOverlay"
	layer.layer = 10
	add_child(layer)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -250.0
	panel.offset_right = 250.0
	panel.offset_top = 12.0
	panel.offset_bottom = 72.0
	layer.add_child(panel)

	diagnostic_label = Label.new()
	diagnostic_label.text = "ICE GAME | BOOT STARTED"
	diagnostic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	diagnostic_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	diagnostic_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diagnostic_label.add_theme_font_size_override("font_size", 18)
	diagnostic_label.add_theme_color_override("font_color", Color(0.03, 0.12, 0.2))
	panel.add_child(diagnostic_label)


func set_diagnostic(message: String) -> void:
	if diagnostic_label != null:
		diagnostic_label.text = "ICE GAME | " + message


func make_material(color: Color, metallic: float = 0.0, roughness: float = 0.75) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func create_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.10, 0.28, 0.48)
	sky_material.sky_horizon_color = Color(0.62, 0.82, 0.94)
	sky_material.ground_bottom_color = Color(0.12, 0.22, 0.30)
	sky_material.ground_horizon_color = Color(0.55, 0.72, 0.82)
	sky.sky_material = sky_material

	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.65, 0.78, 0.9)
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)


func add_solid_box(parent: Node3D, box_size: Vector3, position: Vector3, material: Material, name_text: String = "IcePlatform") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name_text
	body.position = position

	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	body.add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box_size
	collision.shape = shape
	body.add_child(collision)

	parent.add_child(body)
	return body


func create_level() -> void:
	var ice_material := make_material(Color(0.42, 0.76, 0.91), 0.12, 0.32)
	var pale_ice := make_material(Color(0.72, 0.91, 0.98), 0.05, 0.38)
	var snow_material := make_material(SNOW_WHITE, 0.0, 0.9)

	add_solid_box(self, Vector3(30.0, 1.0, 36.0), Vector3(0.0, -0.5, 0.0), snow_material, "StartingGround")

	add_solid_box(self, Vector3(5.0, 1.0, 5.0), Vector3(0.0, 0.0, -19.0), ice_material)
	add_solid_box(self, Vector3(4.5, 1.0, 4.5), Vector3(4.5, 0.8, -25.0), pale_ice)
	add_solid_box(self, Vector3(4.5, 1.0, 4.5), Vector3(0.0, 1.6, -31.0), ice_material)
	add_solid_box(self, Vector3(5.0, 1.0, 5.0), Vector3(-4.5, 2.2, -37.0), pale_ice)
	add_solid_box(self, Vector3(7.0, 1.0, 7.0), Vector3(0.0, 2.2, -45.0), ice_material, "CrystalLanding")

	add_solid_box(self, Vector3(1.2, 4.0, 1.2), Vector3(-8.0, 1.5, -5.0), pale_ice, "IcePillar")
	add_solid_box(self, Vector3(1.2, 5.0, 1.2), Vector3(8.0, 2.0, -10.0), ice_material, "IcePillar")

	create_crystal(Vector3(0.0, 1.1, -8.0))
	create_crystal(Vector3(0.0, 1.2, -18.0))
	create_crystal(Vector3(4.5, 2.0, -25.0))
	create_crystal(Vector3(0.0, 2.8, -31.0))
	create_crystal(Vector3(-4.5, 3.4, -37.0))
	create_crystal(Vector3(0.0, 3.5, -45.0))


func create_crystal(position: Vector3) -> void:
	var crystal := Area3D.new()
	crystal.name = "ICE_Crystal"
	crystal.position = position
	crystal.set_meta("collected", false)

	var mesh_instance := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.65, 1.0, 0.65)
	mesh_instance.mesh = mesh
	mesh_instance.material_override = make_material(Color(0.18, 0.92, 1.0), 0.25, 0.2)
	crystal.add_child(mesh_instance)

	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.85
	collision.shape = shape
	crystal.add_child(collision)

	crystal.body_entered.connect(_on_crystal_body_entered.bind(crystal))
	add_child(crystal)


func _on_crystal_body_entered(body: Node3D, crystal: Area3D) -> void:
	if body == player and not bool(crystal.get_meta("collected", false)):
		crystal.set_meta("collected", true)
		score += 1
		update_hud()
		crystal.queue_free()


func create_penguin() -> void:
	player = CharacterBody3D.new()
	player.name = "Penguin"
	player.position = Vector3(0.0, 0.1, 5.0)
	player.floor_snap_length = 0.25

	var capsule := CollisionShape3D.new()
	var capsule_shape := CapsuleShape3D.new()
	capsule_shape.radius = 0.48
	capsule_shape.height = 2.2
	capsule.shape = capsule_shape
	capsule.position.y = 1.1
	player.add_child(capsule)

	var black := make_material(Color(0.025, 0.035, 0.05), 0.0, 0.42)
	var white := make_material(Color(0.94, 0.97, 1.0), 0.0, 0.55)
	var orange := make_material(Color(1.0, 0.38, 0.045), 0.0, 0.5)

	add_sphere(player, Vector3(0.0, 1.05, 0.0), Vector3(0.72, 0.95, 0.58), black)
	add_sphere(player, Vector3(0.0, 0.98, -0.48), Vector3(0.48, 0.72, 0.16), white)
	add_sphere(player, Vector3(0.0, 1.92, -0.03), Vector3(0.52, 0.52, 0.5), black)

	add_sphere(player, Vector3(-0.19, 2.02, -0.46), Vector3(0.095, 0.11, 0.055), white)
	add_sphere(player, Vector3(0.19, 2.02, -0.46), Vector3(0.095, 0.11, 0.055), white)
	add_sphere(player, Vector3(-0.19, 2.02, -0.515), Vector3(0.042, 0.055, 0.025), black)
	add_sphere(player, Vector3(0.19, 2.02, -0.515), Vector3(0.042, 0.055, 0.025), black)

	add_sphere(player, Vector3(0.0, 1.86, -0.62), Vector3(0.19, 0.12, 0.24), orange)
	add_sphere(player, Vector3(-0.66, 1.12, 0.0), Vector3(0.18, 0.62, 0.28), black)
	add_sphere(player, Vector3(0.66, 1.12, 0.0), Vector3(0.18, 0.62, 0.28), black)
	add_sphere(player, Vector3(-0.28, 0.18, -0.12), Vector3(0.28, 0.13, 0.42), orange)
	add_sphere(player, Vector3(0.28, 0.18, -0.12), Vector3(0.28, 0.13, 0.42), orange)

	add_child(player)


func add_sphere(parent: Node3D, position: Vector3, scale_value: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	instance.mesh = mesh
	instance.position = position
	instance.scale = scale_value
	instance.material_override = material
	parent.add_child(instance)
	return instance


func create_camera() -> void:
	camera = Camera3D.new()
	camera.name = "ThirdPersonCamera"
	camera.current = true
	camera.fov = 72.0
	camera.position = player.global_position + Vector3(0.0, 4.5, 8.5)
	add_child(camera)
	camera.look_at(player.global_position + Vector3(0.0, 1.0, 0.0), Vector3.UP)


func create_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 18.0)
	panel.custom_minimum_size = Vector2(210.0, 54.0)
	layer.add_child(panel)

	hud_label = Label.new()
	hud_label.text = "ICE GAME   |   ICE: 0"
	hud_label.add_theme_font_size_override("font_size", 22)
	hud_label.add_theme_color_override("font_color", Color(0.04, 0.16, 0.24))
	panel.add_child(hud_label)


func update_hud() -> void:
	if hud_label != null:
		hud_label.text = "ICE GAME   |   ICE: " + str(score)


func create_touch_controls() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TouchControls"
	layer.layer = 2
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.add_child(root)

	make_touch_button(root, "◀", Vector2(28, -150), Vector2(88, 88), "left")
	make_touch_button(root, "▶", Vector2(212, -150), Vector2(88, 88), "right")
	make_touch_button(root, "▲", Vector2(120, -242), Vector2(88, 88), "forward")
	make_touch_button(root, "▼", Vector2(120, -58), Vector2(88, 88), "back")
	make_touch_button(root, "JUMP", Vector2(-132, -150), Vector2(112, 112), "jump", true)


func make_touch_button(parent: Control, caption: String, offset_position: Vector2, button_size: Vector2, action_name: String, right_side: bool = false) -> void:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = button_size
	button.size = button_size
	button.add_theme_font_size_override("font_size", 25 if action_name != "jump" else 20)
	button.modulate = Color(1.0, 1.0, 1.0, 0.78)

	if right_side:
		button.anchor_left = 1.0
		button.anchor_right = 1.0
		button.anchor_top = 1.0
		button.anchor_bottom = 1.0
		button.offset_left = offset_position.x
		button.offset_right = offset_position.x + button_size.x
		button.offset_top = offset_position.y
		button.offset_bottom = offset_position.y + button_size.y
	else:
		button.anchor_left = 0.0
		button.anchor_right = 0.0
		button.anchor_top = 1.0
		button.anchor_bottom = 1.0
		button.offset_left = offset_position.x
		button.offset_right = offset_position.x + button_size.x
		button.offset_top = offset_position.y
		button.offset_bottom = offset_position.y + button_size.y

	button.button_down.connect(_on_touch_button_down.bind(action_name))
	button.button_up.connect(_on_touch_button_up.bind(action_name))
	parent.add_child(button)


func _on_touch_button_down(action_name: String) -> void:
	match action_name:
		"left":
			touch_left = true
		"right":
			touch_right = true
		"forward":
			touch_forward = true
		"back":
			touch_back = true
		"jump":
			touch_jump = true


func _on_touch_button_up(action_name: String) -> void:
	match action_name:
		"left":
			touch_left = false
		"right":
			touch_right = false
		"forward":
			touch_forward = false
		"back":
			touch_back = false
		"jump":
			touch_jump = false


func _physics_process(delta: float) -> void:
	if player == null:
		return

	var input_x := 0.0
	var input_z := 0.0

	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or touch_left:
		input_x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or touch_right:
		input_x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or touch_forward:
		input_z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or touch_back:
		input_z += 1.0

	var movement := Vector3(input_x, 0.0, input_z)
	if movement.length() > 1.0:
		movement = movement.normalized()

	player.velocity.x = movement.x * MOVE_SPEED
	player.velocity.z = movement.z * MOVE_SPEED

	if not player.is_on_floor():
		player.velocity.y -= GRAVITY * delta
	else:
		if player.velocity.y < 0.0:
			player.velocity.y = 0.0

	var jump_down := Input.is_key_pressed(KEY_SPACE) or touch_jump
	if jump_down and not jump_was_down and player.is_on_floor():
		player.velocity.y = JUMP_FORCE

	jump_was_down = jump_down
	player.move_and_slide()

	if player.global_position.y < RESPAWN_Y:
		player.global_position = Vector3(0.0, 0.1, 5.0)
		player.velocity = Vector3.ZERO


func _process(delta: float) -> void:
	if camera == null or player == null:
		return

	var target_position := player.global_position + Vector3(0.0, 4.5, 8.5)
	camera.global_position = camera.global_position.lerp(target_position, min(delta * 5.0, 1.0))
	camera.look_at(player.global_position + Vector3(0.0, 1.0, 0.0), Vector3.UP)

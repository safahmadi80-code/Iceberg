
extends CharacterBody3D
class_name IceExplorer

# ICE GAME - Explorer Controller
# Godot 4.6

signal health_changed(value: int)
signal stamina_changed(value: float)
signal climbing_changed(active: bool)

@export_group("Movement")
@export var walk_speed: float = 4.2
@export var sprint_speed: float = 7.0
@export var acceleration: float = 16.0
@export var deceleration: float = 20.0
@export var air_control: float = 0.55
@export var jump_velocity: float = 6.2
@export var gravity: float = 19.0
@export var turn_speed: float = 10.0

@export_group("Climbing")
@export var climb_speed: float = 2.8
@export var climb_stamina_drain: float = 12.0
@export var climb_wall_distance: float = 0.85
@export var climb_wall_check_height: float = 1.1

@export_group("Stamina")
@export var max_stamina: float = 100.0
@export var stamina_regen: float = 17.0
@export var sprint_stamina_drain: float = 9.0

@export_group("Health")
@export var max_health: int = 100

var health: int = 100
var stamina: float = 100.0

var checkpoint: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var sprinting: bool = false

var move_input: Vector2 = Vector2.ZERO
var climb_input: Vector2 = Vector2.ZERO

var jump_requested: bool = false
var is_climbing: bool = false
var climb_surface_normal: Vector3 = Vector3.FORWARD
var movement_locked: bool = false

var visual_root: Node3D
var body_mesh: MeshInstance3D
var head_mesh: MeshInstance3D

var _gravity_enabled: bool = true


func _ready() -> void:
	health = max_health
	stamina = max_stamina

	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(48.0)
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED

	_create_collision()
	_create_character_visuals()


func _physics_process(delta: float) -> void:
	if movement_locked:
		velocity = Vector3.ZERO
		return

	if is_climbing:
		_process_climbing(delta)
	else:
		_process_normal_movement(delta)

	move_and_slide()

	_update_visual_rotation(delta)
	_update_stamina(delta)


func _create_collision() -> void:
	var collision := CollisionShape3D.new()
	collision.name = "ExplorerCollision"

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.8

	collision.shape = capsule
	collision.position = Vector3(0.0, 0.9, 0.0)

	add_child(collision)


func _create_character_visuals() -> void:
	visual_root = Node3D.new()
	visual_root.name = "ExplorerVisual"
	add_child(visual_root)

	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color(0.12, 0.24, 0.31)
	body_material.roughness = 0.85

	var body_capsule := CapsuleMesh.new()
	body_capsule.radius = 0.31
	body_capsule.height = 1.05

	body_mesh = MeshInstance3D.new()
	body_mesh.name = "Body"
	body_mesh.mesh = body_capsule
	body_mesh.material_override = body_material
	body_mesh.position = Vector3(0.0, 0.92, 0.0)
	visual_root.add_child(body_mesh)

	var head_material := StandardMaterial3D.new()
	head_material.albedo_color = Color(0.72, 0.57, 0.43)

	var head := SphereMesh.new()
	head.radius = 0.23
	head.height = 0.46

	head_mesh = MeshInstance3D.new()
	head_mesh.name = "Head"
	head_mesh.mesh = head
	head_mesh.material_override = head_material
	head_mesh.position = Vector3(0.0, 1.65, 0.0)
	visual_root.add_child(head_mesh)

	var backpack_material := StandardMaterial3D.new()
	backpack_material.albedo_color = Color(0.09, 0.12, 0.14)

	var backpack := MeshInstance3D.new()
	var backpack_mesh := BoxMesh.new()
	backpack_mesh.size = Vector3(0.42, 0.52, 0.22)
	backpack.mesh = backpack_mesh
	backpack.material_override = backpack_material
	backpack.position = Vector3(0.0, 1.0, 0.27)
	visual_root.add_child(backpack)


func set_move_input(value: Vector2) -> void:
	move_input = value.limit_length(1.0)


func request_jump() -> void:
	if not is_climbing:
		jump_requested = true
	else:
		# جهش از دیواره هنگام صعود
		_climb_jump()


func _process_normal_movement(delta: float) -> void:
	var forward := Vector3(
		-sin(yaw),
		0.0,
		-cos(yaw)
	)

	var right := Vector3(
		cos(yaw),
		0.0,
		-sin(yaw)
	)

	var direction := (
		right * move_input.x +
		forward * move_input.y
	)

	direction = direction.limit_length(1.0)

	var target_speed := walk_speed

	if sprinting and stamina > 1.0 and direction.length() > 0.1:
		target_speed = sprint_speed
		stamina = maxf(
			0.0,
			stamina - sprint_stamina_drain * delta
		)

	var target_velocity := direction * target_speed

	var control := acceleration

	if direction.length() < 0.05:
		control = deceleration

	if not is_on_floor():
		control *= air_control

	velocity.x = move_toward(
		velocity.x,
		target_velocity.x,
		control * delta
	)

	velocity.z = move_toward(
		velocity.z,
		target_velocity.z,
		control * delta
	)

	if _gravity_enabled and not is_on_floor():
		velocity.y -= gravity * delta
	else:
		if is_on_floor() and velocity.y < 0.0:
			velocity.y = 0.0

	if jump_requested and is_on_floor():
		velocity.y = jump_velocity

	jump_requested = false

	if direction.length() > 0.12:
		var desired_yaw := atan2(
			-direction.x,
			-direction.z
		)

		visual_root.rotation.y = lerp_angle(
			visual_root.rotation.y,
			desired_yaw,
			minf(turn_speed * delta, 1.0)
		)


func _update_visual_rotation(delta: float) -> void:
	if visual_root == null:
		return

	if is_climbing:
		return

	if move_input.length() < 0.08:
		return


func _update_stamina(delta: float) -> void:
	if is_climbing:
		return

	if sprinting and move_input.length() > 0.1:
		return

	stamina = minf(
		max_stamina,
		stamina + stamina_regen * delta
	)

	stamina_changed.emit(stamina)


func begin_climbing(
	wall_normal: Vector3 = Vector3.FORWARD
) -> void:
	if is_climbing:
		return

	if stamina <= 1.0:
		return

	is_climbing = true
	climb_surface_normal = wall_normal.normalized()

	velocity = Vector3.ZERO
	sprinting = false
	jump_requested = false

	climbing_changed.emit(true)


func end_climbing() -> void:
	if not is_climbing:
		return

	is_climbing = false
	climb_input = Vector2.ZERO

	climbing_changed.emit(false)


func set_climb_input(value: Vector2) -> void:
	climb_input = value.limit_length(1.0)


func _process_climbing(delta: float) -> void:
	if stamina <= 0.0:
		end_climbing()
		velocity.y = -1.5
		return

	var up_direction := Vector3.UP

	var wall_right := up_direction.cross(
		climb_surface_normal
	).normalized()

	if wall_right.length() < 0.01:
		wall_right = Vector3.RIGHT

	var climb_direction := (
		up_direction * climb_input.y +
		wall_right * climb_input.x
	)

	climb_direction = climb_direction.limit_length(1.0)

	velocity = climb_direction * climb_speed

	stamina = maxf(
		0.0,
		stamina - climb_stamina_drain * delta
	)

	# نگه داشتن شخصیت نزدیک سطح صعود
	var target_position := (
		global_position -
		climb_surface_normal * 0.38
	)

	var correction := target_position - global_position
	velocity += correction * 2.0

	if climb_input.length() > 0.1:
		var face_direction := -climb_surface_normal
		var desired_yaw := atan2(
			-face_direction.x,
			-face_direction.z
		)

		visual_root.rotation.y = lerp_angle(
			visual_root.rotation.y,
			desired_yaw,
			minf(turn_speed * delta, 1.0)
		)

	stamina_changed.emit(stamina)


func _climb_jump() -> void:
	end_climbing()

	velocity = (
		climb_surface_normal * 3.0 +
		Vector3.UP * jump_velocity * 0.8
	)


func set_climbing(
	active: bool,
	wall_normal: Vector3 = Vector3.FORWARD
) -> void:
	if active:
		begin_climbing(wall_normal)
	else:
		end_climbing()


func damage(amount: int) -> void:
	if amount <= 0:
		return

	health = maxi(0, health - amount)
	health_changed.emit(health)

	if health <= 0:
		respawn()


func heal(amount: int) -> void:
	if amount <= 0:
		return

	health = mini(max_health, health + amount)
	health_changed.emit(health)


func respawn() -> void:
	end_climbing()

	global_position = checkpoint
	velocity = Vector3.ZERO

	health = max_health
	stamina = max_stamina

	sprinting = false
	jump_requested = false
	move_input = Vector2.ZERO

	health_changed.emit(health)
	stamina_changed.emit(stamina)


func set_movement_locked(value: bool) -> void:
	movement_locked = value

	if value:
		velocity = Vector3.ZERO
		move_input = Vector2.ZERO
		sprinting = false


func refill_stamina(amount: float) -> void:
	stamina = clampf(
		stamina + amount,
		0.0,
		max_stamina
	)

	stamina_changed.emit(stamina)


func get_health_percent() -> float:
	return float(health) / float(max_health) * 100.0


func get_stamina_percent() -> float:
	return stamina / max_stamina * 100.0

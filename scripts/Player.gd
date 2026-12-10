
extends CharacterBody3D
class_name IceExplorer

# ICE GAME - Explorer Controller
# Godot 4.6

signal health_changed(value: int)
signal stamina_changed(value: float)
signal climbing_changed(active: bool)
signal climb_attempt_failed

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
@export var climb_attach_distance: float = 0.48
@export var climb_check_interval: float = 0.08
@export var climb_horizontal_speed: float = 2.2
@export var climb_wall_loss_grace: float = 0.18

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
var climb_toggle_requested: bool = false

var visual_root: Node3D
var body_mesh: MeshInstance3D
var head_mesh: MeshInstance3D

var _gravity_enabled: bool = true
var _climb_check_timer: float = 0.0
var _wall_lost_timer: float = 0.0
var _last_wall_point: Vector3 = Vector3.ZERO


func _ready() -> void:
	max_health = maxi(1, max_health)
	max_stamina = maxf(1.0, max_stamina)
	health = max_health
	stamina = max_stamina

	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(48.0)
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED

	_create_collision()
	_create_character_visuals()


func _physics_process(delta: float) -> void:
	print("INPUT=", move_input, " HORIZONTAL=", Vector2(velocity.x, velocity.z).length(), " POSITION=", global_position)

	if movement_locked:
		climb_toggle_requested = false
		velocity = Vector3.ZERO
		return

	if climb_toggle_requested:
		climb_toggle_requested = false
		if is_climbing:
			end_climbing()
		elif not try_begin_climbing():
			climb_attempt_failed.emit()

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
	if is_climbing:
		_climb_jump()
	else:
		jump_requested = true


func request_climb_toggle() -> void:
	climb_toggle_requested = true


func _process_normal_movement(delta: float) -> void:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))

	var direction := (
		right * move_input.x +
		forward * move_input.y
	).limit_length(1.0)

	var target_speed := walk_speed

	if sprinting and stamina > 1.0 and direction.length() > 0.1:
		target_speed = sprint_speed
		stamina = maxf(0.0, stamina - sprint_stamina_drain * delta)
		stamina_changed.emit(stamina)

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

	# اجرای پرش حتی هنگام حرکت و دویدن
	if jump_requested and is_on_floor():
		velocity.y = jump_velocity
		jump_requested = false
	elif _gravity_enabled and not is_on_floor():
		velocity.y -= gravity * delta
	elif is_on_floor() and velocity.y < 0.0:
		velocity.y = 0.0

	if direction.length() > 0.12:
		var desired_yaw := atan2(-direction.x, -direction.z)
		visual_root.rotation.y = lerp_angle(
			visual_root.rotation.y,
			desired_yaw,
			minf(turn_speed * delta, 1.0)
		)



func _update_visual_rotation(_delta: float) -> void:
	if visual_root == null or is_climbing:
		return


func _update_stamina(delta: float) -> void:
	if is_climbing:
		return

	if sprinting and move_input.length() > 0.1 and stamina > 1.0:
		return

	stamina = minf(max_stamina, stamina + stamina_regen * delta)
	stamina_changed.emit(stamina)


# این تابع از سمت دکمه صعود رابط موبایل فراخوانی می‌شود.
# اگر نرمال دیوار ارسال نشود، خود بازیکن دیوار روبه‌رو را بررسی می‌کند.
func begin_climbing(
	wall_normal: Vector3 = Vector3.ZERO
) -> void:
	if is_climbing or stamina <= 1.0 or movement_locked:
		return

	var wall_hit: Dictionary = {}
	if wall_normal.length() < 0.01:
		wall_hit = _find_wall_ahead()
	else:
		var supplied_normal := wall_normal.normalized()
		var ray_origin := global_position + Vector3.UP * climb_wall_check_height
		var query := PhysicsRayQueryParameters3D.create(
			ray_origin,
			ray_origin - supplied_normal * climb_wall_distance
		)
		query.exclude = [get_rid()]
		query.collide_with_areas = false
		query.collide_with_bodies = true
		wall_hit = get_world_3d().direct_space_state.intersect_ray(query)
		if wall_hit.is_empty():
			wall_hit = _find_wall_ahead()

	if wall_hit.is_empty():
		return

	var normal: Vector3 = wall_hit["normal"]
	if absf(normal.dot(Vector3.UP)) > 0.65:
		return

	_last_wall_point = wall_hit["position"]
	climb_surface_normal = normal.normalized()
	is_climbing = true
	sprinting = false
	jump_requested = false
	velocity = Vector3.ZERO

	_climb_check_timer = 0.0
	_wall_lost_timer = 0.0

	climbing_changed.emit(true)


func try_begin_climbing() -> bool:
	if is_climbing:
		return true

	var wall_hit := _find_wall_ahead()
	if wall_hit.is_empty():
		return false

	begin_climbing(wall_hit["normal"])
	return is_climbing


func end_climbing() -> void:
	if not is_climbing:
		return

	is_climbing = false
	climb_input = Vector2.ZERO
	climb_toggle_requested = false
	_climb_check_timer = 0.0
	_wall_lost_timer = 0.0

	climbing_changed.emit(false)


func set_climb_input(value: Vector2) -> void:
	climb_input = value.limit_length(1.0)


func _process_climbing(delta: float) -> void:
	if stamina <= 0.0:
		end_climbing()
		velocity = Vector3.DOWN * 1.5
		return

	_climb_check_timer -= delta

	if _climb_check_timer <= 0.0:
		_climb_check_timer = climb_check_interval

		var wall_hit := _check_current_wall()

		if wall_hit.is_empty():
			_wall_lost_timer += climb_check_interval

			if _wall_lost_timer >= climb_wall_loss_grace:
				end_climbing()
				velocity.y = -2.0
				return
		else:
			_wall_lost_timer = 0.0
			_last_wall_point = wall_hit["position"]
			climb_surface_normal = wall_hit["normal"].normalized()

	var wall_right := Vector3.UP.cross(climb_surface_normal).normalized()

	if wall_right.length() < 0.01:
		wall_right = Vector3.RIGHT

	var horizontal_motion := wall_right * climb_input.x * climb_horizontal_speed
	var vertical_motion := Vector3.UP * climb_input.y * climb_speed

	var desired_velocity := horizontal_motion + vertical_motion

	# حفظ فاصله مناسب از دیوار؛ بدون کشیدن ناگهانی بازیکن به داخل سطح
	var chest_position := global_position + Vector3.UP * climb_wall_check_height
	var desired_chest_position := (
		_last_wall_point +
		climb_surface_normal * climb_attach_distance
	)

	var correction := desired_chest_position - chest_position
	correction -= climb_surface_normal * correction.dot(climb_surface_normal)

	desired_velocity += correction * 3.0
	velocity = desired_velocity.limit_length(climb_speed)

	stamina = maxf(
		0.0,
		stamina - climb_stamina_drain * delta
	)
	stamina_changed.emit(stamina)

	var face_direction := -climb_surface_normal
	var desired_yaw := atan2(-face_direction.x, -face_direction.z)

	visual_root.rotation.y = lerp_angle(
		visual_root.rotation.y,
		desired_yaw,
		minf(turn_speed * delta, 1.0)
	)


func _find_wall_ahead() -> Dictionary:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()

	var origin := global_position + Vector3.UP * climb_wall_check_height
	var destination := origin + forward * climb_wall_distance

	var query := PhysicsRayQueryParameters3D.create(origin, destination)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result := get_world_3d().direct_space_state.intersect_ray(query)

	if result.is_empty():
		return {}

	var normal: Vector3 = result["normal"]

	if absf(normal.dot(Vector3.UP)) > 0.65:
		return {}

	return result


func _check_current_wall() -> Dictionary:
	var origin := global_position + Vector3.UP * climb_wall_check_height
	var destination := origin - climb_surface_normal * climb_wall_distance

	var query := PhysicsRayQueryParameters3D.create(origin, destination)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result := get_world_3d().direct_space_state.intersect_ray(query)

	if result.is_empty():
		return {}

	var normal: Vector3 = result["normal"]

	if absf(normal.dot(Vector3.UP)) > 0.65:
		return {}

	return result


func _climb_jump() -> void:
	var jump_direction := (
		climb_surface_normal * 3.2 +
		Vector3.UP * jump_velocity * 0.85
	)

	end_climbing()
	velocity = jump_direction
	jump_requested = false


func set_climbing(
	active: bool,
	wall_normal: Vector3 = Vector3.ZERO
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
	climb_input = Vector2.ZERO

	health_changed.emit(health)
	stamina_changed.emit(stamina)


func set_movement_locked(value: bool) -> void:
	movement_locked = value

	if value:
		velocity = Vector3.ZERO
		move_input = Vector2.ZERO
		climb_input = Vector2.ZERO
		sprinting = false
		end_climbing()


func refill_stamina(amount: float) -> void:
	stamina = clampf(stamina + amount, 0.0, max_stamina)
	stamina_changed.emit(stamina)


func get_health_percent() -> float:
	return clampf(float(health) / float(maxi(1, max_health)) * 100.0, 0.0, 100.0)


func get_stamina_percent() -> float:
	return clampf(stamina / maxf(1.0, max_stamina) * 100.0, 0.0, 100.0)


extends CharacterBody3D
class_name IceBeast

@export var target: Node3D
@export var origin: Vector3 = Vector3.ZERO

@export var alert_radius: float = 15.0
@export var attack_radius: float = 2.0
@export var speed: float = 2.7
@export var acceleration: float = 7.0
@export var gravity: float = 18.0
@export var health: int = 3
@export var attack_damage: float = 12.0
@export var attack_cooldown: float = 1.4

var attack_timer: float = 0.0
var stun_time: float = 0.0

var body_mesh: MeshInstance3D
var body_material: StandardMaterial3D

var _attack_ready := true
var _is_dead := false


func _ready() -> void:
	if origin == Vector3.ZERO:
		origin = global_position

	floor_snap_length = 0.35
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED

	_create_body()


func _create_body() -> void:
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.5
	collision.shape = capsule
	collision.position.y = 0.75
	add_child(collision)

	body_mesh = MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.42
	mesh.height = 1.5
	body_mesh.mesh = mesh
	body_mesh.position.y = 0.75

	body_material = StandardMaterial3D.new()
	body_material.albedo_color = Color(0.20, 0.29, 0.34)
	body_material.roughness = 0.88
	body_material.metallic = 0.05
	body_mesh.material_override = body_material
	add_child(body_mesh)

	_create_eye(Vector3(-0.17, 1.08, -0.34))
	_create_eye(Vector3(0.17, 1.08, -0.34))


func _create_eye(local_position: Vector3) -> void:
	var eye := MeshInstance3D.new()
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.065
	eye_mesh.height = 0.13
	eye.mesh = eye_mesh
	eye.position = local_position

	var eye_material := StandardMaterial3D.new()
	eye_material.albedo_color = Color(0.9, 0.18, 0.08)
	eye_material.emission_enabled = true
	eye_material.emission = Color(0.8, 0.08, 0.02)
	eye.material_override = eye_material

	add_child(eye)


func stun(seconds: float) -> void:
	if _is_dead:
		return

	stun_time = maxf(stun_time, seconds)
	velocity.x = 0.0
	velocity.z = 0.0


func hit() -> void:
	if _is_dead:
		return

	health -= 1

	if health <= 0:
		_is_dead = true
		queue_free()
		return

	stun(0.45)


func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	attack_timer = maxf(0.0, attack_timer - delta)
	stun_time = maxf(0.0, stun_time - delta)

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	if stun_time > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
		move_and_slide()
		return

	var desired_direction := Vector3.ZERO

	if is_instance_valid(target):
		var to_target := target.global_position - global_position
		to_target.y = 0.0

		var distance := to_target.length()

		if distance <= alert_radius:
			if distance > attack_radius:
				desired_direction = _safe_steering(to_target.normalized())
			else:
				_try_attack()
		else:
			desired_direction = _safe_steering(_direction_to_origin())

	else:
		desired_direction = _safe_steering(_direction_to_origin())

	if desired_direction.length_squared() > 0.01:
		desired_direction = desired_direction.normalized()

		velocity.x = move_toward(
			velocity.x,
			desired_direction.x * speed,
			acceleration * delta
		)
		velocity.z = move_toward(
			velocity.z,
			desired_direction.z * speed,
			acceleration * delta
		)

		look_at(global_position + desired_direction, Vector3.UP)
	else:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)

	move_and_slide()


func _direction_to_origin() -> Vector3:
	var direction := origin - global_position
	direction.y = 0.0

	if direction.length_squared() < 0.25:
		return Vector3.ZERO

	return direction.normalized()


func _safe_steering(direction: Vector3) -> Vector3:
	if direction.length_squared() < 0.01:
		return Vector3.ZERO

	if not _blocked_ahead(direction) and _has_floor_ahead(direction):
		return direction

	var left := direction.rotated(Vector3.UP, deg_to_rad(-55.0))
	var right := direction.rotated(Vector3.UP, deg_to_rad(55.0))

	var left_safe := not _blocked_ahead(left) and _has_floor_ahead(left)
	var right_safe := not _blocked_ahead(right) and _has_floor_ahead(right)

	if left_safe and right_safe:
		if _distance_to_target_in_direction(left) >= _distance_to_target_in_direction(right):
			return left
		return right

	if left_safe:
		return left

	if right_safe:
		return right

	return Vector3.ZERO


func _distance_to_target_in_direction(direction: Vector3) -> float:
	if not is_instance_valid(target):
		return 0.0

	var future_position := global_position + direction * 2.0
	var target_position := target.global_position
	target_position.y = future_position.y

	return future_position.distance_to(target_position)


func _blocked_ahead(direction: Vector3) -> bool:
	var start := global_position + Vector3.UP * 0.65
	var finish := start + direction.normalized() * 1.25

	var query := PhysicsRayQueryParameters3D.create(start, finish)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result := get_world_3d().direct_space_state.intersect_ray(query)
	return not result.is_empty()


func _has_floor_ahead(direction: Vector3) -> bool:
	var ahead := global_position + direction.normalized() * 0.9
	var start := ahead + Vector3.UP * 1.0
	var finish := ahead + Vector3.DOWN * 2.5

	var query := PhysicsRayQueryParameters3D.create(start, finish)
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result := get_world_3d().direct_space_state.intersect_ray(query)
	return not result.is_empty()


func _try_attack() -> void:
	if attack_timer > 0.0 or not is_instance_valid(target):
		return

	if target.has_method("damage"):
		target.call("damage", attack_damage)

	attack_timer = attack_cooldown

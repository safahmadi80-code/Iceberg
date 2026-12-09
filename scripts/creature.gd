
extends CharacterBody3D
class_name IceBeast

var target: Node3D
var origin := Vector3.ZERO
var alert_radius := 15.0
var attack_radius := 2.0
var speed := 2.7
var attack_timer := 0.0
var health := 3
var body_mesh: MeshInstance3D
var stun_time := 0.0


func _ready() -> void:
	origin = global_position

	var shape := CapsuleShape3D.new()
	shape.radius = 0.68
	shape.height = 2.1

	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 1.0
	add_child(col)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.25, 0.31)
	mat.roughness = 0.9

	var mesh := SphereMesh.new()
	body_mesh = MeshInstance3D.new()
	body_mesh.mesh = mesh
	body_mesh.scale = Vector3(1.25, 1.35, 0.9)
	body_mesh.position.y = 1.05
	body_mesh.material_override = mat
	add_child(body_mesh)

	var eyes := StandardMaterial3D.new()
	eyes.albedo_color = Color(1.0, 0.22, 0.06)
	eyes.emission_enabled = true
	eyes.emission = Color(0.9, 0.08, 0.015)

	for s in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = SphereMesh.new()
		eye.scale = Vector3(0.09, 0.09, 0.06)
		eye.position = Vector3(s * 0.22, 1.48, -0.39)
		eye.material_override = eyes
		add_child(eye)


func stun(seconds: float) -> void:
	stun_time = maxf(stun_time, seconds)


func hit() -> bool:
	health -= 1

	if health <= 0:
		queue_free()
		return true

	return false


func _has_floor_ahead(direction: Vector3) -> bool:
	if direction.length() < 0.1:
		return true

	var origin_point := (
		global_position +
		direction.normalized() * 1.35 +
		Vector3(0, 3.0, 0)
	)

	var query := PhysicsRayQueryParameters3D.create(
		origin_point,
		origin_point + Vector3(0, -6.0, 0)
	)

	query.exclude = [get_rid()]

	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _blocked_ahead(direction: Vector3) -> bool:
	if direction.length() < 0.1:
		return false

	var start := global_position + Vector3(0, 0.9, 0)

	var query := PhysicsRayQueryParameters3D.create(
		start,
		start + direction.normalized() * 1.7
	)

	var excluded: Array[RID] = [get_rid()]

	# بازیکن نباید به‌عنوان مانع مسیر هیولا تشخیص داده شود.
	if is_instance_valid(target) and target is CollisionObject3D:
		excluded.append(target.get_rid())

	query.exclude = excluded

	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _safe_steering(desired: Vector3) -> Vector3:
	if desired.length() < 0.1:
		return Vector3.ZERO

	var forward := desired.normalized()

	if not _blocked_ahead(forward) and _has_floor_ahead(forward):
		return forward

	var left := Vector3(-forward.z, 0, forward.x)
	var right := -left

	var left_ok := (
		_has_floor_ahead(left) and
		not _blocked_ahead(left)
	)

	var right_ok := (
		_has_floor_ahead(right) and
		not _blocked_ahead(right)
	)

	if left_ok and right_ok and is_instance_valid(target):
		var left_distance := global_position.distance_to(
			target.global_position - left * 2.0
		)

		var right_distance := global_position.distance_to(
			target.global_position - right * 2.0
		)

		return left if left_distance < right_distance else right

	if left_ok:
		return left

	if right_ok:
		return right

	return Vector3.ZERO


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return

	attack_timer = maxf(0.0, attack_timer - delta)

	if stun_time > 0.0:
		stun_time = maxf(0.0, stun_time - delta)

		velocity.x = move_toward(
			velocity.x,
			0.0,
			speed * 5.0 * delta
		)

		velocity.z = move_toward(
			velocity.z,
			0.0,
			speed * 5.0 * delta
		)

		if not is_on_floor():
			velocity.y -= 22.0 * delta
		else:
			velocity.y = -0.4

		move_and_slide()
		return

	var distance := global_position.distance_to(target.global_position)
	var direction := Vector3.ZERO

	if distance < alert_radius:
		direction = target.global_position - global_position
		direction.y = 0

		if distance > attack_radius + 0.15:
			direction = _safe_steering(direction)
		else:
			direction = Vector3.ZERO

		if direction.length() > 0.1:
			rotation.y = lerp_angle(
				rotation.y,
				atan2(-direction.x, -direction.z),
				delta * 4.0
			)

		if distance < attack_radius and attack_timer <= 0.0:
			if target.has_method("damage"):
				target.damage(12)

			attack_timer = 1.25

	else:
		var home := origin - global_position
		home.y = 0

		if home.length() > 2.0:
			direction = _safe_steering(home)

	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	if not is_on_floor():
		velocity.y -= 22.0 * delta
	else:
		velocity.y = -0.4

	move_and_slide()

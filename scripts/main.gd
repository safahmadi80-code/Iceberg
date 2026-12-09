extends Node3D

const ExplorerScript = preload("res://scripts/Player.gd")
const BeastScript = preload("res://scripts/creature.gd")
const SAVE_PATH := "user://ice_game_save.cfg"
const GRAVITY_FALL_LIMIT := -28.0

var player: IceExplorer
var camera: Camera3D
var camera_yaw := 0.0
var camera_pitch := -0.16
var camera_distance := 6.8
var first_person := false
var look_finger := -1
var last_look := Vector2.ZERO
var joystick: TouchStick
var hud_layer: CanvasLayer
var score_label: Label
var mission_label: Label
var hint_label: Label
var health_label: Label
var objective_label: Label
var stamina_bar: ProgressBar
var stage := 1
var score := 0
var coins := 0
var relics := 0
var gear := {"ice_axe": false, "rope": false, "flare": false}
var stage_gate: Area3D
var hint_time := 0.0
var gate_unlocked := false
var enemies: Array[IceBeast] = []
var defeated_enemy_ids: Array[String] = []
var collectibles: Array[Node3D] = []
var breakable_barriers: Array[StaticBody3D] = []
var rope_routes: Array[Dictionary] = []
var collected_ids: Array[String] = []
var axe_barrier_broken := false
var rope_crossing_complete := false
var flare_used := false
var attack_cooldown := 0.0
var hazards: Array[Area3D] = []
var materials := {}
var stage_names := ["یخچال بیرونی", "دره شکاف‌ها", "غار آبی", "کشتی مدفون", "تالار زندانیان"]
var mission_text := "راه ورود به کوه یخ را پیدا کن"
var checkpoint_positions := [Vector3(0, 1, 9), Vector3(-18, 1, -65), Vector3(0, 1, -116), Vector3(18, 1, -153), Vector3(0, 1, -198)]

func _ready() -> void:
	_setup_materials()
	_create_environment()
	_create_campaign()
	_create_player()
	_assign_beast_targets()
	_create_camera()
	_create_interface()
	_load_progress()
	_update_hud()
	_show_hint("به ICE GAME خوش آمدی؛ مسیر کوه یخی را کشف کن")

func _process(delta: float) -> void:
	if player == null:
		return
	hint_time = maxf(0.0, hint_time - delta)
	if hint_time == 0.0 and hint_label:
		hint_label.text = ""
	for item in collectibles:
		if is_instance_valid(item):
			item.rotate_y(delta * 1.0)
	if player.global_position.y < GRAVITY_FALL_LIMIT:
		player.respawn()
		_show_hint("از آخرین اردوگاه امن دوباره شروع کردی")
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	_update_hud()

func _physics_process(_delta: float) -> void:
	# Camera physics queries are performed only during the physics frame.
	if is_instance_valid(camera) and is_instance_valid(player):
		_update_camera(_delta)
	if is_instance_valid(player) and player.global_position.z < -255.0:
		player.global_position = player.checkpoint
		player.velocity = Vector3.ZERO

func _setup_materials() -> void:
	materials.snow = _mat(Color(0.84, 0.93, 0.98), 0.94)
	materials.ice = _mat(Color(0.25, 0.58, 0.72), 0.25, 0.15)
	materials.blue = _mat(Color(0.44, 0.79, 0.91), 0.22, 0.12)
	materials.deep = _mat(Color(0.035, 0.12, 0.20), 0.3, 0.2)
	materials.rock = _mat(Color(0.19, 0.27, 0.32), 0.95)
	materials.metal = _mat(Color(0.24, 0.31, 0.34), 0.42, 0.7)
	materials.gold = _mat(Color(1.0, 0.62, 0.12), 0.3, 0.55)
	materials.glow = _mat(Color(0.12, 0.9, 1.0), 0.18, 0.25)
	materials.glow.emission_enabled = true
	materials.glow.emission = Color(0.03, 0.5, 0.8)
	materials.wood = _mat(Color(0.22, 0.13, 0.08), 0.9)
	materials.ancient_stone = _mat(Color(0.29, 0.31, 0.32), 0.92)
	materials.cave_ice = _mat(Color(0.075, 0.20, 0.29), 0.34, 0.12)

func _mat(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _create_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.025, 0.09, 0.18)
	sky_mat.sky_horizon_color = Color(0.42, 0.66, 0.79)
	sky_mat.ground_bottom_color = Color(0.035, 0.09, 0.14)
	sky_mat.ground_horizon_color = Color(0.32, 0.49, 0.58)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.72, 0.84)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.42, 0.62, 0.72)
	env.fog_density = 0.0045
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 8, -90)
	fill.light_color = Color(0.25, 0.65, 1.0)
	fill.light_energy = 1.4
	fill.omni_range = 38
	add_child(fill)
	_create_snow()

func _create_snow() -> void:
	var p := GPUParticles3D.new()
	p.name = "Snowfall"
	p.amount = 500
	p.lifetime = 8.0
	p.visibility_aabb = AABB(Vector3(-45, -5, -270), Vector3(90, 38, 310))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.08, -1.0, 0.04)
	process.initial_velocity_min = 0.7
	process.initial_velocity_max = 1.9
	process.gravity = Vector3(0, -0.12, 0)
	process.scale_min = 0.025
	process.scale_max = 0.065
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(42, 18, 145)
	p.process_material = process
	var mesh := SphereMesh.new()
	mesh.radius = 0.025
	mesh.height = 0.05
	var draw := MeshInstance3D.new()
	draw.mesh = mesh
	draw.material_override = materials.snow
	p.draw_pass_1 = draw
	p.position = Vector3(0, 10, -125)
	add_child(p)

func _create_campaign() -> void:
	# A single connected mountain route, with distinct playable regions.
	_add_platform(Vector3(34, 1.5, 34), Vector3(0, -0.75, 8), materials.snow, "OuterShelf")
	_add_platform(Vector3(12, 1.2, 24), Vector3(0, -0.6, -20), materials.ice, "GlacierCauseway")
	_add_platform(Vector3(8, 1.2, 9), Vector3(0, 0.2, -37), materials.blue, "CrackBridge")
	_add_platform(Vector3(5, 1.0, 6), Vector3(-5, 0.8, -47), materials.ice, "BrokenStepA")
	_add_platform(Vector3(5, 1.0, 6), Vector3(-11, 1.5, -55), materials.blue, "BrokenStepB")
	_add_platform(Vector3(9, 1.2, 10), Vector3(-18, 1.4, -65), materials.snow, "RavineCamp")
	_add_platform(Vector3(13, 1.4, 22), Vector3(-18, 0.7, -84), materials.deep, "BlueCaveFloor")
	_add_platform(Vector3(8, 1.2, 9), Vector3(-9, 1.0, -101), materials.ice, "CaveBridge")
	_add_platform(Vector3(15, 1.3, 18), Vector3(0, 0.6, -116), materials.blue, "FrozenLake")
	_add_platform(Vector3(12, 1.2, 20), Vector3(15, 0.4, -136), materials.ice, "BuriedShipApproach")
	_add_platform(Vector3(16, 1.3, 16), Vector3(18, 0.8, -153), materials.snow, "ShipDeck")
	_add_platform(Vector3(10, 1.2, 20), Vector3(9, 0.4, -174), materials.deep, "LowerTunnel")
	_add_platform(Vector3(18, 1.4, 22), Vector3(0, 0.6, -198), materials.ice, "PrisonHall")
	_add_platform(Vector3(18, 1.4, 20), Vector3(0, 0.6, -224), materials.blue, "AncientSanctum")
	_add_platform(Vector3(24, 1.4, 20), Vector3(0, 0.6, -248), materials.deep, "FinalGateHall")
	_create_route_connectors()
	_create_cliff_walls()
	_create_ice_arches()
	_create_subterranean_caverns()
	_create_frozen_ship()
	_create_hidden_route()
	_create_escape_routes()
	_create_tool_challenges()
	_create_hazards()
	_create_pickups()
	_create_gates()
	_create_beasts()

func _add_platform(size_v: Vector3, pos: Vector3, material: Material, node_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size_v
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	body.add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = size_v
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body


func _create_route_connectors() -> void:
	# Continuous collision-backed route between consecutive campaign platforms.
	# The lower tunnel to prison hall gap is reserved for the rope traversal.
	var route := [
		{"p": Vector3(0, -0.75, 8), "top": 0.0},
		{"p": Vector3(0, -0.6, -20), "top": 0.0},
		{"p": Vector3(0, 0.2, -37), "top": 0.8},
		{"p": Vector3(-5, 0.8, -47), "top": 1.3},
		{"p": Vector3(-11, 1.5, -55), "top": 2.0},
		{"p": Vector3(-18, 1.4, -65), "top": 2.0},
		{"p": Vector3(-18, 0.7, -84), "top": 1.4},
		{"p": Vector3(-9, 1.0, -101), "top": 1.6},
		{"p": Vector3(0, 0.6, -116), "top": 1.25},
		{"p": Vector3(15, 0.4, -136), "top": 1.0},
		{"p": Vector3(18, 0.8, -153), "top": 1.45},
		{"p": Vector3(9, 0.4, -174), "top": 1.0},
		{"p": Vector3(0, 0.6, -198), "top": 1.3},
		{"p": Vector3(0, 0.6, -224), "top": 1.3},
		{"p": Vector3(0, 0.6, -248), "top": 1.3}
	]
	for i in range(route.size() - 1):
		if i == 11:
			continue
		var a: Dictionary = route[i]
		var b: Dictionary = route[i + 1]
		var pa: Vector3 = a["p"]
		var pb: Vector3 = b["p"]
		var delta := pb - pa
		var length := Vector2(delta.x, delta.z).length()
		var yaw := atan2(delta.x, delta.z)
		var top_height := (float(a["top"]) + float(b["top"])) * 0.5
		var bridge := _add_platform(Vector3(5.2, 0.7, length + 1.8), Vector3((pa.x + pb.x) * 0.5, top_height - 0.35, (pa.z + pb.z) * 0.5), materials.ice, "RouteConnector_%02d" % i)
		bridge.rotation.y = yaw

func _create_escape_routes() -> void:
	# Side ledges are connected to the main route by collision-backed walkways.
	_add_platform(Vector3(4.0, 0.8, 10.0), Vector3(5.0, 0.45, -42.0), materials.blue, "RavineSideEscape")
	_add_route_link(Vector3(0, 0.2, -37), 0.8, Vector3(5.0, 0.45, -42.0), 0.85, 3.4, "RavineEscapeEntry")
	_add_route_link(Vector3(5.0, 0.45, -42.0), 0.85, Vector3(-5.0, 0.8, -47.0), 1.3, 3.4, "RavineEscapeExit")

	_add_platform(Vector3(4.0, 0.8, 9.0), Vector3(-25.5, 1.35, -88.0), materials.ice, "CaveNorthEscape")
	_add_route_link(Vector3(-18.0, 0.7, -84.0), 1.4, Vector3(-25.5, 1.35, -88.0), 1.75, 3.4, "CaveEscapeEntry")
	# This ledge joins the existing hidden shelf and gives a safe retreat from the cave.

	_add_platform(Vector3(4.0, 0.8, 10.0), Vector3(10.0, 0.9, -116.0), materials.blue, "LakeEastEscape")
	_add_route_link(Vector3(0.0, 0.6, -116.0), 1.25, Vector3(10.0, 0.9, -116.0), 1.3, 3.4, "LakeEscapeLink")

	_add_platform(Vector3(4.0, 0.8, 10.0), Vector3(-1.0, 1.05, -180.0), materials.ice, "TunnelWestEscape")
	_add_route_link(Vector3(9.0, 0.4, -174.0), 1.0, Vector3(-1.0, 1.05, -180.0), 1.45, 3.4, "TunnelEscapeLink")

	_add_platform(Vector3(4.0, 0.8, 8.0), Vector3(12.0, 1.25, -194.0), materials.blue, "PrisonEastEscape")
	_add_route_link(Vector3(0.0, 0.6, -198.0), 1.3, Vector3(12.0, 1.25, -194.0), 1.65, 3.4, "PrisonEscapeLink")

func _add_route_link(from_pos: Vector3, from_top: float, to_pos: Vector3, to_top: float, width: float, node_name: String) -> void:
	var delta := to_pos - from_pos
	var length := Vector2(delta.x, delta.z).length()
	var yaw := atan2(delta.x, delta.z)
	var mid_top := (from_top + to_top) * 0.5
	var link := _add_platform(Vector3(width, 0.7, length + 1.2), Vector3((from_pos.x + to_pos.x) * 0.5, mid_top - 0.35, (from_pos.z + to_pos.z) * 0.5), materials.ice, node_name)
	link.rotation.y = yaw

func _add_rock(pos: Vector3, scale_v: Vector3, material: Material, shape_type := 0) -> void:
	var mesh_instance := MeshInstance3D.new()
	if shape_type == 1:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.08
		cone.bottom_radius = 0.5
		cone.height = 1.0
		cone.radial_segments = 6
		mesh_instance.mesh = cone
	else:
		mesh_instance.mesh = SphereMesh.new()
	mesh_instance.position = pos
	mesh_instance.scale = scale_v
	mesh_instance.material_override = material
	add_child(mesh_instance)

func _create_cliff_walls() -> void:
	for i in range(16):
		var z := 5.0 - float(i) * 16.0
		var h := 15.0 + float((i * 7) % 6) * 3.5
		_add_rock(Vector3(-25.0 - float(i % 3) * 2.0, h * 0.45, z), Vector3(9, h, 12), materials.rock)
		_add_rock(Vector3(25.0 + float((i + 2) % 3) * 2.0, h * 0.5, z - 4), Vector3(10, h + 5, 13), materials.ice)
	# Solid boundaries stop the player and creatures leaving the playable corridor.
	_add_solid_boundary(Vector3(-35.5, 7.0, -125.0), Vector3(2.0, 14.0, 290.0), "WestCliffCollision")
	_add_solid_boundary(Vector3(35.5, 7.0, -125.0), Vector3(2.0, 14.0, 290.0), "EastCliffCollision")
	for i in range(24):
		var x := -20.0 + float((i * 13) % 40)
		var z := -8.0 - float(i) * 9.0
		_add_rock(Vector3(x, 2.0, z), Vector3(0.7, 2.8 + float(i % 4), 0.8), materials.blue, 1)
	for i in range(9):
		var x := -34.0 + float(i) * 8.5
		_add_rock(Vector3(x, 12.0 + float(i % 3) * 3.0, -278), Vector3(8, 26, 14), materials.deep, 1)


func _add_solid_boundary(pos: Vector3, size_v: Vector3, node_name: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size_v
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

func _create_ice_arches() -> void:
	# نمای بیرونی کوه فقط از سازندهای طبیعی یخ و سنگ تشکیل می‌شود؛
	# هیچ قوس معماری، ساختمان یا مجسمه‌ای در خط آسمان بیرونی قرار نمی‌گیرد.
	for i in range(11):
		var z := -8.0 - float(i) * 17.0
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * (13.0 + float(i % 3) * 2.0)
		var height := 4.0 + float((i * 5) % 5) * 1.4
		_add_rock(
			Vector3(x, height * 0.5, z),
			Vector3(1.2, height, 2.0),
			materials.ice,
			1
		)
		_add_rock(
			Vector3(x + side * 1.1, height * 0.72, z - 1.8),
			Vector3(1.8, 1.4, 2.4),
			materials.blue
		)

func _create_subterranean_caverns() -> void:
	# بقایای تمدن فقط درون فضاهای زیرزمینی دیده می‌شوند.
	# پوسته‌ها و تزئینات زیر صرفاً بصری‌اند و برخورد یا مانع مسیر نمی‌سازند.
	_add_cave_shell(Vector3(-8.0, 9.5, -100.0), Vector3(16.0, 10.0, 19.0))
	_add_cave_shell(Vector3(10.0, 10.0, -158.0), Vector3(17.0, 11.0, 21.0))
	_add_cave_shell(Vector3(0.0, 11.0, -222.0), Vector3(19.0, 12.0, 23.0))

	_add_cave_column(Vector3(-14.0, 4.0, -94.0), 8.0, 0.8)
	_add_cave_column(Vector3(-2.0, 3.0, -108.0), 6.0, 0.65)
	_add_cave_wall_fragment(Vector3(-15.0, 2.8, -104.0), Vector3(3.0, 5.5, 0.7), -0.12)

	_add_cave_column(Vector3(20.0, 4.0, -165.0), 8.0, 0.75)
	_add_cave_wall_fragment(Vector3(3.0, 3.0, -166.0), Vector3(3.5, 5.0, 0.65), 0.18)

	_add_cave_column(Vector3(-13.0, 4.0, -218.0), 8.0, 0.8)
	_add_cave_column(Vector3(13.0, 3.5, -229.0), 7.0, 0.7)
	_add_cave_wall_fragment(Vector3(8.0, 2.8, -214.0), Vector3(3.0, 5.0, 0.65), -0.2)
	_add_cave_effigy(Vector3(-5.0, 1.6, -231.0))

func _add_cave_shell(pos: Vector3, scale_v: Vector3) -> void:
	var shell := MeshInstance3D.new()
	shell.name = "SubterraneanIceShell"
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	shell.mesh = sphere
	shell.position = pos
	shell.scale = scale_v
	var shell_material: StandardMaterial3D = materials.cave_ice.duplicate()
	shell_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var shell_color := shell_material.albedo_color
	shell_color.a = 0.18
	shell_material.albedo_color = shell_color
	shell.material_override = shell_material
	add_child(shell)

func _add_cave_column(pos: Vector3, height: float, radius: float) -> void:
	var column := MeshInstance3D.new()
	column.name = "BrokenAncientColumn"
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.72
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 7
	column.mesh = mesh
	column.position = pos
	column.material_override = materials.ancient_stone
	column.rotation.z = 0.035
	add_child(column)

func _add_cave_wall_fragment(pos: Vector3, size_v: Vector3, yaw: float) -> void:
	var fragment := MeshInstance3D.new()
	fragment.name = "CollapsedAncientWall"
	var mesh := BoxMesh.new()
	mesh.size = size_v
	fragment.mesh = mesh
	fragment.position = pos
	fragment.rotation.y = yaw
	fragment.material_override = materials.ancient_stone
	add_child(fragment)

func _add_cave_effigy(pos: Vector3) -> void:
	var effigy := MeshInstance3D.new()
	effigy.name = "WornStoneEffigy"
	var mesh := SphereMesh.new()
	mesh.radius = 0.65
	mesh.height = 1.5
	mesh.radial_segments = 8
	mesh.rings = 5
	effigy.mesh = mesh
	effigy.position = pos
	effigy.scale = Vector3(0.8, 1.7, 0.7)
	effigy.material_override = materials.ancient_stone
	add_child(effigy)

func _create_frozen_ship() -> void:
	var ship := Node3D.new()
	ship.name = "BuriedExplorationShip"
	ship.position = Vector3(20, 1.2, -148)
	ship.rotation_degrees.y = -16
	add_child(ship)
	_add_ship_piece(ship, Vector3(8, 0.9, 2.5), Vector3(0, 0.2, 0), materials.wood)
	_add_ship_piece(ship, Vector3(6, 0.5, 2.2), Vector3(0, 0.85, 0), materials.snow)
	_add_ship_piece(ship, Vector3(0.25, 7, 0.25), Vector3(0, 4.1, 0), materials.wood)
	_add_ship_piece(ship, Vector3(3.5, 3.8, 0.15), Vector3(1.4, 3.8, 0), materials.blue)
	_add_ship_piece(ship, Vector3(2.8, 2.7, 0.15), Vector3(-1.6, 3.2, 0), materials.ice)

func _add_ship_piece(parent: Node3D, size_v: Vector3, pos: Vector3, material: Material) -> void:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_v
	m.mesh = mesh
	m.position = pos
	m.material_override = material
	parent.add_child(m)

func _create_hidden_route() -> void:
	# Side ledge with a secret cache, reachable from the cave by a narrow shelf.
	_add_platform(Vector3(3.5, 0.8, 14), Vector3(-27, 1.2, -91), materials.blue, "HiddenLedge")
	_add_platform(Vector3(5, 0.8, 5), Vector3(-30, 2.0, -101), materials.snow, "HiddenCacheShelf")
	_add_route_link(Vector3(-27, 1.2, -91), 1.6, Vector3(-30, 2.0, -101), 2.4, 2.8, "HiddenCacheBridge")
	_add_rock(Vector3(-31, 3.0, -101), Vector3(1.1, 1.8, 0.8), materials.gold)


func _create_tool_challenges() -> void:
	# Axe barrier blocks the direct route from the frozen lake to the ship.
	var barrier := StaticBody3D.new()
	barrier.name = "BreakableIceWall"
	barrier.position = Vector3(8.0, 1.8, -128.0)
	var wall_mesh := MeshInstance3D.new()
	var wall_box := BoxMesh.new()
	wall_box.size = Vector3(7.0, 3.6, 1.0)
	wall_mesh.mesh = wall_box
	wall_mesh.material_override = materials.blue
	barrier.add_child(wall_mesh)
	var wall_shape := BoxShape3D.new()
	wall_shape.size = wall_box.size
	var wall_collision := CollisionShape3D.new()
	wall_collision.shape = wall_shape
	barrier.add_child(wall_collision)
	add_child(barrier)
	breakable_barriers.append(barrier)
	# Two rope anchors span the gap between the lower tunnel and prison hall.
	_add_rope_anchor(Vector3(9.0, 1.4, -180.0), Vector3(0.0, 1.4, -195.0))

func _add_rope_anchor(from_pos: Vector3, to_pos: Vector3) -> void:
	var anchor := OmniLight3D.new()
	anchor.position = from_pos + Vector3(0, 2.0, 0)
	anchor.light_color = Color(0.15, 0.85, 1.0)
	anchor.light_energy = 1.4
	anchor.omni_range = 4.0
	add_child(anchor)
	var marker := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	marker.mesh = sphere
	marker.position = anchor.position
	marker.material_override = materials.glow
	add_child(marker)
	var cable := MeshInstance3D.new()
	var cable_mesh := CylinderMesh.new()
	cable_mesh.top_radius = 0.045
	cable_mesh.bottom_radius = 0.045
	cable_mesh.height = from_pos.distance_to(to_pos)
	cable.mesh = cable_mesh
	cable.position = (from_pos + to_pos) * 0.5 + Vector3(0, 2.0, 0)
	cable.look_at(to_pos + Vector3(0, 2.0, 0), Vector3.UP)
	cable.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	cable.material_override = materials.metal
	add_child(cable)
	rope_routes.append({"from": from_pos, "to": to_pos, "used": false})

func _objective_status() -> String:
	match stage:
		1: return "به دروازه دره شکاف‌ها برس"
		2: return "ورودی غار آبی را پیدا کن"
		3:
			if not gear.ice_axe: return "تبر یخی را از کنار دریاچه بردار"
			if not axe_barrier_broken: return "با دکمه ابزار، دیواره یخی را بشکن"
			return "به کشتی مدفون برس"
		4:
			if not gear.rope: return "طناب را در تونل پیدا کن"
			if not rope_crossing_complete: return "کنار مهارگاه طناب، ابزار را فعال کن"
			return "به دروازه زندان باستانی برس"
		_:
			if not gear.flare and not flare_used and not _final_guardians_cleared(): return "منور را در تالار زندان پیدا کن"
			if not _final_guardians_cleared(): return "نگهبانان تالار را شکست بده؛ منور فقط موقت متوقفشان می‌کند"
			return "به دروازه نهایی برس و فصل نخست را کامل کن"

func _create_hazards() -> void:
	_create_hazard(Vector3(0, 0.6, -42), Vector3(7.5, 1.4, 3.0), "CrevasseVent", 18)
	_create_hazard(Vector3(-18, 1.5, -112), Vector3(11, 1.0, 2.5), "ThinIce", 15)
	_create_hazard(Vector3(11, 1.0, -182), Vector3(7, 1.2, 3.0), "FallingIce", 20)

func _create_hazard(pos: Vector3, size_v: Vector3, hazard_name: String, damage_amount: int) -> void:
	var area := Area3D.new()
	area.name = hazard_name
	area.position = pos
	area.set_meta("damage", damage_amount)
	var shape := BoxShape3D.new()
	shape.size = size_v
	var col := CollisionShape3D.new()
	col.shape = shape
	area.add_child(col)
	area.body_entered.connect(_on_hazard_entered.bind(area))
	add_child(area)
	hazards.append(area)
	var warning := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(size_v.x, 0.08, size_v.z)
	warning.mesh = plane
	warning.position = pos + Vector3(0, 0.1, 0)
	warning.material_override = _mat(Color(0.65, 0.18, 0.12, 0.7), 0.7)
	add_child(warning)

func _on_hazard_entered(body: Node3D, area: Area3D) -> void:
	if body == player:
		player.damage(int(area.get_meta("damage", 15)))
		_show_hint("خطر! مراقب شکاف‌ها و یخ ناپایدار باش")

func _create_pickups() -> void:
	var coin_positions := [Vector3(0, 1.6, -10), Vector3(0, 1.7, -24), Vector3(-5, 2.0, -47), Vector3(-18, 2.5, -65), Vector3(-18, 1.8, -85), Vector3(-30, 3.1, -101), Vector3(0, 1.8, -116), Vector3(18, 2.1, -153), Vector3(9, 1.7, -174), Vector3(0, 2.0, -198), Vector3(0, 2.0, -224), Vector3(0, 2.0, -248)]
	for i in range(coin_positions.size()):
		_create_pickup(coin_positions[i], "coin", 1, "ICE Coin")
	_create_pickup(Vector3(-18, 2.3, -68), "relic", 1, "Ancient Relic")
	_create_pickup(Vector3(-29, 3.0, -101), "relic", 3, "Hidden Relic")
	_create_pickup(Vector3(0, 1.8, -116), "ice_axe", 0, "Ice Axe")
	_create_pickup(Vector3(9, 1.8, -178), "rope", 0, "Climbing Rope")
	_create_pickup(Vector3(0, 2.0, -202), "flare", 0, "Signal Flare")
	_create_pickup(Vector3(-18, 2.0, -84), "medkit", 0, "Medkit")

func _create_pickup(pos: Vector3, kind: String, value: int, label: String) -> void:
	var area := Area3D.new()
	area.name = "Pickup_" + kind
	area.position = pos
	area.set_meta("kind", kind)
	area.set_meta("value", value)
	area.set_meta("label", label)
	area.set_meta("pickup_id", kind + "_" + str(int(pos.x * 10)) + "_" + str(int(pos.z * 10)))
	var mesh := MeshInstance3D.new()
	if kind == "coin" or kind == "relic":
		var prism := PrismMesh.new()
extends Node3D

const ExplorerScript = preload("res://scripts/Player.gd")
const BeastScript = preload("res://scripts/creature.gd")
const SAVE_PATH := "user://ice_game_save.cfg"
const GRAVITY_FALL_LIMIT := -28.0

var player: IceExplorer
var camera: Camera3D
var camera_yaw := 0.0
var camera_pitch := -0.16
var camera_distance := 6.8
var first_person := false
var look_finger := -1
var last_look := Vector2.ZERO
var joystick: TouchStick
var hud_layer: CanvasLayer
var score_label: Label
var mission_label: Label
var hint_label: Label
var health_label: Label
var objective_label: Label
var stamina_bar: ProgressBar
var stage := 1
var score := 0
var coins := 0
var relics := 0
var gear := {"ice_axe": false, "rope": false, "flare": false}
var stage_gate: Area3D
var hint_time := 0.0
var gate_unlocked := false
var enemies: Array[IceBeast] = []
var defeated_enemy_ids: Array[String] = []
var collectibles: Array[Node3D] = []
var breakable_barriers: Array[StaticBody3D] = []
var rope_routes: Array[Dictionary] = []
var collected_ids: Array[String] = []
var axe_barrier_broken := false
var rope_crossing_complete := false
var flare_used := false
var attack_cooldown := 0.0
var hazards: Array[Area3D] = []
var materials := {}
var stage_names := ["یخچال بیرونی", "دره شکاف‌ها", "غار آبی", "کشتی مدفون", "تالار زندانیان"]
var mission_text := "راه ورود به کوه یخ را پیدا کن"
var checkpoint_positions := [Vector3(0, 1, 9), Vector3(-18, 1, -65), Vector3(0, 1, -116), Vector3(18, 1, -153), Vector3(0, 1, -198)]

func _ready() -> void:
	_setup_materials()
	_create_environment()
	_create_campaign()
	_create_player()
	_assign_beast_targets()
	_create_camera()
	_create_interface()
	_load_progress()
	_update_hud()
	_show_hint("به ICE GAME خوش آمدی؛ مسیر کوه یخی را کشف کن")

func _process(delta: float) -> void:
	if player == null:
		return
	hint_time = maxf(0.0, hint_time - delta)
	if hint_time == 0.0 and hint_label:
		hint_label.text = ""
	for item in collectibles:
		if is_instance_valid(item):
			item.rotate_y(delta * 1.0)
	if player.global_position.y < GRAVITY_FALL_LIMIT:
		player.respawn()
		_show_hint("از آخرین اردوگاه امن دوباره شروع کردی")
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	_update_hud()

func _physics_process(_delta: float) -> void:
	# Camera physics queries are performed only during the physics frame.
	if is_instance_valid(camera) and is_instance_valid(player):
		_update_camera(_delta)
	if is_instance_valid(player) and player.global_position.z < -255.0:
		player.global_position = player.checkpoint
		player.velocity = Vector3.ZERO

func _setup_materials() -> void:
	materials.snow = _mat(Color(0.84, 0.93, 0.98), 0.94)
	materials.ice = _mat(Color(0.25, 0.58, 0.72), 0.25, 0.15)
	materials.blue = _mat(Color(0.44, 0.79, 0.91), 0.22, 0.12)
	materials.deep = _mat(Color(0.035, 0.12, 0.20), 0.3, 0.2)
	materials.rock = _mat(Color(0.19, 0.27, 0.32), 0.95)
	materials.metal = _mat(Color(0.24, 0.31, 0.34), 0.42, 0.7)
	materials.gold = _mat(Color(1.0, 0.62, 0.12), 0.3, 0.55)
	materials.glow = _mat(Color(0.12, 0.9, 1.0), 0.18, 0.25)
	materials.glow.emission_enabled = true
	materials.glow.emission = Color(0.03, 0.5, 0.8)
	materials.wood = _mat(Color(0.22, 0.13, 0.08), 0.9)
	materials.ancient_stone = _mat(Color(0.29, 0.31, 0.32), 0.92)
	materials.cave_ice = _mat(Color(0.075, 0.20, 0.29), 0.34, 0.12)

func _mat(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _create_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.025, 0.09, 0.18)
	sky_mat.sky_horizon_color = Color(0.42, 0.66, 0.79)
	sky_mat.ground_bottom_color = Color(0.035, 0.09, 0.14)
	sky_mat.ground_horizon_color = Color(0.32, 0.49, 0.58)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.72, 0.84)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.42, 0.62, 0.72)
	env.fog_density = 0.0045
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 8, -90)
	fill.light_color = Color(0.25, 0.65, 1.0)
	fill.light_energy = 1.4
	fill.omni_range = 38
	add_child(fill)
	_create_snow()

func _create_snow() -> void:
	var p := GPUParticles3D.new()
	p.name = "Snowfall"
	p.amount = 500
	p.lifetime = 8.0
	p.visibility_aabb = AABB(Vector3(-45, -5, -270), Vector3(90, 38, 310))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.08, -1.0, 0.04)
	process.initial_velocity_min = 0.7
	process.initial_velocity_max = 1.9
	process.gravity = Vector3(0, -0.12, 0)
	process.scale_min = 0.025
	process.scale_max = 0.065
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(42, 18, 145)
	p.process_material = process
	var mesh := SphereMesh.new()
	mesh.radius = 0.025
	mesh.height = 0.05
	var draw := MeshInstance3D.new()
	draw.mesh = mesh
	draw.material_override = materials.snow
	p.draw_pass_1 = draw
	p.position = Vector3(0, 10, -125)
	add_child(p)

func _create_campaign() -> void:
	# A single connected mountain route, with distinct playable regions.
	_add_platform(Vector3(34, 1.5, 34), Vector3(0, -0.75, 8), materials.snow, "OuterShelf")
	_add_platform(Vector3(12, 1.2, 24), Vector3(0, -0.6, -20), materials.ice, "GlacierCauseway")
	_add_platform(Vector3(8, 1.2, 9), Vector3(0, 0.2, -37), materials.blue, "CrackBridge")
	_add_platform(Vector3(5, 1.0, 6), Vector3(-5, 0.8, -47), materials.ice, "BrokenStepA")
	_add_platform(Vector3(5, 1.0, 6), Vector3(-11, 1.5, -55), materials.blue, "BrokenStepB")
	_add_platform(Vector3(9, 1.2, 10), Vector3(-18, 1.4, -65), materials.snow, "RavineCamp")
	_add_platform(Vector3(13, 1.4, 22), Vector3(-18, 0.7, -84), materials.deep, "BlueCaveFloor")
	_add_platform(Vector3(8, 1.2, 9), Vector3(-9, 1.0, -101), materials.ice, "CaveBridge")
	_add_platform(Vector3(15, 1.3, 18), Vector3(0, 0.6, -116), materials.blue, "FrozenLake")
	_add_platform(Vector3(12, 1.2, 20), Vector3(15, 0.4, -136), materials.ice, "BuriedShipApproach")
	_add_platform(Vector3(16, 1.3, 16), Vector3(18, 0.8, -153), materials.snow, "ShipDeck")
	_add_platform(Vector3(10, 1.2, 20), Vector3(9, 0.4, -174), materials.deep, "LowerTunnel")
	_add_platform(Vector3(18, 1.4, 22), Vector3(0, 0.6, -198), materials.ice, "PrisonHall")
	_add_platform(Vector3(18, 1.4, 20), Vector3(0, 0.6, -224), materials.blue, "AncientSanctum")
	_add_platform(Vector3(24, 1.4, 20), Vector3(0, 0.6, -248), materials.deep, "FinalGateHall")
	_create_route_connectors()
	_create_cliff_walls()
	_create_ice_arches()
	_create_subterranean_caverns()
	_create_frozen_ship()
	_create_hidden_route()
	_create_escape_routes()
	_create_tool_challenges()
	_create_hazards()
	_create_pickups()
	_create_gates()
	_create_beasts()

func _add_platform(size_v: Vector3, pos: Vector3, material: Material, node_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size_v
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	body.add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = size_v
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body


func _create_route_connectors() -> void:
	# Continuous collision-backed route between consecutive campaign platforms.
	# The lower tunnel to prison hall gap is reserved for the rope traversal.
	var route := [
		{"p": Vector3(0, -0.75, 8), "top": 0.0},
		{"p": Vector3(0, -0.6, -20), "top": 0.0},
		{"p": Vector3(0, 0.2, -37), "top": 0.8},
		{"p": Vector3(-5, 0.8, -47), "top": 1.3},
		{"p": Vector3(-11, 1.5, -55), "top": 2.0},
		{"p": Vector3(-18, 1.4, -65), "top": 2.0},
		{"p": Vector3(-18, 0.7, -84), "top": 1.4},
		{"p": Vector3(-9, 1.0, -101), "top": 1.6},
		{"p": Vector3(0, 0.6, -116), "top": 1.25},
		{"p": Vector3(15, 0.4, -136), "top": 1.0},
		{"p": Vector3(18, 0.8, -153), "top": 1.45},
		{"p": Vector3(9, 0.4, -174), "top": 1.0},
		{"p": Vector3(0, 0.6, -198), "top": 1.3},
		{"p": Vector3(0, 0.6, -224), "top": 1.3},
		{"p": Vector3(0, 0.6, -248), "top": 1.3}
	]
	for i in range(route.size() - 1):
		if i == 11:
			continue
		var a: Dictionary = route[i]
		var b: Dictionary = route[i + 1]
		var pa: Vector3 = a["p"]
		var pb: Vector3 = b["p"]
		var delta := pb - pa
		var length := Vector2(delta.x, delta.z).length()
		var yaw := atan2(delta.x, delta.z)
		var top_height := (float(a["top"]) + float(b["top"])) * 0.5
		var bridge := _add_platform(Vector3(5.2, 0.7, length + 1.8), Vector3((pa.x + pb.x) * 0.5, top_height - 0.35, (pa.z + pb.z) * 0.5), materials.ice, "RouteConnector_%02d" % i)
		bridge.rotation.y = yaw

func _create_escape_routes() -> void:
	# Side ledges are connected to the main route by collision-backed walkways.
	_add_platform(Vector3(4.0, 0.8, 10.0), Vector3(5.0, 0.45, -42.0), materials.blue, "RavineSideEscape")
	_add_route_link(Vector3(0, 0.2, -37), 0.8, Vector3(5.0, 0.45, -42.0), 0.85, 3.4, "RavineEscapeEntry")
	_add_route_link(Vector3(5.0, 0.45, -42.0), 0.85, Vector3(-5.0, 0.8, -47.0), 1.3, 3.4, "RavineEscapeExit")

	_add_platform(Vector3(4.0, 0.8, 9.0), Vector3(-25.5, 1.35, -88.0), materials.ice, "CaveNorthEscape")
	_add_route_link(Vector3(-18.0, 0.7, -84.0), 1.4, Vector3(-25.5, 1.35, -88.0), 1.75, 3.4, "CaveEscapeEntry")
	# This ledge joins the existing hidden shelf and gives a safe retreat from the cave.

	_add_platform(Vector3(4.0, 0.8, 10.0), Vector3(10.0, 0.9, -116.0), materials.blue, "LakeEastEscape")
	_add_route_link(Vector3(0.0, 0.6, -116.0), 1.25, Vector3(10.0, 0.9, -116.0), 1.3, 3.4, "LakeEscapeLink")

	_add_platform(Vector3(4.0, 0.8, 10.0), Vector3(-1.0, 1.05, -180.0), materials.ice, "TunnelWestEscape")
	_add_route_link(Vector3(9.0, 0.4, -174.0), 1.0, Vector3(-1.0, 1.05, -180.0), 1.45, 3.4, "TunnelEscapeLink")

	_add_platform(Vector3(4.0, 0.8, 8.0), Vector3(12.0, 1.25, -194.0), materials.blue, "PrisonEastEscape")
	_add_route_link(Vector3(0.0, 0.6, -198.0), 1.3, Vector3(12.0, 1.25, -194.0), 1.65, 3.4, "PrisonEscapeLink")

func _add_route_link(from_pos: Vector3, from_top: float, to_pos: Vector3, to_top: float, width: float, node_name: String) -> void:
	var delta := to_pos - from_pos
	var length := Vector2(delta.x, delta.z).length()
	var yaw := atan2(delta.x, delta.z)
	var mid_top := (from_top + to_top) * 0.5
	var link := _add_platform(Vector3(width, 0.7, length + 1.2), Vector3((from_pos.x + to_pos.x) * 0.5, mid_top - 0.35, (from_pos.z + to_pos.z) * 0.5), materials.ice, node_name)
	link.rotation.y = yaw

func _add_rock(pos: Vector3, scale_v: Vector3, material: Material, shape_type := 0) -> void:
	var mesh_instance := MeshInstance3D.new()
	if shape_type == 1:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.08
		cone.bottom_radius = 0.5
		cone.height = 1.0
		cone.radial_segments = 6
		mesh_instance.mesh = cone
	else:
		mesh_instance.mesh = SphereMesh.new()
	mesh_instance.position = pos
	mesh_instance.scale = scale_v
	mesh_instance.material_override = material
	add_child(mesh_instance)

func _create_cliff_walls() -> void:
	for i in range(16):
		var z := 5.0 - float(i) * 16.0
		var h := 15.0 + float((i * 7) % 6) * 3.5
		_add_rock(Vector3(-25.0 - float(i % 3) * 2.0, h * 0.45, z), Vector3(9, h, 12), materials.rock)
		_add_rock(Vector3(25.0 + float((i + 2) % 3) * 2.0, h * 0.5, z - 4), Vector3(10, h + 5, 13), materials.ice)
	# Solid boundaries stop the player and creatures leaving the playable corridor.
	_add_solid_boundary(Vector3(-35.5, 7.0, -125.0), Vector3(2.0, 14.0, 290.0), "WestCliffCollision")
	_add_solid_boundary(Vector3(35.5, 7.0, -125.0), Vector3(2.0, 14.0, 290.0), "EastCliffCollision")
	for i in range(24):
		var x := -20.0 + float((i * 13) % 40)
		var z := -8.0 - float(i) * 9.0
		_add_rock(Vector3(x, 2.0, z), Vector3(0.7, 2.8 + float(i % 4), 0.8), materials.blue, 1)
	for i in range(9):
		var x := -34.0 + float(i) * 8.5
		_add_rock(Vector3(x, 12.0 + float(i % 3) * 3.0, -278), Vector3(8, 26, 14), materials.deep, 1)


func _add_solid_boundary(pos: Vector3, size_v: Vector3, node_name: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size_v
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

func _create_ice_arches() -> void:
	# نمای بیرونی کوه فقط از سازندهای طبیعی یخ و سنگ تشکیل می‌شود؛
	# هیچ قوس معماری، ساختمان یا مجسمه‌ای در خط آسمان بیرونی قرار نمی‌گیرد.
	for i in range(11):
		var z := -8.0 - float(i) * 17.0
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * (13.0 + float(i % 3) * 2.0)
		var height := 4.0 + float((i * 5) % 5) * 1.4
		_add_rock(
			Vector3(x, height * 0.5, z),
			Vector3(1.2, height, 2.0),
			materials.ice,
			1
		)
		_add_rock(
			Vector3(x + side * 1.1, height * 0.72, z - 1.8),
			Vector3(1.8, 1.4, 2.4),
			materials.blue
		)

func _create_subterranean_caverns() -> void:
	# بقایای تمدن فقط درون فضاهای زیرزمینی دیده می‌شوند.
	# پوسته‌ها و تزئینات زیر صرفاً بصری‌اند و برخورد یا مانع مسیر نمی‌سازند.
	_add_cave_shell(Vector3(-8.0, 9.5, -100.0), Vector3(16.0, 10.0, 19.0))
	_add_cave_shell(Vector3(10.0, 10.0, -158.0), Vector3(17.0, 11.0, 21.0))
	_add_cave_shell(Vector3(0.0, 11.0, -222.0), Vector3(19.0, 12.0, 23.0))

	_add_cave_column(Vector3(-14.0, 4.0, -94.0), 8.0, 0.8)
	_add_cave_column(Vector3(-2.0, 3.0, -108.0), 6.0, 0.65)
	_add_cave_wall_fragment(Vector3(-15.0, 2.8, -104.0), Vector3(3.0, 5.5, 0.7), -0.12)

	_add_cave_column(Vector3(20.0, 4.0, -165.0), 8.0, 0.75)
	_add_cave_wall_fragment(Vector3(3.0, 3.0, -166.0), Vector3(3.5, 5.0, 0.65), 0.18)

	_add_cave_column(Vector3(-13.0, 4.0, -218.0), 8.0, 0.8)
	_add_cave_column(Vector3(13.0, 3.5, -229.0), 7.0, 0.7)
	_add_cave_wall_fragment(Vector3(8.0, 2.8, -214.0), Vector3(3.0, 5.0, 0.65), -0.2)
	_add_cave_effigy(Vector3(-5.0, 1.6, -231.0))

func _add_cave_shell(pos: Vector3, scale_v: Vector3) -> void:
	var shell := MeshInstance3D.new()
	shell.name = "SubterraneanIceShell"
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	shell.mesh = sphere
	shell.position = pos
	shell.scale = scale_v
	var shell_material: StandardMaterial3D = materials.cave_ice.duplicate()
	shell_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var shell_color := shell_material.albedo_color
	shell_color.a = 0.18
	shell_material.albedo_color = shell_color
	shell.material_override = shell_material
	add_child(shell)

func _add_cave_column(pos: Vector3, height: float, radius: float) -> void:
	var column := MeshInstance3D.new()
	column.name = "BrokenAncientColumn"
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.72
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 7
	column.mesh = mesh
	column.position = pos
	column.material_override = materials.ancient_stone
	column.rotation.z = 0.035
	add_child(column)

func _add_cave_wall_fragment(pos: Vector3, size_v: Vector3, yaw: float) -> void:
	var fragment := MeshInstance3D.new()
	fragment.name = "CollapsedAncientWall"
	var mesh := BoxMesh.new()
	mesh.size = size_v
	fragment.mesh = mesh
	fragment.position = pos
	fragment.rotation.y = yaw
	fragment.material_override = materials.ancient_stone
	add_child(fragment)

func _add_cave_effigy(pos: Vector3) -> void:
	var effigy := MeshInstance3D.new()
	effigy.name = "WornStoneEffigy"
	var mesh := SphereMesh.new()
	mesh.radius = 0.65
	mesh.height = 1.5
	mesh.radial_segments = 8
	mesh.rings = 5
	effigy.mesh = mesh
	effigy.position = pos
	effigy.scale = Vector3(0.8, 1.7, 0.7)
	effigy.material_override = materials.ancient_stone
	add_child(effigy)

func _create_frozen_ship() -> void:
	var ship := Node3D.new()
	ship.name = "BuriedExplorationShip"
	ship.position = Vector3(20, 1.2, -148)
	ship.rotation_degrees.y = -16
	add_child(ship)
	_add_ship_piece(ship, Vector3(8, 0.9, 2.5), Vector3(0, 0.2, 0), materials.wood)
	_add_ship_piece(ship, Vector3(6, 0.5, 2.2), Vector3(0, 0.85, 0), materials.snow)
	_add_ship_piece(ship, Vector3(0.25, 7, 0.25), Vector3(0, 4.1, 0), materials.wood)
	_add_ship_piece(ship, Vector3(3.5, 3.8, 0.15), Vector3(1.4, 3.8, 0), materials.blue)
	_add_ship_piece(ship, Vector3(2.8, 2.7, 0.15), Vector3(-1.6, 3.2, 0), materials.ice)

func _add_ship_piece(parent: Node3D, size_v: Vector3, pos: Vector3, material: Material) -> void:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_v
	m.mesh = mesh
	m.position = pos
	m.material_override = material
	parent.add_child(m)

func _create_hidden_route() -> void:
	# Side ledge with a secret cache, reachable from the cave by a narrow shelf.
	_add_platform(Vector3(3.5, 0.8, 14), Vector3(-27, 1.2, -91), materials.blue, "HiddenLedge")
	_add_platform(Vector3(5, 0.8, 5), Vector3(-30, 2.0, -101), materials.snow, "HiddenCacheShelf")
	_add_route_link(Vector3(-27, 1.2, -91), 1.6, Vector3(-30, 2.0, -101), 2.4, 2.8, "HiddenCacheBridge")
	_add_rock(Vector3(-31, 3.0, -101), Vector3(1.1, 1.8, 0.8), materials.gold)


func _create_tool_challenges() -> void:
	# Axe barrier blocks the direct route from the frozen lake to the ship.
	var barrier := StaticBody3D.new()
	barrier.name = "BreakableIceWall"
	barrier.position = Vector3(8.0, 1.8, -128.0)
	var wall_mesh := MeshInstance3D.new()
	var wall_box := BoxMesh.new()
	wall_box.size = Vector3(7.0, 3.6, 1.0)
	wall_mesh.mesh = wall_box
	wall_mesh.material_override = materials.blue
	barrier.add_child(wall_mesh)
	var wall_shape := BoxShape3D.new()
	wall_shape.size = wall_box.size
	var wall_collision := CollisionShape3D.new()
	wall_collision.shape = wall_shape
	barrier.add_child(wall_collision)
	add_child(barrier)
	breakable_barriers.append(barrier)
	# Two rope anchors span the gap between the lower tunnel and prison hall.
	_add_rope_anchor(Vector3(9.0, 1.4, -180.0), Vector3(0.0, 1.4, -195.0))

func _add_rope_anchor(from_pos: Vector3, to_pos: Vector3) -> void:
	var anchor := OmniLight3D.new()
	anchor.position = from_pos + Vector3(0, 2.0, 0)
	anchor.light_color = Color(0.15, 0.85, 1.0)
	anchor.light_energy = 1.4
	anchor.omni_range = 4.0
	add_child(anchor)
	var marker := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	marker.mesh = sphere
	marker.position = anchor.position
	marker.material_override = materials.glow
	add_child(marker)
	var cable := MeshInstance3D.new()
	var cable_mesh := CylinderMesh.new()
	cable_mesh.top_radius = 0.045
	cable_mesh.bottom_radius = 0.045
	cable_mesh.height = from_pos.distance_to(to_pos)
	cable.mesh = cable_mesh
	cable.position = (from_pos + to_pos) * 0.5 + Vector3(0, 2.0, 0)
	cable.look_at(to_pos + Vector3(0, 2.0, 0), Vector3.UP)
	cable.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	cable.material_override = materials.metal
	add_child(cable)
	rope_routes.append({"from": from_pos, "to": to_pos, "used": false})

func _objective_status() -> String:
	match stage:
		1: return "به دروازه دره شکاف‌ها برس"
		2: return "ورودی غار آبی را پیدا کن"
		3:
			if not gear.ice_axe: return "تبر یخی را از کنار دریاچه بردار"
			if not axe_barrier_broken: return "با دکمه ابزار، دیواره یخی را بشکن"
			return "به کشتی مدفون برس"
		4:
			if not gear.rope: return "طناب را در تونل پیدا کن"
			if not rope_crossing_complete: return "کنار مهارگاه طناب، ابزار را فعال کن"
			return "به دروازه زندان باستانی برس"
		_:
			if not gear.flare and not flare_used and not _final_guardians_cleared(): return "منور را در تالار زندان پیدا کن"
			if not _final_guardians_cleared(): return "نگهبانان تالار را شکست بده؛ منور فقط موقت متوقفشان می‌کند"
			return "به دروازه نهایی برس و فصل نخست را کامل کن"

func _create_hazards() -> void:
	_create_hazard(Vector3(0, 0.6, -42), Vector3(7.5, 1.4, 3.0), "CrevasseVent", 18)
	_create_hazard(Vector3(-18, 1.5, -112), Vector3(11, 1.0, 2.5), "ThinIce", 15)
	_create_hazard(Vector3(11, 1.0, -182), Vector3(7, 1.2, 3.0), "FallingIce", 20)

func _create_hazard(pos: Vector3, size_v: Vector3, hazard_name: String, damage_amount: int) -> void:
	var area := Area3D.new()
	area.name = hazard_name
	area.position = pos
	area.set_meta("damage", damage_amount)
	var shape := BoxShape3D.new()
	shape.size = size_v
	var col := CollisionShape3D.new()
	col.shape = shape
	area.add_child(col)
	area.body_entered.connect(_on_hazard_entered.bind(area))
	add_child(area)
	hazards.append(area)
	var warning := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(size_v.x, 0.08, size_v.z)
	warning.mesh = plane
	warning.position = pos + Vector3(0, 0.1, 0)
	warning.material_override = _mat(Color(0.65, 0.18, 0.12, 0.7), 0.7)
	add_child(warning)

func _on_hazard_entered(body: Node3D, area: Area3D) -> void:
	if body == player:
		player.damage(int(area.get_meta("damage", 15)))
		_show_hint("خطر! مراقب شکاف‌ها و یخ ناپایدار باش")

func _create_pickups() -> void:
	var coin_positions := [Vector3(0, 1.6, -10), Vector3(0, 1.7, -24), Vector3(-5, 2.0, -47), Vector3(-18, 2.5, -65), Vector3(-18, 1.8, -85), Vector3(-30, 3.1, -101), Vector3(0, 1.8, -116), Vector3(18, 2.1, -153), Vector3(9, 1.7, -174), Vector3(0, 2.0, -198), Vector3(0, 2.0, -224), Vector3(0, 2.0, -248)]
	for i in range(coin_positions.size()):
		_create_pickup(coin_positions[i], "coin", 1, "ICE Coin")
	_create_pickup(Vector3(-18, 2.3, -68), "relic", 1, "Ancient Relic")
	_create_pickup(Vector3(-29, 3.0, -101), "relic", 3, "Hidden Relic")
	_create_pickup(Vector3(0, 1.8, -116), "ice_axe", 0, "Ice Axe")
	_create_pickup(Vector3(9, 1.8, -178), "rope", 0, "Climbing Rope")
	_create_pickup(Vector3(0, 2.0, -202), "flare", 0, "Signal Flare")
	_create_pickup(Vector3(-18, 2.0, -84), "medkit", 0, "Medkit")

func _create_pickup(pos: Vector3, kind: String, value: int, label: String) -> void:
	var area := Area3D.new()
	area.name = "Pickup_" + kind
	area.position = pos
	area.set_meta("kind", kind)
	area.set_meta("value", value)
	area.set_meta("label", label)
	area.set_meta("pickup_id", kind + "_" + str(int(pos.x * 10)) + "_" + str(int(pos.z * 10)))
	var mesh := MeshInstance3D.new()
	if kind == "coin" or kind == "relic":
		var prism := PrismMesh.new()

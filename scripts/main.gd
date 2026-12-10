extends Node3D
const ExplorerScript = preload("res://scripts/Player.gd")
const BeastScript = preload("res://scripts/creature.gd")
const SAVE_PATH := "user://ice_game_save.cfg"
const GRAVITY_FALL_LIMIT := -28.0
const CAMPAIGN_END_Z := -275.0
var player: IceExplorer
var camera: Camera3D
var camera_yaw := 0.0
var camera_pitch := -0.16
var camera_distance := 6.8
var first_person := false
var look_finger := -1
var move_finger: int = -1
var move_touch_origin: Vector2 = Vector2.ZERO
var move_touch_radius: float = 90.0
var touch_deadzone: float = 0.12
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
var stage_names := ["یخچال بیرونی", "گذرگاه شکسته", "دره شکاف‌ها", "غار آبی", "دریاچه منجمد", "کشتی مدفون", "تونل زیرین", "شکاف طنابی", "تالار زندانیان", "محراب باستانی"]
var mission_text := "راه ورود به کوه یخ را پیدا کن"
var checkpoint_positions := [Vector3(0, 1, 9), Vector3(5.5, 1.3, -42), Vector3(-25.5, 1.75, -88), Vector3(0, 1.45, -116), Vector3(18, 1.65, -145), Vector3(18, 1.65, -160), Vector3(13.5, 1.2, -174), Vector3(7.0, 1.5, -204), Vector3(7.0, 1.5, -230), Vector3(7.0, 1.5, -248)]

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

func _physics_process(delta: float) -> void:
	if is_instance_valid(camera) and is_instance_valid(player):
		_update_camera(delta)

	if is_instance_valid(player) and player.global_position.z < CAMPAIGN_END_Z:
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
	materials.crystal = _mat(Color(0.22, 0.82, 1.0), 0.16, 0.28)
	materials.crystal.emission_enabled = true
	materials.crystal.emission = Color(0.08, 0.52, 0.9)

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
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.7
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
	mesh.material = materials.snow
	p.draw_pass_1 = mesh
	p.position = Vector3(0, 10, -125)
	add_child(p)

func _create_campaign() -> void:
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
	_create_ice_details()
	_create_final_altar()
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
	_add_platform(Vector3(4.0, 0.8, 10.0), Vector3(5.0, 0.45, -42.0), materials.blue, "RavineSideEscape")
	_add_route_link(Vector3(0, 0.2, -37), 0.8, Vector3(5.0, 0.45, -42.0), 0.85, 3.4, "RavineEscapeEntry")
	_add_route_link(Vector3(5.0, 0.45, -42.0), 0.85, Vector3(-5.0, 0.8, -47.0), 1.3, 3.4, "RavineEscapeExit")
	_add_platform(Vector3(4.0, 0.8, 9.0), Vector3(-25.5, 1.35, -88.0), materials.ice, "CaveNorthEscape")
	_add_route_link(Vector3(-18.0, 0.7, -84.0), 1.4, Vector3(-25.5, 1.35, -88.0), 1.75, 3.4, "CaveEscapeEntry")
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
	for i in range(11):
		var z := -8.0 - float(i) * 17.0
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * (13.0 + float(i % 3) * 2.0)
		var height := 4.0 + float((i * 5) % 5) * 1.4
		_add_rock(Vector3(x, height * 0.5, z), Vector3(1.2, height, 2.0), materials.ice, 1)
		_add_rock(Vector3(x + side * 1.1, height * 0.72, z - 1.8), Vector3(1.8, 1.4, 2.4), materials.blue)

func _create_subterranean_caverns() -> void:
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

func _create_ice_details() -> void:
	var light_positions := [
		Vector3(-8.0, 6.0, -88.0), Vector3(-17.0, 5.0, -103.0),
		Vector3(0.0, 7.0, -116.0), Vector3(19.0, 6.0, -158.0),
		Vector3(-7.0, 7.0, -220.0), Vector3(8.0, 7.0, -232.0)
	]
	for i in range(light_positions.size()):
		var glow_light := OmniLight3D.new()
		glow_light.name = "CavernGlow_%02d" % i
		glow_light.position = light_positions[i]
		glow_light.light_color = Color(0.24, 0.72, 1.0)
		glow_light.light_energy = 0.85
		glow_light.omni_range = 15.0
		glow_light.shadow_enabled = false
		add_child(glow_light)
	var crystal_centers := [
		Vector3(-12.0, 1.8, -91.0), Vector3(-23.0, 1.8, -97.0),
		Vector3(-5.0, 1.8, -108.0), Vector3(7.0, 1.8, -119.0),
		Vector3(11.0, 1.8, -155.0), Vector3(24.0, 1.8, -163.0),
		Vector3(-10.0, 1.8, -216.0), Vector3(12.0, 1.8, -226.0),
		Vector3(-5.0, 1.8, -239.0), Vector3(7.0, 1.8, -245.0)
	]
	for center_index in range(crystal_centers.size()):
		var center: Vector3 = crystal_centers[center_index]
		for j in range(3):
			var side := -1.0 if j % 2 == 0 else 1.0
			var offset := Vector3(side * (0.45 + float(j) * 0.24), 0.0, float(j - 1) * 0.55)
			_add_ice_crystal(center + offset, 1.2 + float((center_index + j) % 3) * 0.65)
	for i in range(18):
		var z := -82.0 - float(i) * 8.5
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * (7.5 + float(i % 3) * 1.4)
		var icicle := MeshInstance3D.new()
		icicle.name = "CeilingIcicle_%02d" % i
		var cone := CylinderMesh.new()
		cone.top_radius = 0.04
		cone.bottom_radius = 0.38 + float(i % 3) * 0.08
		cone.height = 2.2 + float(i % 4) * 0.55
		cone.radial_segments = 6
		icicle.mesh = cone
		icicle.position = Vector3(x, 12.0 + float(i % 3), z)
		icicle.rotation.x = PI
		icicle.material_override = materials.blue
		add_child(icicle)

func _add_ice_crystal(pos: Vector3, height: float) -> void:
	var crystal := MeshInstance3D.new()
	crystal.name = "GlowingIceCrystal"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.025
	mesh.bottom_radius = 0.34
	mesh.height = height
	mesh.radial_segments = 5
	crystal.mesh = mesh
	crystal.position = pos + Vector3(0.0, height * 0.5, 0.0)
	crystal.rotation.z = 0.08
	crystal.material_override = materials.crystal
	add_child(crystal)

func _create_final_altar() -> void:
	var altar := Node3D.new()
	altar.name = "AncientIceAltar"
	altar.position = Vector3(0.0, 1.35, -252.5)
	add_child(altar)
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 1.05
	base_mesh.bottom_radius = 1.35
	base_mesh.height = 1.2
	base_mesh.radial_segments = 12
	base.mesh = base_mesh
	base.position.y = 0.6
	base.material_override = materials.ancient_stone
	altar.add_child(base)
	var core := MeshInstance3D.new()
	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.04
	core_mesh.bottom_radius = 0.42
	core_mesh.height = 1.5
	core_mesh.radial_segments = 6
	core.mesh = core_mesh
	core.position.y = 1.9
	core.material_override = materials.crystal
	altar.add_child(core)
	var altar_light := OmniLight3D.new()
	altar_light.position = Vector3(0.0, 2.2, 0.0)
	altar_light.light_color = Color(0.18, 0.72, 1.0)
	altar_light.light_energy = 1.5
	altar_light.omni_range = 12.0
	altar.add_child(altar_light)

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
	_add_platform(Vector3(3.5, 0.8, 14), Vector3(-27, 1.2, -91), materials.blue, "HiddenLedge")
	_add_platform(Vector3(5, 0.8, 5), Vector3(-30, 2.0, -101), materials.snow, "HiddenCacheShelf")
	_add_route_link(Vector3(-27, 1.2, -91), 1.6, Vector3(-30, 2.0, -101), 2.4, 2.8, "HiddenCacheBridge")
	_add_rock(Vector3(-31, 3.0, -101), Vector3(1.1, 1.8, 0.8), materials.gold)

func _create_tool_challenges() -> void:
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
	cable.material_override = materials.metal
	add_child(cable)

	cable.look_at(to_pos + Vector3(0, 2.0, 0), Vector3.UP)
	cable.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	rope_routes.append({"from": from_pos, "to": to_pos, "used": false})

func _objective_status() -> String:
	match stage:
		1: return "از یخچال بیرونی عبور کن و گذرگاه شکسته را پیدا کن"
		2: return "از سکوهای شکسته عبور کن و به اردوگاه دره برس"
		3: return "ورودی غار آبی و مسیر امن میان شکاف‌ها را پیدا کن"
		4:
			if not gear.ice_axe: return "تبر یخی را در کنار دریاچه منجمد پیدا کن"
			if not axe_barrier_broken: return "با تبر، دیواره یخی مسیر کشتی را بشکن"
			return "از دروازه عبور کن و دریاچه منجمد را بررسی کن"
		5: return "از سطح دریاچه عبور کن و لاشه کشتی را بررسی کن"
		6: return "عرشه کشتی را جست‌وجو کن و ورودی تونل زیرین را بیاب"
		7:
			if not gear.rope: return "طناب صعود را در تونل پیدا کن"
			return "به مهارگاه برس و طناب را برای عبور آماده کن"
		8:
			if not rope_crossing_complete: return "با طناب از شکاف عمیق عبور کن"
			return "به تالار زندانیان نزدیک شو"
		9:
			if not gear.flare and not flare_used: return "منور را برای مقابله با نگهبانان پیدا کن"
			if not _final_guardians_cleared(): return "نگهبانان باستانی را شکست بده"
			return "دروازه محراب باستانی را پیدا کن"
		_:
			if not _final_guardians_cleared(): return "نگهبانان آخرین تالار هنوز زنده‌اند"
			return "محراب را فعال کن و راز کوه یخ را کشف کن"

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
		prism.size = Vector3(0.55, 0.8, 0.28)
		mesh.mesh = prism
		mesh.material_override = materials.gold if kind == "coin" else materials.glow
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.55, 0.45, 0.35)
		mesh.mesh = box
		mesh.material_override = materials.gold if kind == "ice_axe" else materials.wood
	area.add_child(mesh)
	var shape := SphereShape3D.new()
	shape.radius = 1.0
	var col := CollisionShape3D.new()
	col.shape = shape
	area.add_child(col)
	area.body_entered.connect(_on_pickup_entered.bind(area))
	add_child(area)
	if collected_ids.has(str(area.get_meta("pickup_id"))):
		area.queue_free()
	collectibles.append(area)

func _on_pickup_entered(body: Node3D, area: Area3D) -> void:
	if body != player or not is_instance_valid(area):
		return
	var pickup_id := str(area.get_meta("pickup_id"))
	if collected_ids.has(pickup_id):
		return
	collected_ids.append(pickup_id)
	var kind: String = area.get_meta("kind")
	var value: int = int(area.get_meta("value"))
	match kind:
		"coin":
			coins += value
			score += 100
			_show_hint("یک ICE Coin پیدا کردی؛ موجودی: " + str(coins))
		"relic":
			relics += value
			score += 300 * value
			_show_hint("یادگار باستانی پیدا شد؛ امتیاز ویژه گرفتی")
		"ice_axe":
			gear.ice_axe = true
			mission_text = "با تبر یخی دیواره ترک‌خورده را بشکن"
			score += 150
			_show_hint("تبر یخی به دست آمد؛ موانع ترک‌خورده را بشکن")
		"rope":
			gear.rope = true
			mission_text = "با طناب از شکاف عمیق عبور کن"
			score += 150
			_show_hint("طناب صعود پیدا شد؛ مسیرهای مرتفع قابل دسترسی‌اند")
		"flare":
			gear.flare = true
			mission_text = "منور را برای مقابله با نگهبانان نگه دار"
			score += 150
			_show_hint("منور پیدا شد؛ برای ترساندن جانوران نزدیک کاربرد دارد")
		"medkit":
			player.heal(35)
			_show_hint("جعبه کمک‌های اولیه؛ سلامتی بازیابی شد")
	area.queue_free()
	_update_hud()
	_save_progress()

func _create_gates() -> void:
	_create_gate(Vector3(0, 1.5, -37), 1, "Gate_01_BrokenPass")
	_create_gate(Vector3(-18, 1.5, -65), 2, "Gate_02_Ravine")
	_create_gate(Vector3(-9, 1.5, -101), 3, "Gate_03_BlueCave")
	_create_gate(Vector3(15, 1.5, -136), 4, "Gate_04_FrozenLake")
	_create_gate(Vector3(18, 1.5, -153), 5, "Gate_05_BuriedShip")
	_create_gate(Vector3(9, 1.5, -174), 6, "Gate_06_LowerTunnel")
	_create_gate(Vector3(0, 1.5, -198), 7, "Gate_07_RopeChasm")
	_create_gate(Vector3(0, 1.5, -224), 8, "Gate_08_PrisonHall")
	_create_gate(Vector3(0, 1.5, -248), 9, "Gate_09_AncientSanctum")
	_create_gate(Vector3(0, 1.5, -257), 10, "Gate_10_FinalAltar")

func _create_gate(pos: Vector3, required_stage: int, gate_name: String) -> void:
	var gate := Area3D.new()
	gate.name = gate_name
	gate.position = pos
	gate.set_meta("required_stage", required_stage)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(8, 5, 2)
	collision.shape = shape
	collision.position.y = 2.2
	gate.add_child(collision)
	gate.body_entered.connect(_on_gate_entered.bind(gate))
	add_child(gate)
	for x in [-4.0, 4.0]:
		_add_rock(pos + Vector3(x, 2.6, 0), Vector3(0.65, 5.4, 0.7), materials.deep, 1)
	_add_rock(pos + Vector3(0, 5.2, 0), Vector3(4.8, 0.65, 0.7), materials.blue)

func _on_gate_entered(body: Node3D, gate: Area3D) -> void:
	if body != player:
		return
	var required := int(gate.get_meta("required_stage"))
	if stage >= required and _gate_requirement_met(required):
		if required >= 10:
			stage = 10
			mission_text = "فصل نخست کامل شد — راز محراب باستانی را کشف کردی"
			_show_hint("تبریک! هر ده مرحله فصل نخست ICE GAME را کامل کردی")
		else:
			stage = maxi(stage, required + 1)
			player.checkpoint = checkpoint_positions[mini(stage - 1, checkpoint_positions.size() - 1)]
			player.global_position = player.checkpoint
			player.velocity = Vector3.ZERO
			mission_text = _mission_for_stage(stage)
			_assign_beast_targets()
			_show_hint("مرحله جدید باز شد: " + stage_names[stage - 1])
		_save_progress()
		_update_hud()
	else:
		_show_hint(_gate_block_reason(required))

func _gate_requirement_met(required: int) -> bool:
	if required == 4:
		return axe_barrier_broken
	if required == 7:
		return rope_crossing_complete
	if required == 10:
		return _final_guardians_cleared()
	return true

func _final_guardians_cleared() -> bool:
	for beast in enemies:
		if not is_instance_valid(beast) or beast.is_queued_for_deletion():
			continue
		if bool(beast.get_meta("is_final_guardian", false)):
			return false
	return true

func _gate_block_reason(required: int) -> String:
	if required == 4 and not axe_barrier_broken:
		return "دیواره مسیر دریاچه بسته است؛ تبر یخی را بردار و آن را بشکن"
	if required == 7 and not rope_crossing_complete:
		return "برای عبور از شکاف تونل باید طناب را در مهارگاه به کار ببری"
	if required == 10 and not _final_guardians_cleared():
		return "محراب نهایی قفل است؛ ابتدا نگهبانان باستانی را شکست بده"
	return "این گذرگاه هنوز قفل است؛ مأموریت مرحله جاری را کامل کن"

func _mission_for_stage(value: int) -> String:
	match value:
		1: return "از یخچال بیرونی عبور کن و به گذرگاه شکسته برس"
		2: return "از گذرگاه شکسته عبور کن و وارد دره شکاف‌ها شو"
		3: return "غار آبی را کاوش کن و مسیر دریاچه را پیدا کن"
		4: return "تبر یخی را پیدا کن و دیواره مسیر را بشکن"
		5: return "دریاچه منجمد را پشت سر بگذار و کشتی مدفون را بررسی کن"
		6: return "کشتی را جست‌وجو کن و وارد تونل زیرین شو"
		7: return "طناب را پیدا کن و برای عبور از شکاف آماده شو"
		8: return "از شکاف عبور کن و به تالار زندانیان برس"
		9: return "نگهبانان تالار را شکست بده و محراب را پیدا کن"
		_: return "نگهبانان نهایی را شکست بده و راز محراب را کشف کن"

func _create_beasts() -> void:
	_create_beast(Vector3(-18, 1.5, -78), 3.0)
	_create_beast(Vector3(3, 1.5, -92), 3.1)
	_create_beast(Vector3(3, 1.5, -122), 3.4)
	_create_beast(Vector3(18, 1.5, -142), 3.5)
	_create_beast(Vector3(18, 1.5, -166), 3.7)
	_create_beast(Vector3(-4, 1.5, -185), 3.9)
	_create_beast(Vector3(-4, 1.5, -215), 4.0)
	_create_beast(Vector3(4, 1.5, -230), 4.2)
	_create_beast(Vector3(-5, 1.5, -242), 4.3)
	_create_beast(Vector3(5, 1.5, -247), 4.4)

func _beast_id(pos: Vector3) -> String:
	return "beast_%d_%d_%d" % [roundi(pos.x * 10.0), roundi(pos.y * 10.0), roundi(pos.z * 10.0)]

func _create_beast(pos: Vector3, speed: float) -> void:
	var enemy_id := _beast_id(pos)
	if defeated_enemy_ids.has(enemy_id):
		return
	var beast := BeastScript.new() as IceBeast
	beast.position = pos
	beast.speed = speed
	beast.set_meta("enemy_id", enemy_id)
	beast.set_meta("is_final_guardian", pos.z < -205.0)
	var enemy_stage := 9
	if pos.z > -195.0:
		enemy_stage = 7
	if pos.z > -145.0:
		enemy_stage = 4
	if pos.z > -100.0:
		enemy_stage = 2
	beast.set_meta("required_stage", enemy_stage)
	add_child(beast)
	enemies.append(beast)

func _assign_beast_targets() -> void:
	for beast in enemies:
		if not is_instance_valid(beast) or beast.is_queued_for_deletion():
			continue
		beast.target = player
		var active := int(beast.get_meta("required_stage", 1)) <= stage
		beast.set_process(active)
		beast.set_physics_process(active)

func _create_player() -> void:
	player = ExplorerScript.new() as IceExplorer
	player.position = Vector3(0, 1, 9)
	player.checkpoint = player.position
	add_child(player)
	player.climb_attempt_failed.connect(_on_climb_attempt_failed)
	player.climbing_changed.connect(_on_climbing_changed)

func _on_climb_attempt_failed() -> void:
	_show_hint("در روبه‌رو دیوار قابل صعودی نیست یا استقامت کافی نداری")

func _on_climbing_changed(active: bool) -> void:
	_show_hint("صعود فعال شد؛ با جوی‌استیک حرکت کن" if active else "از دیوار جدا شدی")

func _create_camera() -> void:
	if not is_instance_valid(player):
		push_error("Player creation failed; camera was not created.")
		return
	camera = Camera3D.new()
	camera.name = "AdventureCamera"
	camera.current = true
	camera.fov = 72.0
	add_child(camera)
	var initial_target := player.global_position + Vector3(0, 1.45, 0)
	camera.global_position = initial_target + Vector3(0, 2.2 + camera_pitch * 3.0, camera_distance)
	camera.look_at(initial_target, Vector3.UP)

func _update_camera(delta: float) -> void:
	if not camera or not player:
		return
	var target := player.global_position + Vector3(0, 1.45, 0)
	if first_person:
		camera.global_position = camera.global_position.lerp(target + Vector3(0, 0.22, 0), minf(delta * 12.0, 1.0))
		camera.rotation = Vector3(camera_pitch, camera_yaw, 0)
	else:
		var horizontal := Vector3(sin(camera_yaw), 0, cos(camera_yaw)) * camera_distance
		var desired := target + horizontal + Vector3(0, 2.2 + camera_pitch * 3.0, 0)
		var query := PhysicsRayQueryParameters3D.create(target, desired)
		query.exclude = [player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			desired = hit.position + hit.normal * 0.25
		camera.global_position = camera.global_position.lerp(desired, minf(delta * 9.0, 1.0))
		camera.look_at(target, Vector3.UP)



func _create_interface() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 5
	add_child(hud_layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	panel.custom_minimum_size = Vector2(250, 104)
	hud_layer.add_child(panel)

	var col := VBoxContainer.new()
	panel.add_child(col)

	score_label = _label("ICE GAME", 19, Color(0.04, 0.14, 0.22))
	col.add_child(score_label)

	mission_label = _label("ماموریت", 14, Color(0.04, 0.14, 0.22))
	col.add_child(mission_label)

	objective_label = _label("هدف: مسیر را پیدا کن", 13, Color(0.04, 0.14, 0.22))
	col.add_child(objective_label)

	health_label = _label("سلامتی: 100", 14, Color(0.04, 0.14, 0.22))
	col.add_child(health_label)

	stamina_bar = ProgressBar.new()
	stamina_bar.custom_minimum_size = Vector2(210, 12)
	stamina_bar.max_value = 100
	stamina_bar.value = 100
	col.add_child(stamina_bar)

	hint_label = _label("", 17, Color(0.94, 0.98, 1.0))
	hint_label.anchor_left = 0.18
	hint_label.anchor_right = 0.82
	hint_label.anchor_top = 0.12
	hint_label.anchor_bottom = 0.12
	hint_label.offset_bottom = 60
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_layer.add_child(hint_label)

	var controls := CanvasLayer.new()
	controls.layer = 8
	add_child(controls)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	controls.add_child(root)

	# دکمه‌های سمت چپ صفحه
	_add_button(root, "پرش", Vector2(112, -230), Vector2(70, 70), false, "jump")
	_add_button(root, "دویدن", Vector2(38, -170), Vector2(64, 64), false, "sprint")
	_add_button(root, "نما", Vector2(192, -170), Vector2(64, 64), false, "view")
	_add_button(root, "ابزار", Vector2(38, -96), Vector2(64, 64), false, "tool")
	_add_button(root, "حمله", Vector2(192, -96), Vector2(64, 64), false, "attack")
	_add_button(root, "صعود", Vector2(112, -76), Vector2(64, 64), false, "climb")



func _label(value: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _add_button(parent: Control, caption: String, offset_pos: Vector2, size_v: Vector2, right_side: bool, action: String) -> void:
	var viewport_size := parent.get_viewport_rect().size

	var button := TouchScreenButton.new()
	button.name = "Touch_" + action

	var radius := minf(size_v.x, size_v.y) * 0.5

	var circle := CircleShape2D.new()
	circle.radius = radius
	button.shape = circle

	button.texture_normal = _make_button_texture(
		int(size_v.x),
		Color(0.25, 0.65, 0.85, 0.72)
	)
	button.texture_pressed = _make_button_texture(
		int(size_v.x),
		Color(0.08, 0.35, 0.55, 0.95)
	)

	var button_x := offset_pos.x
	if right_side:
		button_x += viewport_size.x

	button.position = Vector2(
		button_x + size_v.x * 0.5,
		viewport_size.y + offset_pos.y + size_v.y * 0.5
	)

	button.pressed.connect(_button_down.bind(action))
	button.released.connect(_button_up.bind(action))

	parent.add_child(button)

	var caption_label := Label.new()
	caption_label.text = caption
	caption_label.position = Vector2(-size_v.x * 0.5, -size_v.y * 0.5)
	caption_label.size = size_v
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption_label.add_theme_color_override("font_color", Color.WHITE)
	caption_label.add_theme_font_size_override("font_size", 15)
	caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(caption_label)


func _make_button_texture(texture_size: int, color: Color) -> ImageTexture:
	var image := Image.create(
		texture_size,
		texture_size,
		false,
		Image.FORMAT_RGBA8
	)

	var center := Vector2(texture_size * 0.5, texture_size * 0.5)
	var radius := texture_size * 0.5 - 1.0

	for y in range(texture_size):
		for x in range(texture_size):
			var distance := Vector2(x, y).distance_to(center)
			var alpha := clampf(radius + 0.5 - distance, 0.0, 1.0)
			image.set_pixel(
				x,
				y,
				Color(color.r, color.g, color.b, color.a * alpha)
			)

	return ImageTexture.create_from_image(image)


func _button_down(action: String) -> void:
	if not is_instance_valid(player):
		return
	match action:
		"jump": player.request_jump()
		"sprint": player.sprinting = true
		"view":
			first_person = not first_person
			_show_hint("نمای اول‌شخص" if first_person else "نمای سوم‌شخص")
		"tool": _use_equipped_tool()
		"attack": _attack_nearby_beast()
		"climb": player.request_climb_toggle()

func _button_up(action: String) -> void:
	if action == "sprint" and player:
		player.sprinting = false

func _use_equipped_tool() -> void:
	if not is_instance_valid(player):
		return
	if gear.ice_axe:
		for barrier in breakable_barriers:
			if is_instance_valid(barrier) and player.global_position.distance_to(barrier.global_position) <= 3.8:
				barrier.queue_free()
				axe_barrier_broken = true
				score += 250
				mission_text = "دیواره شکسته شد؛ مسیر کشتی مدفون باز است"
				_show_hint("با تبر یخی دیواره را شکستی؛ مسیر باز شد")
				_update_hud()
				_save_progress()
				return
	if gear.rope:
		for route in rope_routes:
			var from_pos: Vector3 = route["from"]
			var to_pos: Vector3 = route["to"]
			if not bool(route["used"]) and player.global_position.distance_to(from_pos) <= 4.0:
				var route_index := rope_routes.find(route)
				rope_routes[route_index]["used"] = true
				player.set_movement_locked(true)
				player.climb_toggle_requested = false
				player.velocity = Vector3.ZERO
				player.set_physics_process(false)
				var tween := create_tween()
				var swing_mid := (from_pos + to_pos) * 0.5 + Vector3(0.0, 2.8, 0.0)
				tween.tween_property(player, "global_position", swing_mid, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				tween.tween_property(player, "global_position", to_pos, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
				tween.finished.connect(_on_rope_route_finished)
				_show_hint("طناب محکم شد؛ در حال عبور از شکاف...")
				return
	if gear.flare:
		var affected := 0
		for beast in enemies:
			if is_instance_valid(beast) and beast.global_position.distance_to(player.global_position) < 13.0:
				beast.stun(5.0)
				affected += 1
		if affected > 0:
			gear.flare = false
			flare_used = true
			_show_hint("منور هیولاهای نزدیک را برای چند ثانیه متوقف کرد؛ حالا حمله کن")
			_update_hud()
			_save_progress()
		else:
			_show_hint("منور آماده است؛ نزدیک شدن جانوران صبر کن")
	else:
		_show_hint("ابزار مناسب در دسترس نیست یا به محل استفاده نزدیک نشده‌ای")

func _on_rope_route_finished() -> void:
	if is_instance_valid(player):
		player.set_movement_locked(false)
		player.climb_toggle_requested = false
		player.set_physics_process(true)
		player.velocity = Vector3.ZERO
		if not rope_routes.is_empty():
			player.checkpoint = rope_routes[0]["to"]
	rope_crossing_complete = true
	for i in range(rope_routes.size()):
		rope_routes[i]["used"] = true
	mission_text = "از شکاف عبور کردی؛ به زندان باستانی برو"
	_show_hint("عبور با طناب موفق بود؛ مسیر ادامه باز شد")
	_update_hud()
	_save_progress()

func _attack_nearby_beast() -> void:
	if attack_cooldown > 0.0 or not is_instance_valid(player):
		return
	var nearest: IceBeast = null
	var nearest_distance := 2.9
	for beast in enemies:
		if is_instance_valid(beast):
			var d := player.global_position.distance_to(beast.global_position)
			if d < nearest_distance:
				nearest = beast
				nearest_distance = d
	if nearest == null:
		_show_hint("هیچ موجودی در محدوده حمله نیست")
		return
	var defeated := nearest.hit()
	attack_cooldown = 0.65
	if defeated:
		var enemy_id := str(nearest.get_meta("enemy_id", ""))
		if not enemy_id.is_empty() and not defeated_enemy_ids.has(enemy_id):
			defeated_enemy_ids.append(enemy_id)
		nearest.queue_free()
		enemies.erase(nearest)
		score += 200
		_show_hint("هیولا شکست خورد؛ امتیاز مبارزه دریافت شد")
	else:
		_show_hint("ضربه وارد شد؛ برای شکست هیولا ادامه بده")
	_update_hud()
	_save_progress()

func _on_joystick_changed(value: Vector2) -> void:
	if player:
		player.set_move_input(value)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_V:
			first_person = not first_person
		elif event.keycode == KEY_SPACE and is_instance_valid(player):
			player.request_jump()
		elif event.keycode == KEY_SHIFT and is_instance_valid(player):
			player.sprinting = true
		elif event.keycode == KEY_F:
			_attack_nearby_beast()
		elif event.keycode == KEY_C and is_instance_valid(player):
			player.request_climb_toggle()
		elif event.keycode == KEY_E:
			_use_equipped_tool()
	elif event is InputEventKey and not event.pressed and event.keycode == KEY_SHIFT:
		if is_instance_valid(player):
			player.sprinting = false
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_yaw -= event.relative.x * 0.003
		camera_pitch = clampf(camera_pitch - event.relative.y * 0.002, -0.65, 0.45)
		if is_instance_valid(player):
			player.yaw = camera_yaw

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			# انگشت اول: حرکت بازیکن
			if move_finger == -1:
				move_finger = event.index
				move_touch_origin = event.position

				if is_instance_valid(player):
					player.set_move_input(Vector2.ZERO)

			# انگشت دوم در سمت راست: دوربین
			elif look_finger == -1:
				var screen_width := get_viewport().get_visible_rect().size.x

				if event.position.x > screen_width * 0.42:
					look_finger = event.index
					last_look = event.position

		else:
			# رها شدن انگشت حرکت
			if event.index == move_finger:
				move_finger = -1

				if is_instance_valid(player):
					player.set_move_input(Vector2.ZERO)

			# رها شدن انگشت دوربین
			elif event.index == look_finger:
				look_finger = -1

	elif event is InputEventScreenDrag:
		# حرکت بازیکن
		if event.index == move_finger:
			var drag: Vector2 = event.position - move_touch_origin
			var movement := Vector2(drag.x, -drag.y) / move_touch_radius

			if movement.length() < touch_deadzone:
				movement = Vector2.ZERO
			else:
				movement = movement.limit_length(1.0)

			if is_instance_valid(player):
				player.set_move_input(movement)

		# چرخش دوربین
		elif event.index == look_finger:
			var delta_pos: Vector2 = event.position - last_look

			camera_yaw -= delta_pos.x * 0.004
			camera_pitch = clampf(
				camera_pitch - delta_pos.y * 0.003,
				-0.65,
				0.45
			)

			if is_instance_valid(player):
				player.yaw = camera_yaw

			last_look = event.position

	elif event is InputEventKey and not event.echo:
		var v := Vector2.ZERO

		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			v.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			v.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			v.y += 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			v.y -= 1.0

		if move_finger == -1 and is_instance_valid(player):
			player.set_move_input(v.normalized())


func _update_hud() -> void:
	if score_label:
		score_label.text = "ICE GAME   |   امتیاز: %d   |   کوین: %d   |   یادگار: %d" % [score, coins, relics]
	if mission_label:
		mission_label.text = "مرحله %d از ۱۰: %s" % [stage, mission_text]
	if objective_label:
		objective_label.text = _objective_status()
	if health_label and player:
		health_label.text = "سلامتی: %d%%   |   تجهیزات: %s" % [player.health, _gear_summary()]
	if stamina_bar and player:
		stamina_bar.value = player.stamina

func _gear_summary() -> String:
	var names: Array[String] = []
	if gear.ice_axe: names.append("تبر")
	if gear.rope: names.append("طناب")
	if gear.flare: names.append("منور")
	if names.is_empty():
		return "ندارد"
	var result := names[0]
	for i in range(1, names.size()):
		result += "، " + names[i]
	return result

func _show_hint(message: String) -> void:
	if hint_label:
		hint_label.text = message
		hint_time = 4.5

func _save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "save_version", 2)
	cfg.set_value("progress", "stage", stage)
	cfg.set_value("progress", "score", score)
	cfg.set_value("progress", "coins", coins)
	cfg.set_value("progress", "relics", relics)
	cfg.set_value("progress", "collected_ids", collected_ids)
	cfg.set_value("progress", "defeated_enemy_ids", defeated_enemy_ids)
	if is_instance_valid(player):
		cfg.set_value("progress", "checkpoint", player.checkpoint)
	cfg.set_value("progress", "axe_barrier_broken", axe_barrier_broken)
	cfg.set_value("progress", "rope_crossing_complete", rope_crossing_complete)
	cfg.set_value("progress", "flare_used", flare_used)
	cfg.set_value("gear", "ice_axe", gear.ice_axe)
	cfg.set_value("gear", "rope", gear.rope)
	cfg.set_value("gear", "flare", gear.flare)
	cfg.save(SAVE_PATH)

func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var save_version := int(cfg.get_value("progress", "save_version", 1))
	var stored_stage := clampi(int(cfg.get_value("progress", "stage", 1)), 1, 10)
	if save_version < 2:
		var legacy_stage_map := [1, 3, 5, 8, 9]
		var legacy_stage := clampi(stored_stage, 1, 5)
		stage = legacy_stage_map[legacy_stage - 1]
	else:
		stage = stored_stage
	score = int(cfg.get_value("progress", "score", 0))
	coins = int(cfg.get_value("progress", "coins", 0))
	relics = int(cfg.get_value("progress", "relics", 0))
	collected_ids.assign(cfg.get_value("progress", "collected_ids", []))
	defeated_enemy_ids.assign(cfg.get_value("progress", "defeated_enemy_ids", []))
	axe_barrier_broken = bool(cfg.get_value("progress", "axe_barrier_broken", false))
	rope_crossing_complete = bool(cfg.get_value("progress", "rope_crossing_complete", false))
	flare_used = bool(cfg.get_value("progress", "flare_used", false))
	gear.ice_axe = bool(cfg.get_value("gear", "ice_axe", false))
	gear.rope = bool(cfg.get_value("gear", "rope", false))
	gear.flare = bool(cfg.get_value("gear", "flare", false))
	mission_text = _mission_for_stage(stage)
	var fallback_checkpoint: Vector3 = checkpoint_positions[stage - 1]
	var saved_checkpoint: Variant = cfg.get_value("progress", "checkpoint", fallback_checkpoint)
	if save_version >= 2 and saved_checkpoint is Vector3:
		player.checkpoint = saved_checkpoint
	else:
		player.checkpoint = fallback_checkpoint
	if rope_crossing_complete and not cfg.has_section_key("progress", "checkpoint") and not rope_routes.is_empty():
		player.checkpoint = rope_routes[0]["to"]
	player.global_position = player.checkpoint
	for beast in enemies:
		if is_instance_valid(beast) and defeated_enemy_ids.has(str(beast.get_meta("enemy_id", ""))):
			beast.queue_free()
	if rope_crossing_complete:
		for i in range(rope_routes.size()):
			rope_routes[i]["used"] = true
	_assign_beast_targets()
	for item in collectibles:
		if is_instance_valid(item) and collected_ids.has(str(item.get_meta("pickup_id", ""))):
			item.queue_free()
	if axe_barrier_broken:
		for barrier in breakable_barriers:
			if is_instance_valid(barrier):
				barrier.queue_free()

class TouchStick extends Control:
	signal changed(value: Vector2)
	var value := Vector2.ZERO
	var finger := -1
	var active := false
	var radius := 62.0

	func _ready() -> void:
		custom_minimum_size = Vector2(156, 156)
		mouse_filter = Control.MOUSE_FILTER_STOP
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed and not active:
				active = true
				finger = event.index
				_update_stick(event.position)
			elif not event.pressed and event.index == finger:
				active = false
				finger = -1
				value = Vector2.ZERO
				changed.emit(value)
				queue_redraw()
		elif event is InputEventScreenDrag and active and event.index == finger:
			_update_stick(event.position)

	func _update_stick(screen_pos: Vector2) -> void:
		var local_pos := get_global_transform_with_canvas().affine_inverse() * screen_pos
		var delta := local_pos - size * 0.5
		value = Vector2(delta.x, -delta.y).limit_length(radius) / radius
		changed.emit(value)
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		draw_circle(center, radius, Color(0.72, 0.9, 1.0, 0.16))
		draw_arc(center, radius, 0, TAU, 64, Color(0.78, 0.94, 1.0, 0.65), 3.0)
		draw_circle(center + Vector2(value.x, -value.y) * radius * 0.72, 25, Color(0.82, 0.95, 1.0, 0.58))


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

var gear := {
    "ice_axe": false,
    "rope": false,
    "flare": false
}

var stage_gate: Area3D
var hint_time := 0.0
var gate_unlocked := false
var attack_cooldown := 0.0
var hud_refresh_timer := 0.0

var enemies: Array[IceBeast] = []
var collectibles: Array[Node3D] = []
var breakable_barriers: Array[StaticBody3D] = []
var rope_routes: Array[Dictionary] = []
var collected_ids: Array[String] = []
var hazards: Array[Area3D] = []

var axe_barrier_broken := false
var rope_crossing_complete := false
var flare_used := false

var materials := {}

var stage_names := [
    "یخچال بیرونی",
    "دره شکاف‌ها",
    "غار آبی",
    "کشتی مدفون",
    "تالار زندانیان"
]

var mission_text := "راه ورود به کوه یخ را پیدا کن"

var checkpoint_positions := [
    Vector3(0, 1, 9),
    Vector3(-18, 1, -65),
    Vector3(0, 1, -116),
    Vector3(18, 1, -153),
    Vector3(0, 1, -198)
]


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
    if not is_instance_valid(player):
        return

    hint_time = maxf(0.0, hint_time - delta)

    if hint_time <= 0.0 and is_instance_valid(hint_label):
        hint_label.text = ""

    for item in collectibles:
        if is_instance_valid(item):
            item.rotate_y(delta)

    if player.global_position.y < GRAVITY_FALL_LIMIT:
        player.respawn()
        _show_hint("از آخرین اردوگاه امن دوباره شروع کردی")

    attack_cooldown = maxf(0.0, attack_cooldown - delta)

    hud_refresh_timer -= delta
    if hud_refresh_timer <= 0.0:
        hud_refresh_timer = 0.15
        _update_hud()


func _physics_process(delta: float) -> void:
    if is_instance_valid(camera) and is_instance_valid(player):
        _update_camera(delta)

    if is_instance_valid(player) and player.global_position.z < -255.0:
        player.respawn()
        _show_hint("از آخرین اردوگاه امن دوباره شروع کردی")


# ---------------------------------------------------------
# MATERIALS
# ---------------------------------------------------------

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
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    material.metallic = metallic
    return material


# ---------------------------------------------------------
# ENVIRONMENT
# ---------------------------------------------------------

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
    var particles := GPUParticles3D.new()
    particles.name = "Snowfall"
    particles.amount = 500
    particles.lifetime = 8.0
    particles.emitting = true
    particles.visibility_aabb = AABB(
        Vector3(-45, -5, -270),
        Vector3(90, 38, 310)
    )

    var process_material := ParticleProcessMaterial.new()
    process_material.direction = Vector3(0.08, -1.0, 0.04)
    process_material.initial_velocity_min = 0.7
    process_material.initial_velocity_max = 1.9
    process_material.gravity = Vector3(0, -0.12, 0)
    process_material.scale_min = 0.025
    process_material.scale_max = 0.065
    process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
    process_material.emission_box_extents = Vector3(42, 18, 145)

    particles.process_material = process_material

    var mesh := SphereMesh.new()
    mesh.radius = 0.025
    mesh.height = 0.05

    var draw := MeshInstance3D.new()
    draw.mesh = mesh
    draw.material_override = materials.snow

    particles.draw_pass_1 = draw
    particles.position = Vector3(0, 10, -125)
    add_child(particles)


# ---------------------------------------------------------
# CAMPAIGN AND WORLD
# ---------------------------------------------------------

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
        var direction := pb - pa

        var length := Vector2(direction.x, direction.z).length()
        var yaw := atan2(direction.x, direction.z)
        var top_height := (float(a["top"]) + float(b["top"])) * 0.5

        var bridge := _add_platform(
            Vector3(5.2, 0.7, length + 1.8),
            Vector3(
                (pa.x + pb.x) * 0.5,
                top_height - 0.35,
                (pa.z + pb.z) * 0.5
            ),
            materials.ice,
            "RouteConnector_%02d" % i
        )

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
    var direction := to_pos - from_pos
    var length := Vector2(direction.x, direction.z).length()
    var yaw := atan2(direction.x, direction.z)
    var mid_top := (from_top + to_top) * 0.5

    var link := _add_platform(
        Vector3(width, 0.7, length + 1.2),
        Vector3(
            (from_pos.x + to_pos.x) * 0.5,
            mid_top - 0.35,
            (from_pos.z + to_pos.z) * 0.5
        ),
        materials.ice,
        node_name
    )

    link.rotation.y = yaw


# ---------------------------------------------------------
# MOUNTAINS AND CAVES
# ---------------------------------------------------------

func _add_rock(pos: Vector3, scale_v: Vector3, material: Material, shape_type := 0) -> void:
    var instance := MeshInstance3D.new()

    if shape_type == 1:
        var cone := CylinderMesh.new()
        cone.top_radius = 0.08
        cone.bottom_radius = 0.5
        cone.height = 1.0
        cone.radial_segments = 6
        instance.mesh = cone
    else:
        instance.mesh = SphereMesh.new()

    instance.position = pos
    instance.scale = scale_v
    instance.material_override = material
    add_child(instance)


func _create_cliff_walls() -> void:
    for i in range(16):
        var z := 5.0 - float(i) * 16.0
        var height := 15.0 + float((i * 7) % 6) * 3.5

        _add_rock(
            Vector3(-25.0 - float(i % 3) * 2.0, height * 0.45, z),
            Vector3(9, height, 12),
            materials.rock
        )

        _add_rock(
            Vector3(25.0 + float((i + 2) % 3) * 2.0, height * 0.5, z - 4),
            Vector3(10, height + 5, 13),
            materials.ice
        )

    _add_solid_boundary(Vector3(-35.5, 7.0, -125.0), Vector3(2.0, 14.0, 290.0), "WestCliffCollision")
    _add_solid_boundary(Vector3(35.5, 7.0, -125.0), Vector3(2.0, 14.0, 290.0), "EastCliffCollision")

    for i in range(24):
        var x := -20.0 + float((i * 13) % 40)
        var z := -8.0 - float(i) * 9.0
        _add_rock(
            Vector3(x, 2.0, z),
            Vector3(0.7, 2.8 + float(i % 4), 0.8),
            materials.blue,
            1
        )

    for i in range(9):
        var x := -34.0 + float(i) * 8.5
        _add_rock(
            Vector3(x, 12.0 + float(i % 3) * 3.0, -278),
            Vector3(8, 26, 14),
            materials.deep,
            1
        )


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
    # پوسته‌های کروی بسته حذف شده‌اند تا سطح داخلی آن‌ها دوربین را نپوشاند.
    # فرم‌های جدید فقط قطعات پراکنده و بازِ طبیعی غار هستند.

    _add_rock(Vector3(-16.0, 8.0, -95.0), Vector3(5.0, 1.4, 8.0), materials.cave_ice)
    _add_rock(Vector3(-5.0, 10.0, -108.0), Vector3(7.0, 1.2, 5.0), materials.cave_ice)
    _add_rock(Vector3(2.0, 8.0, -119.0), Vector3(5.0, 1.1, 7.0), materials.cave_ice)

    _add_rock(Vector3(14.0, 9.0, -160.0), Vector3(7.0, 1.3, 5.0), materials.cave_ice)
    _add_rock(Vector3(23.0, 7.0, -170.0), Vector3(4.0, 1.1, 7.0), materials.cave_ice)

    _add_rock(Vector3(-10.0, 9.0, -218.0), Vector3(7.0, 1.2, 5.0), materials.cave_ice)
    _add_rock(Vector3(10.0, 10.0, -230.0), Vector3(6.0, 1.2, 6.0), materials.cave_ice)

    _add_cave_column(Vector3(-14.0, 4.0, -94.0), 8.0, 0.8)
    _add_cave_column(Vector3(-2.0, 3.0, -108.0), 6.0, 0.65)
    _add_cave_wall_fragment(Vector3(-15.0, 2.8, -104.0), Vector3(3.0, 5.5, 0.7), -0.12)

    _add_cave_column(Vector3(20.0, 4.0, -165.0), 8.0, 0.75)
    _add_cave_wall_fragment(Vector3(3.0, 3.0, -166.0), Vector3(3.5, 5.0, 0.65), 0.18)

    _add_cave_column(Vector3(-13.0, 4.0, -218.0), 8.0, 0.8)
    _add_cave_column(Vector3(13.0, 3.5, -229.0), 7.0, 0.7)
    _add_cave_wall_fragment(Vector3(8.0, 2.8, -214.0), Vector3(3.0, 5.0, 0.65), -0.2)

    _add_cave_effigy(Vector3(-5.0, 1.6, -231.0))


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


# ---------------------------------------------------------
# SHIP AND SECRET ROUTE
# ---------------------------------------------------------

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
    var instance := MeshInstance3D.new()
    var mesh := BoxMesh.new()

    mesh.size = size_v
    instance.mesh = mesh
    instance.position = pos
    instance.material_override = material

    parent.add_child(instance)


func _create_hidden_route() -> void:
    _add_platform(Vector3(3.5, 0.8, 14), Vector3(-27, 1.2, -91), materials.blue, "HiddenLedge")
    _add_platform(Vector3(5, 0.8, 5), Vector3(-30, 2.0, -101), materials.snow, "HiddenCacheShelf")

    _add_route_link(
        Vector3(-27, 1.2, -91),
        1.6,
        Vector3(-30, 2.0, -101),
        2.4,
        2.8,
        "HiddenCacheBridge"
    )

    _add_rock(Vector3(-31, 3.0, -101), Vector3(1.1, 1.8, 0.8), materials.gold)


# ---------------------------------------------------------
# TOOLS AND ROPE
# ---------------------------------------------------------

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

    _add_rope_anchor(
        Vector3(9.0, 1.4, -180.0),
        Vector3(0.0, 1.4, -195.0)
    )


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

    rope_routes.append({
        "from": from_pos,
        "to": to_pos,
        "used": false
    })


func _use_equipped_tool() -> void:
    if not is_instance_valid(player):
        return

    if gear.ice_axe:
        for barrier in breakable_barriers:
            if is_instance_valid(barrier):
                if player.global_position.distance_to(barrier.global_position) <= 3.8:
                    barrier.queue_free()
                    axe_barrier_broken = true
                    score += 250
                    mission_text = "دیواره شکسته شد؛ مسیر کشتی مدفون باز است"
                    _show_hint("با تبر یخی دیواره را شکستی؛ مسیر باز شد")
                    _update_hud()
                    _save_progress()
                    return

    if gear.rope:
        for i in range(rope_routes.size()):
            var route: Dictionary = rope_routes[i]
            var from_pos: Vector3 = route["from"]
            var to_pos: Vector3 = route["to"]

            if not bool(route["used"]) and player.global_position.distance_to(from_pos) <= 4.0:
                rope_routes[i]["used"] = true

                player.velocity = Vector3.ZERO
                player.set_physics_process(false)

                var tween := create_tween()
                var swing_mid := (from_pos + to_pos) * 0.5 + Vector3(0.0, 2.8, 0.0)

                tween.tween_property(
                    player,
                    "global_position",
                    swing_mid,
                    0.65
                ).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

                tween.tween_property(
                    player,
                    "global_position",
                    to_pos,
                    0.75
                ).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

                tween.finished.connect(_on_rope_route_finished)

                _show_hint("طناب محکم شد؛ در حال عبور از شکاف...")
                return

    if gear.flare:
        var affected := 0

        for beast in enemies:
            if is_instance_valid(beast):
                if beast.global_position.distance_to(player.global_position) < 13.0:
                    beast.stun(5.0)
                    affected += 1

        if affected > 0:
            gear.flare = false
            flare_used = true
            _show_hint("منور هیولاهای نزدیک را موقتاً متوقف کرد؛ حالا حمله کن")
            _update_hud()
            _save_progress()
        else:
            _show_hint("منور آماده است؛ منتظر نزدیک شدن جانوران باش")
        return

    _show_hint("ابزار مناسب در دسترس نیست یا به محل استفاده نزدیک نشده‌ای")


func _on_rope_route_finished() -> void:
    if is_instance_valid(player):
        player.set_physics_process(true)
        player.velocity = Vector3.ZERO

    rope_crossing_complete = true
    mission_text = "از شکاف عبور کردی؛ به زندان باستانی برو"

    _show_hint("عبور با طناب موفق بود؛ مسیر ادامه باز شد")
    _update_hud()
    _save_progress()


# ---------------------------------------------------------
# HAZARDS
# ---------------------------------------------------------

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

    var collision := CollisionShape3D.new()
    collision.shape = shape
    area.add_child(collision)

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
    if body == player and is_instance_valid(player):
        player.damage(int(area.get_meta("damage", 15)))
        _show_hint("خطر! مراقب شکاف‌ها و یخ ناپایدار باش")


# ---------------------------------------------------------
# PICKUPS
# ---------------------------------------------------------

func _create_pickups() -> void:
    var coin_positions := [
        Vector3(0, 1.6, -10),
        Vector3(0, 1.7, -24),
        Vector3(-5, 2.0, -47),
        Vector3(-18, 2.5, -65),
        Vector3(-18, 1.8, -85),
        Vector3(-30, 3.1, -101),
        Vector3(0, 1.8, -116),
        Vector3(18, 2.1, -153),
        Vector3(9, 1.7, -174),
        Vector3(0, 2.0, -198),
        Vector3(0, 2.0, -224),
        Vector3(0, 2.0, -248)
    ]

    for pos in coin_positions:
        _create_pickup(pos, "coin", 1, "ICE Coin")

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

    var pickup_id := kind + "_" + str(int(pos.x * 10)) + "_" + str(int(pos.z * 10))
    area.set_meta("pickup_id", pickup_id)

    if collected_ids.has(pickup_id):
        area.free()
        return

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

    var collision := CollisionShape3D.new()
    collision.shape = shape
    area.add_child(collision)

    area.body_entered.connect(_on_pickup_entered.bind(area))

    add_child(area)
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
            mission_text = "منور را برای دور کردن هیولاها نگه دار"
            score += 150
            _show_hint("منور پیدا شد؛ برای متوقف کردن جانوران نزدیک کاربرد دارد")

        "medkit":
            player.heal(35)
            _show_hint("جعبه کمک‌های اولیه؛ سلامتی بازیابی شد")

    area.queue_free()
    _update_hud()
    _save_progress()


# ---------------------------------------------------------
# GATES AND MISSIONS
# ---------------------------------------------------------

func _create_gates() -> void:
    _create_gate(Vector3(0, 1.5, -70), 1, "RavineGate")
    _create_gate(Vector3(-18, 1.5, -120), 2, "CaveGate")
    _create_gate(Vector3(18, 1.5, -162), 3, "ShipGate")
    _create_gate(Vector3(0, 1.5, -210), 4, "PrisonGate")
    _create_gate(Vector3(0, 1.5, -252), 5, "FinalGate")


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
        _add_rock(
            pos + Vector3(x, 2.6, 0),
            Vector3(0.65, 5.4, 0.7),
            materials.deep,
            1
        )

    _add_rock(
        pos + Vector3(0, 5.2, 0),
        Vector3(4.8, 0.65, 0.7),
        materials.blue
    )


func _on_gate_entered(body: Node3D, gate: Area3D) -> void:
    if body != player:
        return

    var required := int(gate.get_meta("required_stage"))

    if stage >= required and _gate_requirement_met(required):
        if required >= 5:
            _show_hint("دروازه نهایی باز شد؛ فصل نخست ماجراجویی کامل شد!")
            mission_text = "فصل اول کامل شد — به تالار مرکزی رسیدی"
            stage = 5
        else:
            stage = maxi(stage, required + 1)

            player.checkpoint = checkpoint_positions[
                mini(stage - 1, checkpoint_positions.size() - 1)
            ]

            player.global_position = player.checkpoint
            player.velocity = Vector3.ZERO

            mission_text = _mission_for_stage(stage)
            _show_hint("منطقه جدید باز شد: " + stage_names[stage - 1])
            _save_progress()

        _update_hud()
    else:
        _show_hint(_gate_block_reason(required))


func _gate_requirement_met(required: int) -> bool:
    if required == 3:
        return axe_barrier_broken

    if required == 4:
        return rope_crossing_complete

    if required == 5:
        return _final_guardians_cleared()

    return true


func _final_guardians_cleared() -> bool:
    for beast in enemies:
        if is_instance_valid(beast) and beast.global_position.z < -205.0:
            return false

    return true


func _gate_block_reason(required: int) -> String:
    if required == 3 and not axe_barrier_broken:
        return "مسیر کشتی با دیواره یخی بسته است؛ تبر را پیدا کن و دیواره را بشکن"

    if required == 4 and not rope_crossing_complete:
        return "برای عبور از شکاف تونل باید از طناب استفاده کنی"

    if required == 5 and not _final_guardians_cleared():
        return "دروازه نهایی بسته است؛ نگهبانان تالار هنوز زنده‌اند"

    return "این گذرگاه هنوز قفل است؛ ابتدا مأموریت منطقه را کامل کن"


func _mission_for_stage(value: int) -> String:
    match value:
        1:
            return "از یخچال بیرونی عبور کن و به دره شکاف‌ها برس"
        2:
            return "دره را پشت سر بگذار و ورودی غار آبی را پیدا کن"
        3:
            return "از غار عبور کن و کشتی مدفون را بررسی کن"
        4:
            return "از تونل پایین برو و زندان باستانی را پیدا کن"
        _:
            return "به تالار نهایی برس و راز کوه یخ را کشف کن"


func _objective_status() -> String:
    match stage:
        1:
            return "به دروازه دره شکاف‌ها برس"

        2:
            return "ورودی غار آبی را پیدا کن"

        3:
            if not gear.ice_axe:
                return "تبر یخی را از کنار دریاچه بردار"
            if not axe_barrier_broken:
                return "با دکمه ابزار، دیواره یخی را بشکن"
            return "به کشتی مدفون برس"

        4:
            if not gear.rope:
                return "طناب را در تونل پیدا کن"
            if not rope_crossing_complete:
                return "کنار مهارگاه طناب، ابزار را فعال کن"
            return "به دروازه زندان باستانی برس"

        _:
            if not gear.flare and not flare_used and not _final_guardians_cleared():
                return "منور را در تالار زندان پیدا کن"
            if not _final_guardians_cleared():
                return "نگهبانان تالار را شکست بده؛ منور فقط موقت متوقفشان می‌کند"
            return "به دروازه نهایی برس و فصل نخست را کامل کن"


# ---------------------------------------------------------
# CREATURES
# ---------------------------------------------------------

func _create_beasts() -> void:
    _create_beast(Vector3(-18, 1.5, -78), 3.0)
    _create_beast(Vector3(3, 1.5, -122), 3.4)
    _create_beast(Vector3(18, 1.5, -166), 3.7)
    _create_beast(Vector3(-4, 1.5, -215), 4.0)
    _create_beast(Vector3(4, 1.5, -238), 4.2)


func _create_beast(pos: Vector3, speed: float) -> void:
    var beast := BeastScript.new() as IceBeast
    beast.position = pos
    beast.speed = speed

    add_child(beast)
    enemies.append(beast)


func _assign_beast_targets() -> void:
    for beast in enemies:
        if is_instance_valid(beast):
            beast.target = player


func _attack_nearby_beast() -> void:
    if attack_cooldown > 0.0 or not is_instance_valid(player):
        return

    var nearest: IceBeast = null
    var nearest_distance := 2.9

    for beast in enemies:
        if is_instance_valid(beast):
            var distance := player.global_position.distance_to(beast.global_position)

            if distance < nearest_distance:
                nearest = beast
                nearest_distance = distance

    if nearest == null:
        _show_hint("هیچ موجودی در محدوده حمله نیست")
        return

    var defeated := nearest.hit()
    attack_cooldown = 0.65

    if defeated:
        score += 200
        _show_hint("هیولا شکست خورد؛ امتیاز مبارزه دریافت شد")
    else:
        _show_hint("ضربه وارد شد؛ برای شکست هیولا ادامه بده")

    _update_hud()
    _save_progress()


# ---------------------------------------------------------
# PLAYER AND CAMERA
# ---------------------------------------------------------

func _create_player() -> void:
    player = ExplorerScript.new() as IceExplorer
    player.position = Vector3(0, 1, 9)
    player.checkpoint = player.position
    add_child(player)


func _create_camera() -> void:
    camera = Camera3D.new()
    camera.name = "AdventureCamera"
    camera.current = true
    camera.fov = 72.0

    add_child(camera)

    if is_instance_valid(player):
        var target := player.global_position + Vector3(0, 1.45, 0)
        camera.global_position = target + Vector3(0, 2.2, camera_distance)
        camera.look_at(target, Vector3.UP)


func _update_camera(delta: float) -> void:
    if not is_instance_valid(camera) or not is_instance_valid(player):
        return

    var target := player.global_position + Vector3(0, 1.45, 0)

    if first_person:
        var first_person_target := target + Vector3(0, 0.22, 0)

        camera.global_position = camera.global_position.lerp(
            first_person_target,
            minf(delta * 12.0, 1.0)
        )

        camera.rotation = Vector3(camera_pitch, camera_yaw, 0)
        return

    var horizontal := Vector3(
        sin(camera_yaw),
        0,
        cos(camera_yaw)
    ) * camera_distance

    var desired := target + horizontal + Vector3(
        0,
        2.2 + camera_pitch * 3.0,
        0
    )

    var query := PhysicsRayQueryParameters3D.create(target, desired)
    query.exclude = [player.get_rid()]

    var hit := get_world_3d().direct_space_state.intersect_ray(query)

    if not hit.is_empty():
        desired = hit.position + hit.normal * 0.25

    camera.global_position = camera.global_position.lerp(
        desired,
        minf(delta * 9.0, 1.0)
    )

    camera.look_at(target, Vector3.UP)


# ---------------------------------------------------------
# INTERFACE
# ---------------------------------------------------------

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
    stamina_bar.min_value = 0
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
    controls.add_child(root)

    joystick = TouchStick.new()
    joystick.position = Vector2(24, -184)
    joystick.anchor_top = 1.0
    joystick.anchor_bottom = 1.0
    root.add_child(joystick)

    joystick.changed.connect(_on_joystick_changed)

    _add_button(root, "پرش", Vector2(-112, -118), Vector2(88, 88), true, "jump")
    _add_button(root, "دویدن", Vector2(-210, -92), Vector2(78, 58), true, "sprint")
    _add_button(root, "نما", Vector2(-112, -220), Vector2(78, 58), true, "view")
    _add_button(root, "ابزار", Vector2(-210, -164), Vector2(78, 58), true, "tool")
    _add_button(root, "حمله", Vector2(-112, -316), Vector2(88, 58), true, "attack")


func _label(value: String, size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = value
    label.add_theme_font_size_override("font_size", size)
    label.add_theme_color_override("font_color", color)
    return label


func _add_button(parent: Control, caption: String, offset_pos: Vector2, size_v: Vector2, right_side: bool, action: String) -> void:
    var button := Button.new()
    button.text = caption
    button.focus_mode = Control.FOCUS_NONE
    button.custom_minimum_size = size_v
    button.size = size_v

    button.anchor_top = 1.0
    button.anchor_bottom = 1.0

    if right_side:
        button.anchor_left = 1.0
        button.anchor_right = 1.0

    button.offset_left = offset_pos.x
    button.offset_right = offset_pos.x + size_v.x
    button.offset_top = offset_pos.y
    button.offset_bottom = offset_pos.y + size_v.y

    button.modulate = Color(0.82, 0.94, 1.0, 0.82)

    button.button_down.connect(_button_down.bind(action))
    button.button_up.connect(_button_up.bind(action))

    parent.add_child(button)


func _button_down(action: String) -> void:
    if not is_instance_valid(player):
        return

    match action:
        "jump":
            player.request_jump()

        "sprint":
            player.sprinting = true

        "view":
            first_person = not first_person
            _show_hint("نمای اول‌شخص" if first_person else "نمای سوم‌شخص")

        "tool":
            _use_equipped_tool()

        "attack":
            _attack_nearby_beast()


func _button_up(action: String) -> void:
    if action == "sprint" and is_instance_valid(player):
        player.sprinting = false


func _on_joystick_changed(value: Vector2) -> void:
    if is_instance_valid(player):
        player.set_move_input(value)


func _update_hud() -> void:
    if is_instance_valid(score_label):
        score_label.text = "ICE GAME   |   امتیاز: %d   |   کوین: %d   |   یادگار: %d" % [
            score,
            coins,
            relics
        ]

    if is_instance_valid(mission_label):
        mission_label.text = "مرحله %d: %s" % [stage, mission_text]

    if is_instance_valid(objective_label):
        objective_label.text = _objective_status()

    if is_instance_valid(health_label) and is_instance_valid(player):
        health_label.text = "سلامتی: %d%%   |   تجهیزات: %s" % [
            int(player.get_health_percent()),
            _gear_summary()
        ]

    if is_instance_valid(stamina_bar) and is_instance_valid(player):
        stamina_bar.value = clampf(
            float(player.get_stamina_percent()),
            0.0,
            100.0
        )


func _gear_summary() -> String:
    var names: Array[String] = []

    if gear.ice_axe:
        names.append("تبر")

    if gear.rope:
        names.append("طناب")

    if gear.flare:
        names.append("منور")

    return "، ".join(names) if names.size() > 0 else "ندارد"


func _show_hint(message: String) -> void:
    if is_instance_valid(hint_label):
        hint_label.text = message
        hint_time = 4.5


# ---------------------------------------------------------
# INPUT
# ---------------------------------------------------------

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

        elif event.keycode == KEY_E:
            _use_equipped_tool()

    elif event is InputEventKey and not event.pressed:
        if event.keycode == KEY_SHIFT and is_instance_valid(player):
            player.sprinting = false

    elif event is InputEventMouseMotion:
        if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
            camera_yaw -= event.relative.x * 0.003
            camera_pitch = clampf(
                camera_pitch - event.relative.y * 0.002,
                -0.65,
                0.45
            )

            if is_instance_valid(player):
                player.yaw = camera_yaw


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x > get_viewport().get_visible_rect().size.x * 0.42:
                look_finger = event.index
                last_look = event.position
        elif event.index == look_finger:
            look_finger = -1

    elif event is InputEventScreenDrag and event.index == look_finger:
        var delta_pos := event.position - last_look

        camera_yaw -= delta_pos.x * 0.004
        camera_pitch = clampf(
            camera_pitch - delta_pos.y * 0.003,
            -0.65,
            0.45
        )

        if is_instance_valid(player):
            player.yaw = camera_yaw

        last_look = event.position

    elif event is InputEventKey:
        var movement := Vector2.ZERO

        if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
            movement.x -= 1.0

        if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
            movement.x += 1.0

        if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
            movement.y += 1.0

        if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
            movement.y -= 1.0

        if is_instance_valid(player):
            player.set_move_input(movement.normalized())


# ---------------------------------------------------------
# SAVE AND LOAD
# ---------------------------------------------------------

func _save_progress() -> void:
    var cfg := ConfigFile.new()

    cfg.set_value("progress", "stage", stage)
    cfg.set_value("progress", "score", score)
    cfg.set_value("progress", "coins", coins)
    cfg.set_value("progress", "relics", relics)
    cfg.set_value("progress", "collected_ids", collected_ids)

    cfg.set_value("progress", "axe_barrier_broken", axe_barrier_broken)
    cfg.set_value("progress", "rope_crossing_complete", rope_crossing_complete)
    cfg.set_value("progress", "flare_used", flare_used)

    cfg.set_value("gear", "ice_axe", gear.ice_axe)
    cfg.set_value("gear", "rope", gear.rope)
    cfg.set_value("gear", "flare", gear.flare)

    var error := cfg.save(SAVE_PATH)

    if error != OK:
        push_warning("ICE GAME: ذخیره‌سازی پیشرفت ناموفق بود: " + str(error))


func _load_progress() -> void:
    var cfg := ConfigFile.new()

    if cfg.load(SAVE_PATH) != OK:
        return

    stage = clampi(
        int(cfg.get_value("progress", "stage", 1)),
        1,
        5
    )

    score = int(cfg.get_value("progress", "score", 0))
    coins = int(cfg.get_value("progress", "coins", 0))
    relics = int(cfg.get_value("progress", "relics", 0))

    var saved_ids = cfg.get_value("progress", "collected_ids", [])
    collected_ids.clear()

    for item_id in saved_ids:
        collected_ids.append(str(item_id))

    axe_barrier_broken = bool(
        cfg.get_value("progress", "axe_barrier_broken", false)
    )

    rope_crossing_complete = bool(
        cfg.get_value("progress", "rope_crossing_complete", false)
    )

    flare_used = bool(
        cfg.get_value("progress", "flare_used", false)
    )

    gear.ice_axe = bool(cfg.get_value("gear", "ice_axe", false))
    gear.rope = bool(cfg.get_value("gear", "rope", false))
    gear.flare = bool(cfg.get_value("gear", "flare", false))

    mission_text = _mission_for_stage(stage)

    if stage > 1 and is_instance_valid(player):
        player.checkpoint = checkpoint_positions[stage - 1]
        player.global_position = player.checkpoint
        player.velocity = Vector3.ZERO

    if axe_barrier_broken:
        for barrier in breakable_barriers:
            if is_instance_valid(barrier):
                barrier.queue_free()


# ---------------------------------------------------------
# TOUCH JOYSTICK
# ---------------------------------------------------------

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
        var delta := screen_pos - size * 0.5

        value = Vector2(
            delta.x,
            -delta.y
        ).limit_length(radius) / radius

        changed.emit(value)
        queue_redraw()

    func _draw() -> void:
        var center := size * 0.5

        draw_circle(
            center,
            radius,
            Color(0.72, 0.9, 1.0, 0.16)
        )

        draw_arc(
            center,
            radius,
            0,
            TAU,
            64,
            Color(0.78, 0.94, 1.0, 0.65),
            3.0
        )

        draw_circle(
            center + Vector2(value.x, -value.y) * radius * 0.72,
            25,
            Color(0.82, 0.95, 1.0, 0.58)
        )


extends Node3D

# Pocket Physics Sandbox — Living Test Range
# Godot 4.3

const WALK_SPEED := 4.8
const LOOK_SENS := 0.004
const NPC_SPEED := 1.8
const MAX_PROPS := 28
const WORKER_MODEL_URL := "https://grab3d.com/dl/man-base-character-rigged/man-base-character-rigged.glb"

var player: CharacterBody3D
var camera: Camera3D
var pitch_pivot: Node3D

var move_vector := Vector2.ZERO
var move_finger := -1
var look_finger := -1
var last_look := Vector2.ZERO
var yaw := 0.0
var pitch := -0.08

var asphalt_material: StandardMaterial3D
var npc_ground_query := PhysicsRayQueryParameters3D.new()
var surface_noise_texture: NoiseTexture2D
var workers: Array[CharacterBody3D] = []
var worker_data: Dictionary = {}
var props: Array[RigidBody3D] = []

var alarm_active := false
var alarm_time := 0.0
var status_label: Label
var joystick: Control
var joystick_knob: Control
var weapon_holder: Node3D
var weapon_magazine: Node3D
var weapon_bolt: Node3D
var weapon_muzzle_flash: MeshInstance3D
var weapon_flash_light: OmniLight3D
var muzzle_flash_time := 0.0
var weapon_idle_time := 0.0
var ammo_label: Label
var health_label: Label
var health_bar: ProgressBar
var player_health := 100.0
var previous_vertical_speed := 0.0
var magazine_ammo := 30
var reserve_ammo := 500
var weapon_index := 0
var weapon_mag_capacity := 30
var weapon_damage_scale := 1.0
var target_hits := 0
var weapon_names := ["AR-15", "PDW-9", "ПОМПОВЫЙ ДРОБОВИК", "DMR-7.62"]
var is_reloading := false
var reload_time := 0.0
var reload_duration := 2.0
var is_aiming := false
var fire_cooldown := 0.0
var recoil_pitch := 0.0
var recoil_yaw := 0.0
var weapon_rest_position := Vector3(0.28, -0.25, -0.55)
var last_hit_npc: CharacterBody3D
var injury_panel: PanelContainer
var injury_text: Label
var injury_panel_open := false
var player_injuries := {"head": 100.0, "torso": 100.0, "left_arm": 100.0, "right_arm": 100.0, "left_leg": 100.0, "right_leg": 100.0}
var player_bleeding := 0.0
var player_blood := 100.0
var player_pain := 0.0
var player_fractures: Array[String] = []
var medkits := 3
var worker_model_request: HTTPRequest



func _ready() -> void:
    randomize()
    # Create the camera and HUD before generating the large procedural level.
    # This prevents a slow/failing level-generation step from leaving Android
    # showing only the clear-colour background with no controls.
    _make_environment()
    _make_player()
    _make_ui()
    if status_label != null:
        status_label.text = "ЗАГРУЗКА ИСПЫТАТЕЛЬНОГО ПОЛИГОНА..."
    call_deferred("_ensure_scene_camera")

    _make_site()
    _make_site_details()
    _make_workers()

    if status_label != null:
        status_label.text = "ИСПЫТАТЕЛЬНЫЙ ПОЛИГОН | СМЕНА ИДЁТ"
    _request_realistic_worker_model()


func _ensure_scene_camera() -> void:
    if camera == null or not is_instance_valid(camera):
        return
    camera.position = Vector3.ZERO
    camera.near = 0.05
    camera.far = 500.0
    camera.current = true
    camera.make_current()


func _cycle_weapon() -> void:
    if is_reloading:
        return
    weapon_index = (weapon_index + 1) % weapon_names.size()
    weapon_mag_capacity = [30, 25, 8, 20][weapon_index]
    weapon_damage_scale = [1.0, 0.72, 1.65, 1.28][weapon_index]
    reload_duration = [2.0, 1.65, 2.8, 2.25][weapon_index]
    magazine_ammo = weapon_mag_capacity
    reserve_ammo = [500, 500, 80, 240][weapon_index]
    is_aiming = false
    weapon_rest_position = Vector3(0.28, -0.25, -0.55)
    if weapon_holder != null:
        camera.remove_child(weapon_holder)
        weapon_holder.queue_free()
    weapon_holder = null
    weapon_magazine = null
    weapon_bolt = null
    weapon_muzzle_flash = null
    weapon_flash_light = null
    _attach_weapon_model()
    _update_ammo_ui()
    if status_label != null:
        status_label.text = "АРСЕНАЛ | " + weapon_names[weapon_index]


func _make_outer_site_zones() -> void:
    # Compact extensions keep the site playable rather than adding empty acreage.
    _building("MaintenanceGarage", Vector3(39, 0, 8), Vector3(10, 4.2, 9), Color(0.42, 0.48, 0.47))
    _static_box("GarageDoor", Vector3(39, 1.9, 3.35), Vector3(6.5, 3.8, 0.18), Color(0.16, 0.21, 0.23))
    _building("WestStorage", Vector3(-44, 0, 7), Vector3(7, 3.5, 9), Color(0.48, 0.47, 0.40))
    _building("NorthWorkshop", Vector3(-14, 0, -44), Vector3(13, 4.5, 7), Color(0.40, 0.46, 0.47))
    _building("WestResearchLab", Vector3(-43, 0, -29), Vector3(8, 3.8, 9), Color(0.47, 0.50, 0.48))

    # Parking bays and lane dividers.
    for i in range(6):
        var x := -24.0 + float(i) * 8.0
        _static_box("ParkingBay_%02d" % i, Vector3(x, 0.055, 47.0), Vector3(0.12, 0.025, 5.0), Color(0.82, 0.84, 0.78))
    _static_box("ParkingStopLine", Vector3(0, 0.06, 49.8), Vector3(52, 0.025, 0.14), Color(0.82, 0.84, 0.78))

    # A small observation tower gives the expanded range a visible landmark.
    _static_box("ObservationTower_LegA", Vector3(45, 2.2, -38), Vector3(0.28, 4.4, 0.28), Color(0.20, 0.24, 0.25))
    _static_box("ObservationTower_LegB", Vector3(49, 2.2, -38), Vector3(0.28, 4.4, 0.28), Color(0.20, 0.24, 0.25))
    _static_box("ObservationTower_LegC", Vector3(45, 2.2, -34), Vector3(0.28, 4.4, 0.28), Color(0.20, 0.24, 0.25))
    _static_box("ObservationTower_LegD", Vector3(49, 2.2, -34), Vector3(0.28, 4.4, 0.28), Color(0.20, 0.24, 0.25))
    _static_box("ObservationTower_Deck", Vector3(47, 4.35, -36), Vector3(5.2, 0.25, 5.2), Color(0.34, 0.39, 0.39))
    _static_box("ObservationTower_Roof", Vector3(47, 6.8, -36), Vector3(5.5, 0.22, 5.5), Color(0.22, 0.29, 0.31))

    # Concrete dividers and equipment around the new service yard.
    for i in range(4):
        var z := -5.0 + float(i) * 4.0
        _static_box("WestYardBarrier_%02d" % i, Vector3(-38, 0.55, z), Vector3(4.0, 1.1, 0.45), Color(0.55, 0.56, 0.51))
    for i in range(5):
        var x := 34.0 + float(i) * 3.0
        _static_box("GarageParkingStop_%02d" % i, Vector3(x, 0.35, 18), Vector3(0.18, 0.7, 0.18), Color(0.74, 0.68, 0.45))

    # Low-cost lights mark the outer paths without expensive real-time shadows.
    for pos in [Vector3(-47, 0, -22), Vector3(47, 0, 22), Vector3(0, 0, 49), Vector3(-47, 0, 24)]:
        _make_path_light(pos)


func _make_path_light(pos: Vector3) -> void:
    _static_box("PathLightPole", pos + Vector3(0, 1.6, 0), Vector3(0.12, 3.2, 0.12), Color(0.17, 0.20, 0.21))
    _static_box("PathLightHead", pos + Vector3(0, 3.25, 0), Vector3(0.42, 0.18, 0.42), Color(0.75, 0.78, 0.68))


func _make_site_details() -> void:
    _static_box("Container_Blue", Vector3(-33, 1.35, 7), Vector3(10, 2.7, 3), Color(0.18, 0.29, 0.36))
    _static_box("Container_Olive", Vector3(32, 1.35, -8), Vector3(9, 2.7, 3), Color(0.27, 0.32, 0.24))
    _static_box("WorkshopCanopy", Vector3(7, 3.4, 17), Vector3(13, 0.25, 7), Color(0.22, 0.25, 0.27))
    _static_box("WorkshopPillar_A", Vector3(1, 1.7, 14), Vector3(0.25, 3.4, 0.25), Color(0.28, 0.30, 0.30))
    _static_box("WorkshopPillar_B", Vector3(13, 1.7, 14), Vector3(0.25, 3.4, 0.25), Color(0.28, 0.30, 0.30))
    for i in range(6):
        var x := -18.0 + float(i) * 7.0
        _static_box("SafetyBarrier_%02d" % i, Vector3(x, 0.55, -12), Vector3(3.2, 1.1, 0.55), Color(0.72, 0.43, 0.12))
        _static_box("BarrierStripe_%02d" % i, Vector3(x, 0.57, -11.70), Vector3(3.0, 0.12, 0.025), Color(0.92, 0.82, 0.48))
    for i in range(5):
        var x := -20.0 + float(i) * 10.0
        _make_range_target(Vector3(x, 0.0, -35.0), i)
    for pos in [Vector3(-34, 0, -28), Vector3(34, 0, 27), Vector3(-34, 0, 27), Vector3(34, 0, -28)]:
        _make_floodlight(pos)
    for i in range(8):
        var x := -28.0 + float(i % 4) * 18.0
        var z := 12.0 if i < 4 else -5.0
        _static_box("EquipmentCase_%02d" % i, Vector3(x, 0.45, z), Vector3(1.1, 0.9, 0.8), Color(0.22, 0.28, 0.25))
        _static_box("EquipmentCase_Lid_%02d" % i, Vector3(x, 0.93, z), Vector3(1.16, 0.08, 0.84), Color(0.34, 0.39, 0.34))


func _make_range_target(pos: Vector3, index: int) -> void:
    _static_box("TargetStand_%02d" % index, pos + Vector3(0, 0.8, 0), Vector3(0.12, 1.6, 0.12), Color(0.20, 0.22, 0.22))
    _static_box("TargetPanel_%02d" % index, pos + Vector3(0, 1.75, 0), Vector3(1.1, 1.45, 0.10), Color(0.62, 0.59, 0.48))
    var center := MeshInstance3D.new()
    var disc := CylinderMesh.new()
    disc.top_radius = 0.22
    disc.bottom_radius = 0.22
    disc.height = 0.025
    center.mesh = disc
    center.position = pos + Vector3(0, 1.78, -0.065)
    center.rotation_degrees.x = 90
    center.material_override = _material(Color(0.72, 0.16, 0.12))
    add_child(center)


func _make_floodlight(pos: Vector3) -> void:
    _static_box("FloodlightPole", pos + Vector3(0, 4.0, 0), Vector3(0.16, 8.0, 0.16), Color(0.16, 0.19, 0.20))
    _static_box("FloodlightHead", pos + Vector3(0, 7.8, -0.15), Vector3(0.9, 0.38, 0.25), Color(0.72, 0.73, 0.67))
    var lamp := OmniLight3D.new()
    lamp.position = pos + Vector3(0, 7.3, -0.2)
    lamp.light_color = Color(0.78, 0.86, 1.0)
    lamp.light_energy = 0.65
    lamp.omni_range = 15.0
    lamp.shadow_enabled = false
    add_child(lamp)



func _make_asphalt_material() -> StandardMaterial3D:
    var noise := FastNoiseLite.new()
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    noise.frequency = 0.035
    noise.fractal_octaves = 4
    noise.fractal_lacunarity = 2.1
    noise.fractal_gain = 0.48

    var texture := NoiseTexture2D.new()
    texture.width = 512
    texture.height = 512
    texture.seamless = true
    texture.noise = noise

    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.34, 0.36, 0.35)
    material.albedo_texture = texture
    material.roughness = 0.96
    material.metallic = 0.0
    material.uv1_triplanar = true
    material.uv1_scale = Vector3(0.28, 0.28, 0.28)
    return material


func _textured_surface_material(color: Color, is_metal: bool = false) -> StandardMaterial3D:
    if surface_noise_texture == null:
        var noise := FastNoiseLite.new()
        noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
        noise.frequency = 0.055
        noise.fractal_octaves = 3
        noise.fractal_gain = 0.52
        surface_noise_texture = NoiseTexture2D.new()
        surface_noise_texture.width = 512
        surface_noise_texture.height = 512
        surface_noise_texture.seamless = true
        surface_noise_texture.noise = noise

    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.albedo_texture = surface_noise_texture
    material.roughness = 0.84 if not is_metal else 0.58
    material.metallic = 0.04 if not is_metal else 0.32
    material.uv1_triplanar = true
    material.uv1_scale = Vector3(0.32, 0.32, 0.32)
    return material


func _material(color: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = 0.72
    m.metallic = 0.08
    return m


func _make_environment() -> void:
    # Use the Compatibility renderer's most reliable mobile path:
    # a solid sky colour and colour-based ambient light (no unsupported
    # screen-space effects that can leave some Android GPUs rendering black).
    var world_env := WorldEnvironment.new()
    world_env.name = "WorldEnvironment"
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.48, 0.62, 0.70, 1.0)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.72, 0.76, 0.78, 1.0)
    env.ambient_light_energy = 1.0
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.fog_enabled = false
    env.ssao_enabled = false
    env.glow_enabled = false
    world_env.environment = env
    add_child(world_env)

    var sun := DirectionalLight3D.new()
    sun.name = "Sun"
    sun.rotation_degrees = Vector3(-48, -28, 0)
    sun.light_color = Color(1.0, 0.96, 0.88)
    sun.light_energy = 1.35
    sun.shadow_enabled = false
    add_child(sun)


func _static_box(n: String, pos: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.name = n
    body.position = pos

    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    if n == "Asphalt" or n == "Road":
        if asphalt_material == null:
            asphalt_material = _make_asphalt_material()
        mesh.material_override = asphalt_material
    elif n in ["Checkpoint", "Checkpoint_roof", "Hangar", "Hangar_roof", "HangarDoor", "Warehouse", "Warehouse_roof", "ControlRoom", "ControlRoom_roof", "Container_Blue", "Container_Olive", "TestPad"]:
        mesh.material_override = _textured_surface_material(color, n.contains("Container"))
    else:
        mesh.material_override = _material(color)
    body.add_child(mesh)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collision.shape = shape
    body.add_child(collision)

    add_child(body)


func _building(n: String, pos: Vector3, size: Vector3, color: Color) -> void:
    _static_box(n, pos + Vector3(0, size.y * 0.5, 0), size, color)
    _static_box(n + "_roof", pos + Vector3(0, size.y + 0.12, 0),
        Vector3(size.x + 0.4, 0.24, size.z + 0.4),
        Color(0.25, 0.30, 0.32))


func _make_site() -> void:
    _static_box("Asphalt", Vector3(0, -0.25, 0),
        Vector3(112, 0.5, 112), Color(0.22, 0.25, 0.25))

    _static_box("Road", Vector3(0, 0.015, 0),
        Vector3(9, 0.03, 94), Color(0.30, 0.32, 0.31))
    _static_box("Road_West", Vector3(-29, 0.02, 0), Vector3(42, 0.04, 7), Color(0.30, 0.32, 0.31))
    _static_box("Road_East", Vector3(29, 0.02, 0), Vector3(42, 0.04, 7), Color(0.30, 0.32, 0.31))
    _static_box("Road_North", Vector3(0, 0.02, -43), Vector3(78, 0.04, 7), Color(0.30, 0.32, 0.31))
    _static_box("Road_South", Vector3(0, 0.02, 43), Vector3(78, 0.04, 7), Color(0.30, 0.32, 0.31))

    for z in range(-32, 34, 8):
        _static_box("RoadMark", Vector3(0, 0.04, float(z)),
            Vector3(0.18, 0.025, 3.2), Color(0.88, 0.83, 0.55))

    for x in range(-52, 53, 4):
        _static_box("Fence", Vector3(float(x), 1.25, -52),
            Vector3(3.8, 2.5, 0.12), Color(0.30, 0.36, 0.34))
        _static_box("Fence", Vector3(float(x), 1.25, 52),
            Vector3(3.8, 2.5, 0.12), Color(0.30, 0.36, 0.34))

    for z in range(-48, 49, 4):
        _static_box("Fence", Vector3(-52, 1.25, float(z)),
            Vector3(0.12, 2.5, 3.8), Color(0.30, 0.36, 0.34))
        _static_box("Fence", Vector3(52, 1.25, float(z)),
            Vector3(0.12, 2.5, 3.8), Color(0.30, 0.36, 0.34))

    _building("Checkpoint", Vector3(-25, 0, 26),
        Vector3(9, 4.2, 7), Color(0.63, 0.66, 0.63))

    _static_box("BarrierArm", Vector3(-16, 1.8, 26),
        Vector3(8, 0.18, 0.22), Color(0.88, 0.72, 0.16))

    _building("Hangar", Vector3(23, 0, -23),
        Vector3(24, 8, 18), Color(0.48, 0.53, 0.54))

    _static_box("HangarDoor", Vector3(23, 2.4, -13.8),
        Vector3(9, 4.8, 0.25), Color(0.20, 0.26, 0.29))

    _building("Warehouse", Vector3(-25, 0, -20),
        Vector3(14, 5, 12), Color(0.58, 0.57, 0.49))

    _building("ControlRoom", Vector3(24, 0, 22),
        Vector3(13, 5, 10), Color(0.65, 0.68, 0.66))

    _static_box("TestPad", Vector3(0, 0.08, -22),
        Vector3(27, 0.16, 20), Color(0.43, 0.45, 0.44))

    for i in range(5):
        _static_box("ConcreteBlock",
            Vector3(-10 + i * 5, 0.55, -28),
            Vector3(2.4, 1.1, 0.65), Color(0.58, 0.57, 0.50))

    _static_box("Ramp", Vector3(0, 0.35, -8),
        Vector3(5, 0.7, 3), Color(0.42, 0.45, 0.44))

    _make_outer_site_zones()


func _make_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Player"
    player.position = Vector3(0, 1, 29)

    var col := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.8
    col.shape = capsule
    player.add_child(col)
    add_child(player)

    pitch_pivot = Node3D.new()
    pitch_pivot.position.y = 0.68
    player.add_child(pitch_pivot)

    camera = Camera3D.new()
    camera.fov = 78.0
    camera.near = 0.05
    pitch_pivot.add_child(camera)
    camera.make_current()
    _attach_weapon_model()


func _snap_npc_to_ground(npc: CharacterBody3D) -> void:
    if npc == null or not is_instance_valid(npc):
        return
    var from := npc.global_position + Vector3.UP * 1.15
    var to := npc.global_position - Vector3.UP * 2.5
    var query := PhysicsRayQueryParameters3D.create(from, to)
    query.exclude = [npc.get_rid()]
    query.collision_mask = 1
    query.collide_with_areas = false
    query.collide_with_bodies = true
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return
    var ground_point: Vector3 = hit["position"]
    var ground_y: float = ground_point.y
    var capsule_half_height := 0.875
    var desired_y := ground_y + capsule_half_height + 0.015
    # Snap only small gaps; do not teleport NPCs through walls or down cliffs.
    var difference := desired_y - npc.global_position.y
    if absf(difference) <= 1.1:
        var p := npc.global_position
        p.y = desired_y
        npc.global_position = p
        npc.velocity.y = -2.0


func _add_worker_equipment(npc: CharacterBody3D, uniform_color: Color, index: int, left_arm: Node3D, right_arm: Node3D, left_leg: Node3D, right_leg: Node3D) -> void:
    var gear := Node3D.new()
    gear.name = "WorkerEquipment"
    npc.add_child(gear)
    var vest_color := Color(0.16, 0.20, 0.19) if index % 2 == 0 else Color(0.23, 0.25, 0.24)
    _worker_box(gear, "TacticalVest", Vector3(0, 1.20, -0.255), Vector3(0.54, 0.56, 0.16), vest_color)
    _worker_box(gear, "VestPocket_L", Vector3(-0.17, 1.12, -0.35), Vector3(0.14, 0.18, 0.07), Color(0.28, 0.31, 0.27))
    _worker_box(gear, "VestPocket_R", Vector3(0.17, 1.12, -0.35), Vector3(0.14, 0.18, 0.07), Color(0.28, 0.31, 0.27))
    _worker_box(gear, "UtilityBelt", Vector3(0, 0.91, -0.02), Vector3(0.48, 0.10, 0.34), Color(0.12, 0.14, 0.14))
    _worker_box(gear, "Radio", Vector3(0.29, 1.40, -0.10), Vector3(0.11, 0.20, 0.10), Color(0.07, 0.09, 0.09))
    _worker_box(gear, "ShoulderPatch", Vector3(-0.32, 1.48, -0.02), Vector3(0.07, 0.16, 0.18), Color(0.82, 0.72, 0.24))
    _worker_box(gear, "Boot_L", Vector3(-0.14, 0.08, -0.10), Vector3(0.22, 0.16, 0.38), Color(0.10, 0.12, 0.12))
    _worker_box(gear, "Boot_R", Vector3(0.14, 0.08, -0.10), Vector3(0.22, 0.16, 0.38), Color(0.10, 0.12, 0.12))
    _worker_box(gear, "HelmetBand", Vector3(0, 1.96, 0), Vector3(0.36, 0.07, 0.34), Color(0.18, 0.22, 0.20))
    _worker_box(gear, "HelmetLamp", Vector3(0, 2.00, -0.19), Vector3(0.10, 0.08, 0.05), Color(0.78, 0.82, 0.72))
    _worker_box(gear, "NameBadge", Vector3(0, 1.45, -0.35), Vector3(0.19, 0.07, 0.025), Color(0.82, 0.80, 0.62))


func _worker_box(parent: Node3D, node_name: String, local_pos: Vector3, box_size: Vector3, color: Color) -> void:
    var mesh_instance := MeshInstance3D.new()
    mesh_instance.name = node_name
    var box := BoxMesh.new()
    box.size = box_size
    mesh_instance.mesh = box
    mesh_instance.position = local_pos
    mesh_instance.material_override = _material(color)
    parent.add_child(mesh_instance)


func _make_limb(parent: Node3D, size: Vector3, color: Color) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    var capsule := CapsuleMesh.new()
    capsule.radius = size.x
    capsule.height = size.y
    mesh.mesh = capsule
    mesh.material_override = _material(color)
    mesh.position.y = -size.y * 0.5
    parent.add_child(mesh)
    return mesh


func _make_workers() -> void:
    var starts := [
        Vector3(-23, 1, 19),
        Vector3(-18, 1, -18),
        Vector3(20, 1, -8),
        Vector3(17, 1, 18),
        Vector3(25, 1, -27),
        Vector3(-5, 1, 8)
    ]

    var uniforms := [
        Color(0.20, 0.38, 0.58),
        Color(0.65, 0.48, 0.20),
        Color(0.24, 0.43, 0.30)
    ]

    starts.append_array([
        Vector3(-31, 1, 5), Vector3(30, 1, 12),
        Vector3(8, 1, -30), Vector3(-8, 1, 27),
        Vector3(31, 1, -4), Vector3(-30, 1, -7)
    ])
    for i in range(starts.size()):
        _create_worker(i, starts[i], uniforms[i % uniforms.size()])


func _create_worker(index: int, start: Vector3, uniform_color: Color) -> void:
    var npc := CharacterBody3D.new()
    npc.name = "Worker_%02d" % (index + 1)
    npc.position = Vector3(start.x, 0.875, start.z)
    npc.up_direction = Vector3.UP
    npc.floor_snap_length = 1.25
    npc.floor_max_angle = deg_to_rad(55.0)
    npc.floor_constant_speed = true
    npc.safe_margin = 0.02

    var col := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.30
    cap.height = 1.75
    col.shape = cap
    npc.add_child(col)

    var torso := MeshInstance3D.new()
    var torso_mesh := CapsuleMesh.new()
    torso_mesh.radius = 0.31
    torso_mesh.height = 0.9
    torso.mesh = torso_mesh
    torso.position.y = 1.15
    torso.material_override = _material(uniform_color)
    npc.add_child(torso)

    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.18
    head_mesh.height = 0.36
    head.mesh = head_mesh
    head.position.y = 1.78
    head.material_override = _material(Color(0.72, 0.56, 0.43))
    npc.add_child(head)

    var helmet := MeshInstance3D.new()
    var helmet_mesh := SphereMesh.new()
    helmet_mesh.radius = 0.22
    helmet_mesh.height = 0.16
    helmet_mesh.radial_segments = 8
    helmet.mesh = helmet_mesh
    helmet.position.y = 1.98
    helmet.material_override = _material(Color(0.92, 0.72, 0.12))
    npc.add_child(helmet)

    var left_arm := Node3D.new()
    left_arm.position = Vector3(-0.34, 1.48, 0)
    npc.add_child(left_arm)
    _make_limb(left_arm, Vector3(0.105, 0.65, 0), uniform_color)

    var right_arm := Node3D.new()
    right_arm.position = Vector3(0.34, 1.48, 0)
    npc.add_child(right_arm)
    _make_limb(right_arm, Vector3(0.105, 0.65, 0), uniform_color)

    var left_leg := Node3D.new()
    left_leg.position = Vector3(-0.14, 0.40, 0)
    npc.add_child(left_leg)
    _make_limb(left_leg, Vector3(0.12, 0.78, 0), Color(0.18, 0.20, 0.22))

    var right_leg := Node3D.new()
    right_leg.position = Vector3(0.14, 0.40, 0)
    npc.add_child(right_leg)
    _make_limb(right_leg, Vector3(0.12, 0.78, 0), Color(0.18, 0.20, 0.22))

    _add_worker_equipment(npc, uniform_color, index, left_arm, right_arm, left_leg, right_leg)

    var hp_label := Label3D.new()
    hp_label.text = "100 / 100"
    hp_label.position = Vector3(0, 2.25, 0)
    hp_label.font_size = 32
    hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    hp_label.visible = false
    npc.add_child(hp_label)

    var role_label := Label3D.new()
    role_label.text = ["ТЕХНИК", "ИНЖЕНЕР", "ОПЕРАТОР", "МЕХАНИК"][index % 4] + " %02d" % (index + 1)
    role_label.position = Vector3(0, 2.48, 0)
    role_label.font_size = 24
    role_label.outline_size = 5
    role_label.modulate = Color(0.72, 0.88, 0.96, 0.92)
    role_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    npc.add_child(role_label)

    _make_worker_hitbox(npc, "head", Vector3(0, 1.78, 0), 0.19, 0.36)
    _make_worker_hitbox(npc, "torso", Vector3(0, 1.18, 0), 0.30, 0.78)
    _make_worker_hitbox(npc, "left_arm", Vector3(-0.37, 1.45, 0), 0.12, 0.66)
    _make_worker_hitbox(npc, "right_arm", Vector3(0.37, 1.45, 0), 0.12, 0.66)
    _make_worker_hitbox(npc, "left_leg", Vector3(-0.14, 0.55, 0), 0.13, 0.72)
    _make_worker_hitbox(npc, "right_leg", Vector3(0.14, 0.55, 0), 0.13, 0.72)

    add_child(npc)
    workers.append(npc)

    worker_data[npc.get_instance_id()] = {
        "state": "work",
        "target": _random_waypoint(start),
        "home": start,
        "wait": randf_range(1.0, 4.0),
        "phase": randf() * 6.28,
        "left_arm": left_arm,
        "right_arm": right_arm,
        "left_leg": left_leg,
        "right_leg": right_leg,
        "look_time": randf_range(1.0, 3.0),
        "look_direction": 0.0,
        "health": 100.0,
        "part_health": {"head": 100.0, "torso": 100.0, "left_arm": 100.0, "right_arm": 100.0, "left_leg": 100.0, "right_leg": 100.0},
        "bleeding": 0.0,
        "blood_volume": 100.0,
        "consciousness": 100.0,
        "pain": 0.0,
        "fractures": [],
        "organs": {"brain": 100.0, "lungs": 100.0, "heart": 100.0, "liver": 100.0},
        "ragdolled": false,
        "downed": false,
        "health_label": hp_label,
        "work_speed": randf_range(0.82, 1.16),
        "alertness": randf_range(0.9, 1.25),
        "model_scale": randf_range(0.97, 1.04),
        "role": ["ТЕХНИК", "ИНЖЕНЕР", "ОПЕРАТОР", "МЕХАНИК"][index % 4]
    }


func _make_worker_hitbox(npc: CharacterBody3D, part: String, local_pos: Vector3, radius: float, height: float) -> void:
    var area := Area3D.new()
    area.name = "Hitbox_" + part
    area.position = local_pos
    area.collision_layer = 4
    area.collision_mask = 0
    area.set_meta("body_part", part)
    var collision := CollisionShape3D.new()
    var shape: Shape3D
    if part == "head":
        var sphere := SphereShape3D.new()
        sphere.radius = radius
        shape = sphere
    else:
        var capsule := CapsuleShape3D.new()
        capsule.radius = radius
        capsule.height = height
        shape = capsule
    collision.shape = shape
    area.add_child(collision)
    npc.add_child(area)



func _request_realistic_worker_model() -> void:
    if workers.is_empty():
        return

    var cache_path := "user://worker_model.glb"
    if FileAccess.file_exists(cache_path):
        var cached_bytes := FileAccess.get_file_as_bytes(cache_path)
        if not cached_bytes.is_empty() and _install_realistic_worker_model(cached_bytes):
            return

    worker_model_request = HTTPRequest.new()
    worker_model_request.timeout = 60.0
    add_child(worker_model_request)
    worker_model_request.request_completed.connect(_on_worker_model_request_completed)
    var request_error := worker_model_request.request(WORKER_MODEL_URL)
    if request_error != OK:
        worker_model_request.queue_free()
        worker_model_request = null


func _on_worker_model_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
    if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or body.is_empty():
        if status_label != null:
            status_label.text = "ПОЛИГОН | 3D-модель NPC недоступна, используется резервная"
        return

    var file := FileAccess.open("user://worker_model.glb", FileAccess.WRITE)
    if file != null:
        file.store_buffer(body)
        file.close()

    if not _install_realistic_worker_model(body) and status_label != null:
        status_label.text = "ПОЛИГОН | ошибка импорта модели NPC"


func _install_realistic_worker_model(bytes: PackedByteArray) -> bool:
    if workers.is_empty() or bytes.is_empty():
        return false

    var installed_count := 0
    for npc in workers:
        if not is_instance_valid(npc):
            continue

        var document := GLTFDocument.new()
        var state := GLTFState.new()
        var parse_error := document.append_from_buffer(bytes, "", state)
        if parse_error != OK:
            continue

        var model := document.generate_scene(state)
        if model == null:
            continue

        model.name = "RealisticWorkerModel"
        # Imported character assets are authored with their feet at local Y=0.
        # NPC collision capsule is centered at its origin, so offset the visual down.
        model.position.y = -0.875
        var model_key := npc.get_instance_id()
        if worker_data.has(model_key):
            model.scale = Vector3.ONE * float(worker_data[model_key].get("model_scale", 1.0))
        npc.add_child(model)

        # Remove the old procedural body and limb pivots completely.
        # Keep collision shapes, hitbox areas and the health label.
        for child in npc.get_children():
            if child == model:
                continue
            if child is MeshInstance3D or child.name in ["left_arm", "right_arm", "left_leg", "right_leg"]:
                npc.remove_child(child)
                child.queue_free()

        var animation_nodes := model.find_children("*", "AnimationPlayer", true, false)
        var animation_player: AnimationPlayer = null
        if not animation_nodes.is_empty():
            animation_player = animation_nodes[0] as AnimationPlayer

        var key := npc.get_instance_id()
        if worker_data.has(key):
            var data: Dictionary = worker_data[key]
            data["animation_player"] = animation_player
            data["model_root"] = model
            data["realistic_model"] = true
            worker_data[key] = data
        installed_count += 1

    if status_label != null:
        status_label.text = "ПОЛИГОН | реалистичные модели NPC: %d/%d" % [installed_count, workers.size()]
    return installed_count > 0


func _tick_injuries(npc: CharacterBody3D, data: Dictionary, delta: float) -> void:
    var bleeding := float(data.get("bleeding", 0.0))
    data["pain"] = maxf(0.0, float(data.get("pain", 0.0)) - delta * 1.4)
    if bleeding > 0.0:
        data["blood_volume"] = maxf(0.0, float(data.get("blood_volume", 100.0)) - bleeding * delta)
        data["consciousness"] = maxf(0.0, float(data.get("consciousness", 100.0)) - bleeding * delta * 0.18)
    var blood := float(data.get("blood_volume", 100.0))
    var consciousness := float(data.get("consciousness", 100.0))
    if blood < 65.0:
        consciousness = maxf(0.0, consciousness - delta * (65.0 - blood) * 0.12)
        data["consciousness"] = consciousness
    if consciousness <= 0.0 or blood <= 0.0 or float(data.get("health", 100.0)) <= 0.0:
        data["downed"] = true
        data["state"] = "downed"
        npc.velocity = Vector3.ZERO
        npc.rotation.x = lerpf(npc.rotation.x, deg_to_rad(82.0), delta * 3.0)
        npc.position.y = move_toward(npc.position.y, 0.25, delta * 1.5)
    var hp_label := data.get("health_label") as Label3D
    if hp_label != null:
        hp_label.text = "%s | HP %d | КРОВЬ %d%%" % [str(data.get("role", "NPC")), int(data.get("health", 100.0)), int(blood)]


func _random_waypoint(origin: Vector3) -> Vector3:
    var offsets := [
        Vector3(5, 0, 0),
        Vector3(-5, 0, 0),
        Vector3(0, 0, 5),
        Vector3(0, 0, -5)
    ]

    var result: Vector3 = origin + offsets[randi() % offsets.size()]
    result.x = clampf(result.x, -46, 46)
    result.z = clampf(result.z, -46, 46)
    return result


func _make_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)

    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_PASS
    layer.add_child(root)

    status_label = Label.new()
    status_label.text = "ИСПЫТАТЕЛЬНЫЙ ПОЛИГОН | СМЕНА ИДЁТ"
    status_label.position = Vector2(16, 12)
    status_label.add_theme_font_size_override("font_size", 16)
    root.add_child(status_label)

    joystick = Control.new()
    joystick.position = Vector2(26, -174)
    joystick.anchor_top = 1.0
    joystick.anchor_bottom = 1.0
    joystick.size = Vector2(142, 142)
    joystick.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(joystick)

    var base := ColorRect.new()
    base.color = Color(0.16, 0.22, 0.25, 0.55)
    base.size = Vector2(142, 142)
    base.mouse_filter = Control.MOUSE_FILTER_IGNORE
    joystick.add_child(base)

    joystick_knob = Control.new()
    joystick_knob.position = Vector2(45, 45)
    joystick_knob.size = Vector2(52, 52)
    joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    joystick.add_child(joystick_knob)

    var knob := ColorRect.new()
    knob.color = Color(0.72, 0.82, 0.84, 0.85)
    knob.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    joystick_knob.add_child(knob)

    var spawn_btn := _button(root, "ЯЩИК", Vector2(-142, -190), Vector2(126, 48))
    _dock_button(spawn_btn)
    spawn_btn.pressed.connect(_spawn_crate)

    var alarm_btn := _button(root, "ТРЕВОГА", Vector2(-142, -132), Vector2(126, 48))
    _dock_button(alarm_btn)
    alarm_btn.pressed.connect(_trigger_alarm)

    var reset_btn := _button(root, "СБРОС", Vector2(-142, -74), Vector2(126, 42))
    _dock_button(reset_btn)
    reset_btn.pressed.connect(_clear_alarm)

    ammo_label = Label.new()
    ammo_label.position = Vector2(-190, 12)
    ammo_label.anchor_left = 1.0
    ammo_label.anchor_right = 1.0
    ammo_label.anchor_top = 1.0
    ammo_label.anchor_bottom = 1.0
    ammo_label.position = Vector2(-190, -400)
    ammo_label.add_theme_font_size_override("font_size", 18)
    root.add_child(ammo_label)
    _update_ammo_ui()

    health_label = Label.new()
    health_label.text = "ЗДОРОВЬЕ 100 / 100"
    health_label.position = Vector2(16, 40)
    health_label.add_theme_font_size_override("font_size", 17)
    root.add_child(health_label)

    health_bar = ProgressBar.new()
    health_bar.position = Vector2(16, 66)
    health_bar.size = Vector2(190, 16)
    health_bar.max_value = 100
    health_bar.value = 100
    health_bar.show_percentage = false
    root.add_child(health_bar)

    var weapon_btn := _button(root, "СМЕНА ОРУЖИЯ", Vector2(-278, -368), Vector2(126, 48))
    _dock_button(weapon_btn)
    weapon_btn.pressed.connect(_cycle_weapon)

    var fire_btn := _button(root, "ОГОНЬ", Vector2(-142, -250), Vector2(126, 54))
    _dock_button(fire_btn)
    fire_btn.pressed.connect(_fire_weapon)

    var reload_btn := _button(root, "ПЕРЕЗАРЯДКА", Vector2(-142, -310), Vector2(126, 48))
    _dock_button(reload_btn)
    reload_btn.pressed.connect(_reload_weapon)

    var aim_btn := _button(root, "ПРИЦЕЛ", Vector2(-278, -250), Vector2(126, 54))
    _dock_button(aim_btn)
    aim_btn.toggle_mode = true
    aim_btn.toggled.connect(_set_aiming)

    var medical_btn := _button(root, "АПТЕЧКА ×3", Vector2(-142, -368), Vector2(126, 48))
    _dock_button(medical_btn)
    medical_btn.pressed.connect(_use_medkit)

    var inspect_btn := _button(root, "ОСМОТР", Vector2(-278, -310), Vector2(126, 48))
    _dock_button(inspect_btn)
    inspect_btn.pressed.connect(_toggle_injury_panel)

    injury_panel = PanelContainer.new()
    injury_panel.position = Vector2(16, 94)
    injury_panel.size = Vector2(250, 190)
    injury_panel.visible = false
    root.add_child(injury_panel)
    injury_text = Label.new()
    injury_text.text = "АНАТОМИЧЕСКИЙ ОСМОТР"
    injury_text.add_theme_font_size_override("font_size", 13)
    injury_panel.add_child(injury_text)

    var hint := Label.new()
    hint.text = "Слева — движение | Справа — обзор"
    hint.position = Vector2(16, -26)
    hint.anchor_top = 1.0
    hint.anchor_bottom = 1.0
    hint.add_theme_font_size_override("font_size", 12)
    root.add_child(hint)


func _button(parent: Control, caption: String, pos: Vector2, size: Vector2) -> Button:
    var b := Button.new()
    b.text = caption
    b.position = pos
    b.size = size
    b.add_theme_font_size_override("font_size", 15)
    parent.add_child(b)
    return b

func _dock_button(button: Control) -> void:
    # All action buttons are anchored to the bottom-right safe area.
    button.anchor_left = 1.0
    button.anchor_right = 1.0
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.add_theme_font_size_override("font_size", 16)
    button.z_index = 20


func _physics_process(delta: float) -> void:
    if player == null:
        return

    var input := move_vector
    if move_finger == -1:
        input.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
        input.y = Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")

    var direction := (player.global_basis * Vector3(input.x, 0, input.y)).normalized()
    player.velocity.x = direction.x * WALK_SPEED
    player.velocity.z = direction.z * WALK_SPEED

    if not player.is_on_floor():
        player.velocity.y -= 20.0 * delta
    else:
        player.velocity.y = -0.4

    var impact_speed := previous_vertical_speed
    previous_vertical_speed = player.velocity.y
    player.move_and_slide()
    if player.is_on_floor() and impact_speed < -13.0:
        _damage_player((absf(impact_speed) - 12.0) * 2.2)

    if alarm_active:
        alarm_time -= delta
        if alarm_time <= 0.0:
            _clear_alarm()

    _update_workers(delta)
    if player_bleeding > 0.0:
        player_blood = maxf(0.0, player_blood - player_bleeding * delta)
        player_health = maxf(0.0, player_health - player_bleeding * delta * 0.12)
        player_pain = maxf(0.0, player_pain - delta * 0.7)
        if health_label != null:
            health_label.text = "ЗДОРОВЬЕ %d / 100 | КРОВЬ %d%%" % [int(player_health), int(player_blood)]
        if health_bar != null:
            health_bar.value = player_health
        _refresh_injury_panel()

    fire_cooldown = maxf(0.0, fire_cooldown - delta)
    recoil_pitch = move_toward(recoil_pitch, 0.0, delta * 1.8)
    recoil_yaw = move_toward(recoil_yaw, 0.0, delta * 1.2)
    if muzzle_flash_time > 0.0:
        muzzle_flash_time = maxf(0.0, muzzle_flash_time - delta)
        if weapon_muzzle_flash != null:
            weapon_muzzle_flash.visible = muzzle_flash_time > 0.0
        if weapon_flash_light != null:
            weapon_flash_light.visible = muzzle_flash_time > 0.0

    if is_reloading:
        reload_time -= delta
        var reload_progress := 1.0 - clampf(reload_time / reload_duration, 0.0, 1.0)
        _animate_weapon_reload(reload_progress)
        if reload_time <= 0.0:
            var needed := weapon_mag_capacity - magazine_ammo
            var loaded := mini(needed, reserve_ammo)
            magazine_ammo += loaded
            reserve_ammo -= loaded
            is_reloading = false
            if weapon_holder != null:
                weapon_holder.position = weapon_rest_position
                weapon_holder.rotation = Vector3.ZERO
            if weapon_magazine != null:
                weapon_magazine.position = Vector3(0, -0.29, -0.39)
            if weapon_bolt != null:
                weapon_bolt.position.x = 0.0
            _update_ammo_ui()

    if weapon_bolt != null and not is_reloading:
        weapon_bolt.position.x = move_toward(weapon_bolt.position.x, 0.0, delta * 0.7)

    if camera != null:
        camera.fov = lerpf(camera.fov, 55.0 if is_aiming else 78.0, delta * 9.0)
        camera.rotation.x = pitch + recoil_pitch
        camera.rotation.y = recoil_yaw
        if weapon_holder != null and not is_reloading:
            weapon_idle_time += delta
            var aim_offset := Vector3(-0.10, 0.06, 0.10) if is_aiming else Vector3.ZERO
            var breathing := Vector3(0.0, sin(weapon_idle_time * 1.7) * 0.003, 0.0)
            weapon_holder.position = weapon_holder.position.lerp(weapon_rest_position + aim_offset + breathing, delta * 10.0)


func _update_workers(delta: float) -> void:
    for npc in workers:
        if not is_instance_valid(npc):
            continue

        var key := npc.get_instance_id()
        var data: Dictionary = worker_data[key]
        _tick_injuries(npc, data, delta)
        if bool(data.get("downed", false)):
            worker_data[key] = data
            continue
        var distance := npc.global_position.distance_to(player.global_position)
        var state: String = data["state"]

        if alarm_active or distance < 5.0 * float(data.get("alertness", 1.0)):
            if state != "evacuate":
                data["state"] = "evacuate"
                data["target"] = _nearest_safe_point(npc.global_position)
                data["wait"] = 0.0
                data["look_direction"] = 0.0
        elif state == "evacuate" and not alarm_active:
            data["state"] = "work"
            data["target"] = data["home"]
            data["wait"] = 2.0

        state = data["state"]

        if state == "work":
            data["wait"] = float(data["wait"]) - delta
            data["look_time"] = float(data["look_time"]) - delta

            if float(data["look_time"]) <= 0.0:
                data["look_direction"] = randf_range(-0.7, 0.7)
                data["look_time"] = randf_range(2.0, 5.0)

            var target: Vector3 = data["target"]
            if npc.global_position.distance_to(target) < 1.0 or float(data["wait"]) <= 0.0:
                data["target"] = _random_waypoint(npc.global_position)
                data["wait"] = randf_range(2.0, 5.0)
                target = data["target"]

            var work_leg_penalty := 0.55 if data.get("fractures", []).has("left_leg") or data.get("fractures", []).has("right_leg") else 1.0
            _walk_npc(npc, target, NPC_SPEED * work_leg_penalty * float(data.get("work_speed", 1.0)), delta, data)
        else:
            var evacuate_leg_penalty := 0.55 if data.get("fractures", []).has("left_leg") or data.get("fractures", []).has("right_leg") else 1.0
            _walk_npc(npc, data["target"], NPC_SPEED * 1.55 * evacuate_leg_penalty * float(data.get("work_speed", 1.0)), delta, data)

            if npc.global_position.distance_to(data["target"]) < 1.2:
                npc.velocity.x = 0.0
                npc.velocity.z = 0.0

                if not alarm_active:
                    data["state"] = "work"
                    data["target"] = data["home"]
                    data["wait"] = 3.0

        _animate_worker(data, npc, delta)
        worker_data[key] = data


func _walk_npc(npc: CharacterBody3D, target: Vector3, speed: float, delta: float, data: Dictionary) -> void:
    var flat := Vector3(
        target.x - npc.global_position.x,
        0,
        target.z - npc.global_position.z
    )

    if flat.length() > 0.25:
        var dir := flat.normalized()
        npc.velocity.x = dir.x * speed
        npc.velocity.z = dir.z * speed
        npc.rotation.y = atan2(-dir.x, -dir.z)
    else:
        npc.velocity.x = move_toward(npc.velocity.x, 0.0, speed * delta)
        npc.velocity.z = move_toward(npc.velocity.z, 0.0, speed * delta)

    if not npc.is_on_floor():
        npc.velocity.y -= 20.0 * delta
    else:
        npc.velocity.y = -0.4

    npc.move_and_slide()
    _snap_npc_to_ground(npc)
    if npc.is_on_floor():
        npc.velocity.y = -2.0


func _animate_worker(data: Dictionary, npc: CharacterBody3D, delta: float) -> void:
    var moving := Vector2(npc.velocity.x, npc.velocity.z).length() > 0.25
    var imported_animation := data.get("animation_player") as AnimationPlayer
    if imported_animation != null:
        var wanted := ""
        var wanted_key := "run" if moving and data["state"] == "evacuate" else "walk"
        if not moving:
            wanted_key = "idle"
        for clip_name in imported_animation.get_animation_list():
            var normalized := clip_name.to_lower()
            if normalized.contains(wanted_key):
                wanted = clip_name
                break
        if wanted != "":
            if imported_animation.current_animation != wanted:
                var clip := imported_animation.get_animation(wanted)
                clip.loop_mode = Animation.LOOP_LINEAR
                imported_animation.play(wanted)
        elif not moving and imported_animation.is_playing():
            imported_animation.stop()
        data["phase"] = float(data["phase"]) + delta
        npc.rotation.y += float(data["look_direction"]) * delta * 0.25
        return

    if bool(data.get("realistic_model", false)):
        data["phase"] = float(data["phase"]) + delta * (9.0 if moving else 1.5)
        var model_root := data.get("model_root") as Node3D
        if model_root != null:
            model_root.position.y = -0.875 + sin(float(data["phase"]) * (2.0 if moving else 1.0)) * (0.018 if moving else 0.006)
            model_root.rotation.z = sin(float(data["phase"])) * (0.025 if moving else 0.004)
        npc.rotation.y += float(data["look_direction"]) * delta * 0.25
        return

    var phase := float(data["phase"])

    if moving:
        phase += delta * (9.0 if data["state"] == "evacuate" else 6.0)
        var swing := sin(phase) * 0.55
        (data["left_arm"] as Node3D).rotation.x = swing
        (data["right_arm"] as Node3D).rotation.x = -swing
        (data["left_leg"] as Node3D).rotation.x = -swing
        (data["right_leg"] as Node3D).rotation.x = swing
    else:
        phase += delta * 1.5
        (data["left_arm"] as Node3D).rotation.x = move_toward(
            (data["left_arm"] as Node3D).rotation.x, 0.0, delta * 2.0)
        (data["right_arm"] as Node3D).rotation.x = move_toward(
            (data["right_arm"] as Node3D).rotation.x, 0.0, delta * 2.0)
        (data["left_leg"] as Node3D).rotation.x = move_toward(
            (data["left_leg"] as Node3D).rotation.x, 0.0, delta * 2.0)
        (data["right_leg"] as Node3D).rotation.x = move_toward(
            (data["right_leg"] as Node3D).rotation.x, 0.0, delta * 2.0)

    data["phase"] = phase
    var look := float(data["look_direction"])
    npc.rotation.y += look * delta * 0.25


func _nearest_safe_point(from: Vector3) -> Vector3:
    var exits := [
        Vector3(-34, 1, 30),
        Vector3(34, 1, 30),
        Vector3(-34, 1, -30),
        Vector3(34, 1, -30)
    ]

    var best: Vector3 = exits[0]
    for point in exits:
        if from.distance_to(point) < from.distance_to(best):
            best = point

    return best


func _trigger_alarm() -> void:
    alarm_active = true
    alarm_time = 12.0
    status_label.text = "ТРЕВОГА! СОТРУДНИКИ ЭВАКУИРУЮТСЯ"


func _clear_alarm() -> void:
    alarm_active = false
    alarm_time = 0.0
    status_label.text = "ИСПЫТАТЕЛЬНЫЙ ПОЛИГОН | СМЕНА ИДЁТ"


func _spawn_crate() -> void:
    if props.size() >= MAX_PROPS:
        var old: RigidBody3D = props.pop_front() as RigidBody3D
        if is_instance_valid(old):
            old.queue_free()

    var crate := RigidBody3D.new()
    crate.position = camera.global_position + -camera.global_basis.z * 3.0
    crate.position.y = maxf(crate.position.y, 1.0)
    crate.mass = 8.0

    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(0.8, 0.8, 0.8)
    mesh.mesh = box
    mesh.material_override = _material(Color(0.55, 0.34, 0.18))
    crate.add_child(mesh)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(0.8, 0.8, 0.8)
    collision.shape = shape
    crate.add_child(collision)

    add_child(crate)
    props.append(crate)


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < get_viewport().size.x * 0.42 and move_finger == -1:
                move_finger = event.index
                _set_joystick(event.position)
            elif look_finger == -1:
                look_finger = event.index
                last_look = event.position
        else:
            if event.index == move_finger:
                move_finger = -1
                move_vector = Vector2.ZERO
                joystick_knob.position = Vector2(45, 45)

            if event.index == look_finger:
                look_finger = -1

    elif event is InputEventScreenDrag:
        if event.index == move_finger:
            _set_joystick(event.position)
        elif event.index == look_finger:
            _look(event.position - last_look)
            last_look = event.position

    elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _look(event.relative)


func _set_joystick(screen_pos: Vector2) -> void:
    var center := joystick.global_position + Vector2(71, 71)
    var offset := screen_pos - center

    if offset.length() > 48.0:
        offset = offset.normalized() * 48.0

    move_vector = Vector2(offset.x / 48.0, offset.y / 48.0)
    joystick_knob.position = Vector2(45, 45) + offset


func _look(delta: Vector2) -> void:
    yaw -= delta.x * LOOK_SENS
    pitch = clampf(pitch - delta.y * LOOK_SENS, -1.25, 1.25)
    player.rotation.y = yaw
    pitch_pivot.rotation.x = pitch


func _update_ammo_ui() -> void:
    if ammo_label != null:
        ammo_label.text = "%s  %02d / %03d" % [weapon_names[weapon_index], magazine_ammo, reserve_ammo]


func _fire_weapon() -> void:
    if is_reloading or fire_cooldown > 0.0:
        return
    if magazine_ammo <= 0:
        _reload_weapon()
        return
    magazine_ammo -= 1
    fire_cooldown = [0.12, 0.075, 0.72, 0.19][weapon_index]
    _perform_shot_raycast()
    var recoil_factor := [1.0, 0.68, 1.8, 1.25][weapon_index]
    recoil_pitch = minf(recoil_pitch + (0.035 if is_aiming else 0.065) * recoil_factor, 0.22)
    recoil_yaw += randf_range(-0.012, 0.012)
    if weapon_holder != null:
        weapon_holder.position.y -= 0.045
        weapon_holder.position.z += 0.035
        weapon_holder.rotation.x -= 0.035
    if weapon_muzzle_flash != null:
        weapon_muzzle_flash.visible = true
    if weapon_flash_light != null:
        weapon_flash_light.visible = true
    muzzle_flash_time = 0.055
    if weapon_bolt != null:
        weapon_bolt.position.x = -0.045
    _update_ammo_ui()


func _perform_shot_raycast() -> void:
    var query := PhysicsRayQueryParameters3D.create(
        camera.global_position,
        camera.global_position + -camera.global_basis.z * 100.0
    )
    query.exclude = [player.get_rid()]
    query.collision_mask = 5
    query.collide_with_areas = true
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return

    var collider := hit.get("collider") as Node
    if collider == null:
        return
    if collider is StaticBody3D and str(collider.name).begins_with("TargetPanel_"):
        target_hits += 1
        status_label.text = "ПОЛИГОН | ПОПАДАНИЙ ПО МИШЕНЯМ: %d" % target_hits
        _spawn_hit_effect(hit.get("position", Vector3.ZERO), hit.get("normal", Vector3.UP))
        return
    var npc := collider as CharacterBody3D
    if npc == null:
        npc = collider.get_parent() as CharacterBody3D
    if npc == null or not workers.has(npc):
        return

    var key := npc.get_instance_id()
    var data: Dictionary = worker_data[key]
    if bool(data.get("downed", false)):
        return

    var part := str(collider.get_meta("body_part", "torso"))
    var damage := 28.0
    if part == "head":
        damage = 55.0
    elif part == "torso":
        damage = 34.0
    elif part.ends_with("leg"):
        damage = 22.0
    else:
        damage = 18.0
    damage *= weapon_damage_scale

    last_hit_npc = npc
    var organs: Dictionary = data.get("organs", {})
    if part == "head":
        organs["brain"] = maxf(0.0, float(organs.get("brain", 100.0)) - damage * 0.8)
    elif part == "torso":
        organs["lungs"] = maxf(0.0, float(organs.get("lungs", 100.0)) - damage * 0.35)
        organs["heart"] = maxf(0.0, float(organs.get("heart", 100.0)) - damage * 0.18)
        organs["liver"] = maxf(0.0, float(organs.get("liver", 100.0)) - damage * 0.2)
    data["organs"] = organs
    _spawn_hit_effect(hit.get("position", npc.global_position), hit.get("normal", Vector3.UP))
    _refresh_injury_panel()
    var parts: Dictionary = data.get("part_health", {})
    parts[part] = maxf(0.0, float(parts.get(part, 100.0)) - damage)
    data["part_health"] = parts
    data["health"] = maxf(0.0, float(data.get("health", 100.0)) - damage * 0.65)
    data["pain"] = minf(100.0, float(data.get("pain", 0.0)) + damage * 0.8)

    var bleed_rate := 0.0
    if part == "head" or part == "torso":
        bleed_rate = 1.8
    else:
        bleed_rate = 0.8
    data["bleeding"] = minf(12.0, float(data.get("bleeding", 0.0)) + bleed_rate)

    if part.ends_with("arm") or part.ends_with("leg"):
        var fractures: Array = data.get("fractures", [])
        if not fractures.has(part):
            fractures.append(part)
        data["fractures"] = fractures

    if part == "head":
        data["consciousness"] = maxf(0.0, float(data.get("consciousness", 100.0)) - 42.0)
    elif part == "torso":
        data["consciousness"] = maxf(0.0, float(data.get("consciousness", 100.0)) - 12.0)

    var hp_label := data.get("health_label") as Label3D
    if hp_label != null:
        hp_label.visible = true
        hp_label.text = "HP %d | КРОВЬ %d%%" % [int(data["health"]), int(data["blood_volume"])]

    if float(data["health"]) <= 0.0 or float(data["consciousness"]) <= 0.0:
        data["downed"] = true
        data["state"] = "downed"
        npc.velocity = Vector3.ZERO
        npc.rotation.x = deg_to_rad(82.0)
        npc.position.y = 0.25
        _spawn_ragdoll(npc, data)

    worker_data[key] = data

func _damage_player(amount: float) -> void:
    if player_health <= 0.0:
        return

    player_health = maxf(0.0, player_health - amount)
    player_injuries["torso"] = maxf(0.0, float(player_injuries["torso"]) - amount * 0.7)
    player_pain = minf(100.0, player_pain + amount * 0.6)
    if amount > 12.0:
        player_bleeding = minf(10.0, player_bleeding + amount * 0.025)
    if amount > 24.0 and not player_fractures.has("left_leg"):
        player_fractures.append("left_leg")
    player_blood = maxf(0.0, player_blood - player_bleeding * 0.016)
    _refresh_injury_panel()
    if health_label != null:
        health_label.text = "ЗДОРОВЬЕ %d / 100" % int(player_health)
    if health_bar != null:
        health_bar.value = player_health
    if player_health <= 0.0 and status_label != null:
        status_label.text = "ИГРОК ВЫВЕДЕН ИЗ СТРОЯ — ПЕРЕЗАПУСТИ УРОВЕНЬ"


func _spawn_hit_effect(point: Vector3, normal: Vector3) -> void:
    var mark := MeshInstance3D.new()
    var sphere := SphereMesh.new()
    sphere.radius = 0.055
    sphere.height = 0.11
    mark.mesh = sphere
    mark.material_override = _material(Color(0.42, 0.035, 0.025))
    mark.global_position = point + normal * 0.025
    add_child(mark)
    get_tree().create_timer(8.0).timeout.connect(mark.queue_free)


func _spawn_ragdoll(npc: CharacterBody3D, data: Dictionary) -> void:
    if bool(data.get("ragdolled", false)):
        return
    data["ragdolled"] = true
    for child in npc.get_children():
        if child is MeshInstance3D or child is Node3D and child.name in ["left_arm", "right_arm", "left_leg", "right_leg"]:
            child.visible = false
    var pieces := [
        {"name":"Torso", "offset":Vector3(0,1.15,0), "radius":0.29, "height":0.78, "mass":8.0},
        {"name":"Head", "offset":Vector3(0,1.78,0), "radius":0.17, "height":0.34, "mass":3.0},
        {"name":"LeftArm", "offset":Vector3(-0.37,1.45,0), "radius":0.10, "height":0.62, "mass":2.0},
        {"name":"RightArm", "offset":Vector3(0.37,1.45,0), "radius":0.10, "height":0.62, "mass":2.0},
        {"name":"LeftLeg", "offset":Vector3(-0.14,0.55,0), "radius":0.12, "height":0.70, "mass":4.0},
        {"name":"RightLeg", "offset":Vector3(0.14,0.55,0), "radius":0.12, "height":0.70, "mass":4.0}
    ]
    for piece in pieces:
        var body := RigidBody3D.new()
        body.name = "Ragdoll_" + piece["name"]
        body.mass = piece["mass"]
        body.global_position = npc.global_position + piece["offset"]
        body.collision_layer = 1
        body.collision_mask = 1
        var mesh := MeshInstance3D.new()
        var capsule_mesh := CapsuleMesh.new()
        capsule_mesh.radius = piece["radius"]
        capsule_mesh.height = piece["height"]
        mesh.mesh = capsule_mesh
        mesh.material_override = _material(Color(0.34, 0.39, 0.42) if piece["name"] != "Head" else Color(0.72, 0.56, 0.43))
        body.add_child(mesh)
        var shape_node := CollisionShape3D.new()
        var shape := CapsuleShape3D.new()
        shape.radius = piece["radius"]
        shape.height = piece["height"]
        shape_node.shape = shape
        body.add_child(shape_node)
        add_child(body)
        body.apply_central_impulse(Vector3(randf_range(-1.4,1.4), randf_range(0.5,2.0), randf_range(-1.4,1.4)))
    npc.collision_layer = 0
    npc.collision_mask = 0
    npc.visible = false


func _toggle_injury_panel() -> void:
    injury_panel_open = not injury_panel_open
    injury_panel.visible = injury_panel_open
    _refresh_injury_panel()


func _refresh_injury_panel() -> void:
    if injury_text == null:
        return
    if last_hit_npc != null and is_instance_valid(last_hit_npc) and worker_data.has(last_hit_npc.get_instance_id()):
        var data: Dictionary = worker_data[last_hit_npc.get_instance_id()]
        var parts: Dictionary = data.get("part_health", {})
        var organs: Dictionary = data.get("organs", {})
        injury_text.text = "ОСМОТР NPC\nГолова: %d%%  Корпус: %d%%\nЛевая рука: %d%%\nПравая рука: %d%%\nЛевая нога: %d%%\nПравая нога: %d%%\nКровь: %d%%  Сознание: %d%%\nМозг: %d%%  Лёгкие: %d%%\nСердце: %d%%  Печень: %d%%\nКровотечение: %.1f" % [int(parts.get("head",100)), int(parts.get("torso",100)), int(parts.get("left_arm",100)), int(parts.get("right_arm",100)), int(parts.get("left_leg",100)), int(parts.get("right_leg",100)), int(data.get("blood_volume",100)), int(data.get("consciousness",100)), int(organs.get("brain",100)), int(organs.get("lungs",100)), int(organs.get("heart",100)), int(organs.get("liver",100)), float(data.get("bleeding",0.0))]
    else:
        injury_text.text = "ОСМОТР ИГРОКА\nЗдоровье: %d / 100\nКровь: %d%%\nБоль: %d%%\nКровотечение: %.1f\nПереломы: %s\nАптечки: %d" % [int(player_health), int(player_blood), int(player_pain), player_bleeding, ", ".join(player_fractures), medkits]


func _use_medkit() -> void:
    if medkits <= 0:
        status_label.text = "АПТЕЧЕК НЕ ОСТАЛОСЬ"
        return
    medkits -= 1
    if last_hit_npc != null and is_instance_valid(last_hit_npc) and worker_data.has(last_hit_npc.get_instance_id()):
        var key := last_hit_npc.get_instance_id()
        var data: Dictionary = worker_data[key]
        data["bleeding"] = maxf(0.0, float(data.get("bleeding",0.0)) - 4.0)
        data["blood_volume"] = minf(100.0, float(data.get("blood_volume",100.0)) + 18.0)
        data["health"] = minf(100.0, float(data.get("health",100.0)) + 25.0)
        data["consciousness"] = minf(100.0, float(data.get("consciousness",100.0)) + 12.0)
        data["pain"] = maxf(0.0, float(data.get("pain",0.0)) - 35.0)
        if not bool(data.get("ragdolled", false)) and float(data["health"]) > 0.0 and float(data["consciousness"]) > 0.0:
            data["downed"] = false
            data["state"] = "work"
            data["target"] = data["home"]
        worker_data[key] = data
    else:
        player_health = minf(100.0, player_health + 30.0)
        player_blood = minf(100.0, player_blood + 15.0)
        player_bleeding = maxf(0.0, player_bleeding - 3.0)
        player_pain = maxf(0.0, player_pain - 30.0)
        if health_label != null:
            health_label.text = "ЗДОРОВЬЕ %d / 100" % int(player_health)
        if health_bar != null:
            health_bar.value = player_health
    status_label.text = "ОКАЗАНА ПЕРВАЯ ПОМОЩЬ | АПТЕЧЕК: %d" % medkits
    _refresh_injury_panel()


func _reload_weapon() -> void:
    if is_reloading or magazine_ammo >= weapon_mag_capacity or reserve_ammo <= 0:
        return
    is_aiming = false
    is_reloading = true
    reload_time = reload_duration


func _set_aiming(enabled: bool) -> void:
    if is_reloading:
        is_aiming = false
        return
    is_aiming = enabled


func _weapon_box(parent: Node3D, part_name: String, local_pos: Vector3, dimensions: Vector3, tint: Color) -> void:
    var part := MeshInstance3D.new()
    part.name = part_name
    var shape := BoxMesh.new()
    shape.size = dimensions
    part.mesh = shape
    part.material_override = _material(tint)
    part.position = local_pos
    parent.add_child(part)


func _weapon_cylinder(parent: Node3D, part_name: String, local_pos: Vector3, radius: float, length: float, tint: Color) -> void:
    var part := MeshInstance3D.new()
    part.name = part_name
    var shape := CylinderMesh.new()
    shape.top_radius = radius
    shape.bottom_radius = radius
    shape.height = length
    shape.radial_segments = 16
    part.mesh = shape
    part.material_override = _material(tint)
    part.position = local_pos
    part.rotation.x = PI * 0.5
    parent.add_child(part)


func _attach_weapon_model() -> void:
    # Original procedural first-person rifle. No external GLB is loaded.
    weapon_holder = Node3D.new()
    weapon_holder.name = "Original_AR15_Visual"
    weapon_holder.position = weapon_rest_position
    camera.add_child(weapon_holder)

    var receiver := [Color(0.105, 0.12, 0.13), Color(0.075, 0.09, 0.10), Color(0.16, 0.14, 0.11), Color(0.12, 0.13, 0.14)][weapon_index]
    var polymer := [Color(0.075, 0.085, 0.08), Color(0.045, 0.055, 0.06), Color(0.20, 0.17, 0.12), Color(0.07, 0.075, 0.08)][weapon_index]
    var metal := Color(0.24, 0.26, 0.25)
    var sight_glass := Color(0.18, 0.34, 0.31)
    var barrel_scale := [1.0, 0.72, 0.66, 1.28][weapon_index]

    _weapon_box(weapon_holder, "UpperReceiver", Vector3(0, 0, -0.28), Vector3(0.17, 0.15, 0.42), receiver)
    _weapon_box(weapon_holder, "LowerReceiver", Vector3(0, -0.105, -0.25), Vector3(0.16, 0.12, 0.34), metal)
    _weapon_box(weapon_holder, "Handguard", Vector3(0, 0.005, -0.58 * barrel_scale), Vector3(0.19, 0.17, 0.43 * barrel_scale), polymer)
    _weapon_box(weapon_holder, "StockTube", Vector3(0, 0.015, 0.055), Vector3(0.095, 0.095, 0.25), metal)
    _weapon_box(weapon_holder, "ShoulderStock", Vector3(0, 0.015, 0.22), Vector3(0.14, 0.22, 0.25), polymer)
    _weapon_box(weapon_holder, "StockPad", Vector3(0, 0.015, 0.35), Vector3(0.15, 0.23, 0.035), metal)
    _weapon_box(weapon_holder, "PistolGrip", Vector3(0, -0.245, -0.18), Vector3(0.105, 0.27, 0.13), polymer)
    weapon_magazine = Node3D.new()
    weapon_magazine.name = "DetachableMagazine"
    weapon_magazine.position = Vector3(0, -0.29, -0.39)
    weapon_holder.add_child(weapon_magazine)
    _weapon_box(weapon_magazine, "MagazineBody", Vector3.ZERO, Vector3(0.12, 0.34, 0.17), metal)
    _weapon_box(weapon_magazine, "MagazineFloorplate", Vector3(0, -0.175, 0), Vector3(0.13, 0.035, 0.18), polymer)
    _weapon_cylinder(weapon_holder, "Barrel", Vector3(0, 0.015, -0.91 * barrel_scale), 0.027 if weapon_index != 2 else 0.043, 0.55 * barrel_scale, metal)
    _weapon_cylinder(weapon_holder, "Muzzle", Vector3(0, 0.015, -1.19 * barrel_scale), 0.038 if weapon_index != 2 else 0.052, 0.075, receiver)
    if weapon_index == 1:
        _weapon_box(weapon_holder, "PDW_Foregrip", Vector3(0, -0.16, -0.55), Vector3(0.08, 0.20, 0.10), polymer)
        _weapon_cylinder(weapon_holder, "PDW_Suppressor", Vector3(0, 0.015, -1.30), 0.045, 0.22, metal)
    elif weapon_index == 2:
        _weapon_cylinder(weapon_holder, "Shotgun_Tube", Vector3(0, -0.12, -0.67), 0.035, 0.62, metal)
        _weapon_box(weapon_holder, "Shotgun_Pump", Vector3(0, -0.10, -0.60), Vector3(0.20, 0.12, 0.24), polymer)
    elif weapon_index == 3:
        _weapon_cylinder(weapon_holder, "DMR_Scope", Vector3(0, 0.24, -0.30), 0.055, 0.30, metal)
        _weapon_cylinder(weapon_holder, "DMR_ScopeLens", Vector3(0, 0.24, -0.14), 0.06, 0.025, sight_glass)
    _weapon_box(weapon_holder, "TopRail", Vector3(0, 0.105, -0.43), Vector3(0.075, 0.025, 0.66), metal)
    _weapon_box(weapon_holder, "FrontSight", Vector3(0, 0.17, -0.77), Vector3(0.035, 0.12, 0.045), metal)
    _weapon_box(weapon_holder, "RearSight", Vector3(0, 0.17, -0.12), Vector3(0.09, 0.08, 0.055), metal)
    _weapon_box(weapon_holder, "OpticBody", Vector3(0, 0.205, -0.29), Vector3(0.12, 0.12, 0.16), receiver)
    _weapon_box(weapon_holder, "OpticLens", Vector3(0, 0.207, -0.205), Vector3(0.085, 0.075, 0.012), sight_glass)
    _weapon_box(weapon_holder, "ChargingHandle", Vector3(0, 0.105, -0.08), Vector3(0.12, 0.025, 0.08), metal)
    _weapon_box(weapon_holder, "TriggerGuard", Vector3(0, -0.19, -0.29), Vector3(0.09, 0.035, 0.12), metal)

    # Small side details make the silhouette read clearly at phone resolution.
    _weapon_box(weapon_holder, "BoltCatch", Vector3(0.091, -0.015, -0.22), Vector3(0.018, 0.075, 0.09), metal)
    _weapon_box(weapon_holder, "Selector", Vector3(0.092, -0.075, -0.14), Vector3(0.025, 0.025, 0.075), metal)
    _weapon_box(weapon_holder, "HandguardRailLeft", Vector3(-0.102, 0.005, -0.58), Vector3(0.025, 0.07, 0.37), metal)
    _weapon_box(weapon_holder, "HandguardRailRight", Vector3(0.102, 0.005, -0.58), Vector3(0.025, 0.07, 0.37), metal)
    # Receiver details, ejection-port cover, forward assist and sling points.
    _weapon_box(weapon_holder, "EjectionPort", Vector3(0.092, 0.025, -0.34), Vector3(0.012, 0.055, 0.16), Color(0.035, 0.04, 0.04))
    _weapon_box(weapon_holder, "EjectionPortCover", Vector3(0.101, 0.027, -0.34), Vector3(0.012, 0.065, 0.18), metal)
    _weapon_cylinder(weapon_holder, "ForwardAssist", Vector3(0.105, 0.025, -0.16), 0.025, 0.035, metal)
    _weapon_box(weapon_holder, "Trigger", Vector3(0, -0.235, -0.29), Vector3(0.018, 0.075, 0.025), metal)
    _weapon_box(weapon_holder, "MagazineWell", Vector3(0, -0.20, -0.39), Vector3(0.15, 0.10, 0.18), receiver)
    _weapon_box(weapon_holder, "SlingMountFront", Vector3(0.105, -0.02, -0.68), Vector3(0.025, 0.045, 0.06), metal)
    _weapon_box(weapon_holder, "SlingMountRear", Vector3(0.075, 0.015, 0.10), Vector3(0.035, 0.05, 0.07), metal)
    # Repeating short rail slots make the handguard read less like a plain box.
    for slot in range(7):
        var z := -0.42 - float(slot) * 0.045
        _weapon_box(weapon_holder, "RailSlot_%02d" % slot, Vector3(0, 0.095, z), Vector3(0.105, 0.012, 0.012), metal)
    weapon_bolt = Node3D.new()
    weapon_bolt.name = "ChargingBolt"
    weapon_bolt.position = Vector3.ZERO
    weapon_holder.add_child(weapon_bolt)
    _weapon_box(weapon_bolt, "BoltHandle", Vector3(0.105, 0.075, -0.08), Vector3(0.035, 0.035, 0.10), metal)
    _weapon_box(weapon_bolt, "BoltCarrierDetail", Vector3(0, 0.075, -0.19), Vector3(0.09, 0.025, 0.12), metal)

    weapon_muzzle_flash = MeshInstance3D.new()
    weapon_muzzle_flash.name = "MuzzleFlash"
    var flash_mesh := SphereMesh.new()
    flash_mesh.radius = 0.075
    flash_mesh.height = 0.15
    weapon_muzzle_flash.mesh = flash_mesh
    weapon_muzzle_flash.material_override = _material(Color(1.0, 0.68, 0.18))
    weapon_muzzle_flash.position = Vector3(0, 0.015, -1.23)
    weapon_muzzle_flash.visible = false
    weapon_holder.add_child(weapon_muzzle_flash)

    weapon_flash_light = OmniLight3D.new()
    weapon_flash_light.name = "MuzzleFlashLight"
    weapon_flash_light.position = Vector3(0, 0.015, -1.22)
    weapon_flash_light.light_color = Color(1.0, 0.66, 0.25)
    weapon_flash_light.light_energy = 2.2
    weapon_flash_light.omni_range = 3.0
    weapon_flash_light.visible = false
    weapon_holder.add_child(weapon_flash_light)


func _animate_weapon_reload(progress: float) -> void:
    if weapon_holder == null:
        return
    # Lower and cant the rifle while the magazine is changed.
    weapon_holder.position = weapon_rest_position + Vector3(0.0, -0.18 * sin(progress * PI), 0.0)
    weapon_holder.rotation = Vector3(0.28 * sin(progress * PI), 0.0, -0.10 * sin(progress * PI))

    if weapon_magazine != null:
        if progress < 0.22:
            var eject := progress / 0.22
            weapon_magazine.position = Vector3(0, -0.29 - eject * 0.34, -0.39)
            weapon_magazine.visible = true
        elif progress < 0.48:
            weapon_magazine.visible = false
        elif progress < 0.72:
            var insert := (progress - 0.48) / 0.24
            weapon_magazine.visible = true
            weapon_magazine.position = Vector3(0, -0.63 + insert * 0.34, -0.39)
        else:
            weapon_magazine.visible = true
            weapon_magazine.position = Vector3(0, -0.29, -0.39)

    if weapon_bolt != null:
        var bolt_motion := 0.0
        if progress > 0.76 and progress < 0.91:
            bolt_motion = -0.055 * sin(((progress - 0.76) / 0.15) * PI)
        weapon_bolt.position.x = bolt_motion

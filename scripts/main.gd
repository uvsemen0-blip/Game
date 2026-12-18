
extends Node3D

# Pocket Physics Sandbox — active test range
# Godot 4.3

const WALK_SPEED := 4.8
const LOOK_SENS := 0.004
const MAX_PROPS := 28
const NPC_SPEED := 2.0

var player: CharacterBody3D
var camera: Camera3D
var pitch_pivot: Node3D
var move_vector := Vector2.ZERO
var look_finger := -1
var move_finger := -1
var last_look := Vector2.ZERO
var yaw := 0.0
var pitch := -0.08
var props: Array[RigidBody3D] = []
var workers: Array[CharacterBody3D] = []
var worker_data: Dictionary = {}
var alarm_active := false
var alarm_time := 0.0
var status_label: Label
var joystick: Control
var joystick_knob: Control


func _ready() -> void:
    _make_environment()
    _make_site()
    _make_player()
    _make_workers()
    _make_ui()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _make_environment() -> void:
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY

    var sky := Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color(0.20, 0.34, 0.48)
    sky_mat.sky_horizon_color = Color(0.72, 0.78, 0.80)
    sky_mat.ground_bottom_color = Color(0.20, 0.24, 0.22)
    sky_mat.ground_horizon_color = Color(0.48, 0.52, 0.49)
    sky.sky_material = sky_mat
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.68, 0.72, 0.76)
    env.ambient_light_energy = 0.75
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world_env.environment = env
    add_child(world_env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -28, 0)
    sun.light_energy = 1.15
    sun.shadow_enabled = false
    add_child(sun)


func _make_site() -> void:
    _static_box("Асфальт", Vector3(0, -0.25, 0), Vector3(90, 0.5, 90), Color(0.22, 0.25, 0.25))
    _static_box("Дорожная полоса", Vector3(0, 0.015, 0), Vector3(9, 0.03, 76), Color(0.30, 0.32, 0.31))

    for z in range(-32, 34, 8):
        _static_box("Разметка", Vector3(0, 0.04, float(z)), Vector3(0.18, 0.025, 3.2), Color(0.88, 0.83, 0.55))

    for x in range(-40, 41, 4):
        _static_box("Секция ограждения", Vector3(float(x), 1.25, -40), Vector3(3.8, 2.5, 0.12), Color(0.30, 0.36, 0.34))
        _static_box("Секция ограждения", Vector3(float(x), 1.25, 40), Vector3(3.8, 2.5, 0.12), Color(0.30, 0.36, 0.34))

    for z in range(-36, 37, 4):
        _static_box("Боковое ограждение", Vector3(-40, 1.25, float(z)), Vector3(0.12, 2.5, 3.8), Color(0.30, 0.36, 0.34))
        _static_box("Боковое ограждение", Vector3(40, 1.25, float(z)), Vector3(0.12, 2.5, 3.8), Color(0.30, 0.36, 0.34))

    _building("КПП", Vector3(-25, 0, 26), Vector3(9, 4.2, 7), Color(0.63, 0.66, 0.63))
    _static_box("Шлагбаум", Vector3(-16, 1.8, 26), Vector3(8, 0.18, 0.22), Color(0.88, 0.72, 0.16))

    _building("Главный ангар", Vector3(23, 0, -23), Vector3(24, 8, 18), Color(0.48, 0.53, 0.54))
    _static_box("Ворота ангара", Vector3(23, 2.4, -13.8), Vector3(9, 4.8, 0.25), Color(0.20, 0.26, 0.29))

    _building("Склад", Vector3(-25, 0, -20), Vector3(14, 5, 12), Color(0.58, 0.57, 0.49))
    _building("Диспетчерская", Vector3(24, 0, 22), Vector3(13, 5, 10), Color(0.65, 0.68, 0.66))

    _static_box("Испытательная плита", Vector3(0, 0.08, -22), Vector3(27, 0.16, 20), Color(0.43, 0.45, 0.44))

    for i in range(5):
        _static_box("Бетонный барьер", Vector3(-10 + i * 5, 0.55, -28), Vector3(2.4, 1.1, 0.65), Color(0.58, 0.57, 0.50))

    _static_box("Пандус", Vector3(0, 0.35, -8), Vector3(5, 0.7, 3), Color(0.42, 0.45, 0.44))

    for p in [Vector3(-12, 0.8, 12), Vector3(12, 0.8, 12), Vector3(-13, 0.8, -8), Vector3(13, 0.8, -8)]:
        _static_box("Защитный блок", p, Vector3(2.0, 1.6, 1.2), Color(0.55, 0.55, 0.49))


func _building(n: String, pos: Vector3, size: Vector3, color: Color) -> void:
    _static_box(n, pos + Vector3(0, size.y * 0.5, 0), size, color)
    _static_box(n + " крыша", pos + Vector3(0, size.y + 0.12, 0), Vector3(size.x + 0.4, 0.24, size.z + 0.4), Color(0.25, 0.30, 0.32))


func _static_box(n: String, pos: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.name = n
    body.position = pos

    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    mesh.material_override = _material(color)
    body.add_child(mesh)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collision.shape = shape
    body.add_child(collision)

    add_child(body)


func _make_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Игрок"
    player.position = Vector3(0, 1.0, 29)

    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.8
    collision.shape = capsule
    player.add_child(collision)
    add_child(player)

    pitch_pivot = Node3D.new()
    pitch_pivot.position.y = 0.68
    player.add_child(pitch_pivot)

    camera = Camera3D.new()
    camera.current = true
    camera.fov = 78.0
    camera.near = 0.05
    pitch_pivot.add_child(camera)


func _make_workers() -> void:
    var starts := [
        Vector3(-23, 1, 19),
        Vector3(-18, 1, -18),
        Vector3(20, 1, -8),
        Vector3(17, 1, 18),
        Vector3(25, 1, -27),
        Vector3(-5, 1, 8)
    ]

    for i in range(starts.size()):
        var npc := CharacterBody3D.new()
        npc.name = "Сотрудник_%02d" % (i + 1)
        npc.position = starts[i]

        var col := CollisionShape3D.new()
        var cap := CapsuleShape3D.new()
        cap.radius = 0.30
        cap.height = 1.7
        col.shape = cap
        npc.add_child(col)

        var body := MeshInstance3D.new()
        var body_mesh := CapsuleMesh.new()
        body_mesh.radius = 0.30
        body_mesh.height = 1.7
        body.mesh = body_mesh
        body.position.y = 0.85
        body.material_override = _material([Color(0.22, 0.38, 0.52), Color(0.55, 0.48, 0.28), Color(0.28, 0.42, 0.32)][i % 3])
        npc.add_child(body)

        var head := MeshInstance3D.new()
        var head_mesh := SphereMesh.new()
        head_mesh.radius = 0.19
        head_mesh.height = 0.38
        head.mesh = head_mesh
        head.position.y = 1.72
        head.material_override = _material(Color(0.72, 0.56, 0.43))
        npc.add_child(head)

        add_child(npc)
        workers.append(npc)

        worker_data[npc.get_instance_id()] = {
            "state": "work",
            "target": _random_waypoint(starts[i]),
            "wait": randf_range(1.0, 4.0),
            "home": starts[i]
        }


func _random_waypoint(origin: Vector3) -> Vector3:
    var offsets := [
        Vector3(5, 0, 0),
        Vector3(-5, 0, 0),
        Vector3(0, 0, 5),
        Vector3(0, 0, -5)
    ]

    var result: Vector3 = origin + offsets[randi() % offsets.size()]
    result.x = clampf(result.x, -32, 32)
    result.z = clampf(result.z, -32, 32)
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
    spawn_btn.anchor_left = 1.0
    spawn_btn.anchor_right = 1.0
    spawn_btn.pressed.connect(_spawn_crate_in_front)

    var alarm_btn := _button(root, "ТРЕВОГА", Vector2(-142, -132), Vector2(126, 48))
    alarm_btn.anchor_left = 1.0
    alarm_btn.anchor_right = 1.0
    alarm_btn.pressed.connect(_trigger_alarm)

    var reset_btn := _button(root, "СБРОС", Vector2(-142, -74), Vector2(126, 42))
    reset_btn.anchor_left = 1.0
    reset_btn.anchor_right = 1.0
    reset_btn.pressed.connect(_clear_alarm)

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


func _material(color: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = 0.82
    return m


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

    player.move_and_slide()

    if alarm_active:
        alarm_time -= delta
        if alarm_time <= 0.0:
            alarm_active = false
            status_label.text = "ИСПЫТАТЕЛЬНЫЙ ПОЛИГОН | ТРЕВОГА СНЯТА"

    _update_workers(delta)


func _update_workers(delta: float) -> void:
    for npc in workers:
        if not is_instance_valid(npc):
            continue

        var key := npc.get_instance_id()
        var data: Dictionary = worker_data[key]
        var distance := npc.global_position.distance_to(player.global_position)
        var state: String = data["state"]

        if alarm_active or distance < 5.0:
            if state != "evacuate":
                data["state"] = "evacuate"
                data["target"] = _nearest_safe_point(npc.global_position)
                data["wait"] = 0.0
        elif state == "evacuate" and not alarm_active:
            data["state"] = "work"
            data["target"] = data["home"]
            data["wait"] = 2.0

        state = data["state"]

        if state == "work":
            data["wait"] = float(data["wait"]) - delta
            var target: Vector3 = data["target"]

            if npc.global_position.distance_to(target) < 1.0 or float(data["wait"]) <= 0.0:
                data["target"] = _random_waypoint(npc.global_position)
                data["wait"] = randf_range(2.0, 5.0)
                target = data["target"]

            _walk_npc(npc, target, NPC_SPEED, delta)
        else:
            _walk_npc(npc, data["target"], NPC_SPEED * 1.55, delta)

            if npc.global_position.distance_to(data["target"]) < 1.2:
                npc.velocity.x = 0.0
                npc.velocity.z = 0.0

                if not alarm_active:
                    data["state"] = "work"
                    data["target"] = data["home"]
                    data["wait"] = 3.0

        worker_data[key] = data


func _walk_npc(npc: CharacterBody3D, target: Vector3, speed: float, delta: float) -> void:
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


func _spawn_crate_in_front() -> void:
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

extends Node3D

# Pocket Physics Sandbox — mobile-first prototype.
# Uses primitive meshes and a small active-object budget for good phone performance.

const MAX_OBJECTS := 36
const WALK_SPEED := 5.2
const LOOK_SENS := 0.003

var player: CharacterBody3D
var camera_pivot: Node3D
var camera: Camera3D
var objects: Array[Node3D] = []
var move_vector := Vector2.ZERO
var look_touch := -1
var move_touch := -1
var last_look := Vector2.ZERO
var yaw := 0.0
var pitch := -0.12
var spawn_index := 0
var status_label: Label
var joystick_base: Control
var joystick_knob: Control
var fire_button: Button
var spawn_button: Button
var reset_button: Button
var touch_points := {}

func _ready() -> void:
    _make_world()
    _make_player()
    _make_ui()
    _spawn_dummy(Vector3(0, 1.0, -5))
    _spawn_crate(Vector3(2, 0.7, -4))
    _spawn_crate(Vector3(-2, 0.7, -4))
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _make_world() -> void:
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color(0.12, 0.20, 0.30)
    sky_mat.sky_horizon_color = Color(0.48, 0.56, 0.62)
    sky_mat.ground_bottom_color = Color(0.08, 0.09, 0.11)
    sky_mat.ground_horizon_color = Color(0.35, 0.39, 0.42)
    sky.sky_material = sky_mat
    e.sky = sky
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.62, 0.68, 0.75)
    e.ambient_light_energy = 0.7
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.environment = e
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -32, 0)
    sun.light_energy = 1.15
    sun.shadow_enabled = false # Mobile performance
    add_child(sun)

    _static_box("Floor", Vector3(0, -0.25, 0), Vector3(36, 0.5, 36), Color(0.20, 0.24, 0.27))
    _static_box("BackWall", Vector3(0, 3, -18), Vector3(36, 6, 0.5), Color(0.15, 0.20, 0.24))
    _static_box("LeftWall", Vector3(-18, 3, 0), Vector3(0.5, 6, 36), Color(0.15, 0.20, 0.24))
    _static_box("RightWall", Vector3(18, 3, 0), Vector3(0.5, 6, 36), Color(0.15, 0.20, 0.24))
    # A few simple low-poly pillars make the test room readable.
    for p in [Vector3(-7, 1.5, -7), Vector3(7, 1.5, -7), Vector3(-7, 1.5, 7), Vector3(7, 1.5, 7)]:
        _static_box("Pillar", p, Vector3(0.7, 3, 0.7), Color(0.28, 0.33, 0.36))

func _static_box(n: String, pos: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.name = n
    body.position = pos
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    mesh.material_override = _mat(color)
    body.add_child(mesh)
    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = size
    shape.shape = box_shape
    body.add_child(shape)
    add_child(body)

func _make_player() -> void:
    player = CharacterBody3D.new()
    player.position = Vector3(0, 1.1, 5)
    var capsule := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.34
    cap.height = 1.8
    capsule.shape = cap
    capsule.position.y = 0.9
    player.add_child(capsule)
    var body_mesh := MeshInstance3D.new()
    var cm := CapsuleMesh.new()
    cm.radius = 0.34
    cm.height = 1.8
    body_mesh.mesh = cm
    body_mesh.position.y = 0.9
    body_mesh.material_override = _mat(Color(0.18, 0.62, 0.82))
    player.add_child(body_mesh)
    camera_pivot = Node3D.new()
    camera_pivot.position.y = 1.55
    player.add_child(camera_pivot)
    camera = Camera3D.new()
    camera.position = Vector3(0, 0.25, 4.2)
    camera.current = true
    camera_pivot.add_child(camera)
    add_child(player)

func _make_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var root_ui := Control.new()
    root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root_ui.mouse_filter = Control.MOUSE_FILTER_PASS
    layer.add_child(root_ui)

    status_label = Label.new()
    status_label.text = "POCKET PHYSICS  •  ПЕСОЧНИЦА"
    status_label.position = Vector2(18, 12)
    status_label.add_theme_font_size_override("font_size", 17)
    status_label.add_theme_color_override("font_color", Color(0.88, 0.94, 1))
    root_ui.add_child(status_label)

    var help := Label.new()
    help.text = "Левый стик — движение   •   Правая часть экрана — обзор"
    help.position = Vector2(18, 38)
    help.add_theme_font_size_override("font_size", 12)
    help.add_theme_color_override("font_color", Color(0.70, 0.78, 0.84))
    root_ui.add_child(help)

    joystick_base = Control.new()
    joystick_base.position = Vector2(30, -185)
    joystick_base.anchor_top = 1.0
    joystick_base.anchor_bottom = 1.0
    joystick_base.custom_minimum_size = Vector2(150, 150)
    joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root_ui.add_child(joystick_base)
    var base_panel := ColorRect.new()
    base_panel.color = Color(0.18, 0.27, 0.34, 0.48)
    base_panel.size = Vector2(150, 150)
    base_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    base_panel.add_theme_stylebox_override("panel", StyleBoxFlat.new())
    joystick_base.add_child(base_panel)
    base_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    base_panel.material = null
    base_panel.add_theme_stylebox_override("panel", _round_style(Color(0.18, 0.27, 0.34, 0.48)))
    joystick_knob = Control.new()
    joystick_knob.position = Vector2(48, 48)
    joystick_knob.size = Vector2(54, 54)
    joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    joystick_base.add_child(joystick_knob)
    var knob := ColorRect.new()
    knob.color = Color(0.50, 0.72, 0.85, 0.85)
    knob.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    knob.add_theme_stylebox_override("panel", _round_style(Color(0.50, 0.72, 0.85, 0.85)))
    knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    joystick_knob.add_child(knob)

    spawn_button = _make_button(root_ui, "СОЗДАТЬ", Vector2(-150, -190), Vector2(132, 54))
    spawn_button.anchor_left = 1.0
    spawn_button.anchor_right = 1.0
    spawn_button.pressed.connect(_spawn_in_front)

    fire_button = _make_button(root_ui, "ТОЛКНУТЬ", Vector2(-150, -122), Vector2(132, 54))
    fire_button.anchor_left = 1.0
    fire_button.anchor_right = 1.0
    fire_button.pressed.connect(_push_object)

    reset_button = _make_button(root_ui, "СБРОС", Vector2(-150, -54), Vector2(132, 42))
    reset_button.anchor_left = 1.0
    reset_button.anchor_right = 1.0
    reset_button.pressed.connect(_reset_scene)

func _round_style(c: Color) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = c
    s.corner_radius_top_left = 28
    s.corner_radius_top_right = 28
    s.corner_radius_bottom_left = 28
    s.corner_radius_bottom_right = 28
    return s

func _make_button(parent: Control, label_text: String, pos: Vector2, size: Vector2) -> Button:
    var b := Button.new()
    b.text = label_text
    b.position = pos
    b.size = size
    b.add_theme_font_size_override("font_size", 15)
    b.add_theme_color_override("font_color", Color.WHITE)
    b.add_theme_stylebox_override("normal", _round_style(Color(0.12, 0.34, 0.48, 0.88)))
    b.add_theme_stylebox_override("hover", _round_style(Color(0.16, 0.45, 0.60, 0.95)))
    b.add_theme_stylebox_override("pressed", _round_style(Color(0.08, 0.24, 0.34, 1)))
    parent.add_child(b)
    return b

func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.roughness = 0.88
    return m

func _spawn_crate(pos: Vector3) -> void:
    if objects.size() >= MAX_OBJECTS:
        _remove_oldest()
    var rb := RigidBody3D.new()
    rb.position = pos
    rb.mass = 2.0
    rb.linear_damp = 0.12
    rb.angular_damp = 0.18
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(0.9, 0.9, 0.9)
    mesh.mesh = box
    mesh.material_override = _mat(Color(0.68, 0.39, 0.20))
    rb.add_child(mesh)
    var cs := CollisionShape3D.new()
    var bs := BoxShape3D.new()
    bs.size = Vector3(0.9, 0.9, 0.9)
    cs.shape = bs
    rb.add_child(cs)
    add_child(rb)
    objects.append(rb)

func _spawn_dummy(pos: Vector3) -> void:
    if objects.size() >= MAX_OBJECTS:
        _remove_oldest()
    # Lightweight articulated-looking dummy built from a few physical pieces.
    var root := Node3D.new()
    root.position = pos
    root.name = "PipDummy"
    add_child(root)
    var torso := _part(root, Vector3(0, 0.48, 0), Vector3(0.48, 0.72, 0.28), Color(0.72, 0.76, 0.79), 2.2)
    _part(root, Vector3(0, 1.08, 0), Vector3(0.38, 0.38, 0.38), Color(0.82, 0.84, 0.86), 1.0, true)
    _part(root, Vector3(-0.43, 0.53, 0), Vector3(0.18, 0.62, 0.18), Color(0.62, 0.68, 0.73), 0.65)
    _part(root, Vector3(0.43, 0.53, 0), Vector3(0.18, 0.62, 0.18), Color(0.62, 0.68, 0.73), 0.65)
    _part(root, Vector3(-0.16, -0.08, 0), Vector3(0.20, 0.65, 0.22), Color(0.43, 0.51, 0.59), 0.85)
    _part(root, Vector3(0.16, -0.08, 0), Vector3(0.20, 0.65, 0.22), Color(0.43, 0.51, 0.59), 0.85)
    objects.append(root)

func _part(parent: Node3D, pos: Vector3, size: Vector3, color: Color, mass_value: float, sphere: bool = false) -> RigidBody3D:
    var rb := RigidBody3D.new()
    rb.position = pos
    rb.mass = mass_value
    rb.linear_damp = 0.18
    rb.angular_damp = 0.25
    var mesh := MeshInstance3D.new()
    if sphere:
        var sm := SphereMesh.new()
        sm.radius = size.x * 0.5
        sm.height = size.y
        mesh.mesh = sm
    else:
        var bm := BoxMesh.new()
        bm.size = size
        mesh.mesh = bm
    mesh.material_override = _mat(color)
    rb.add_child(mesh)
    var cs := CollisionShape3D.new()
    if sphere:
        var ss := SphereShape3D.new()
        ss.radius = size.x * 0.5
        cs.shape = ss
    else:
        var bs := BoxShape3D.new()
        bs.size = size
        cs.shape = bs
    rb.add_child(cs)
    parent.add_child(rb)
    return rb

func _remove_oldest() -> void:
    if objects.is_empty():
        return
    var old = objects.pop_front()
    if is_instance_valid(old):
        old.queue_free()

func _spawn_in_front() -> void:
    var p := camera.global_position + -camera.global_basis.z * 3.2
    p.y = maxf(p.y, 1.0)
    if spawn_index % 3 == 0:
        _spawn_dummy(p)
    else:
        _spawn_crate(p)
    spawn_index += 1
    _update_status()

func _push_object() -> void:
    var origin := camera.global_position
    var dir := -camera.global_basis.z
    var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 7.0)
    query.exclude = [player.get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit and hit.collider is RigidBody3D:
        hit.collider.apply_central_impulse(dir * 7.0)
    elif not objects.is_empty():
        var nearest: Node3D = objects[0]
        var best := 1000.0
        for obj in objects:
            if is_instance_valid(obj):
                var d := obj.global_position.distance_to(origin)
                if d < best:
                    best = d
                    nearest = obj
        if nearest is RigidBody3D:
            nearest.apply_central_impulse(dir * 7.0)
        elif nearest.get_child_count() > 0:
            for child in nearest.get_children():
                if child is RigidBody3D:
                    child.apply_central_impulse(dir * 5.0)

func _reset_scene() -> void:
    for obj in objects:
        if is_instance_valid(obj):
            obj.queue_free()
    objects.clear()
    spawn_index = 0
    _spawn_dummy(Vector3(0, 1.0, -5))
    _spawn_crate(Vector3(2, 0.7, -4))
    _spawn_crate(Vector3(-2, 0.7, -4))
    _update_status()

func _update_status() -> void:
    status_label.text = "POCKET PHYSICS  •  ОБЪЕКТОВ: %d/%d" % [objects.size(), MAX_OBJECTS]

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _rotate_view(event.relative)
    if event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_LEFT:
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < get_viewport().get_visible_rect().size.x * 0.43:
                move_touch = event.index
                _update_move(event.position)
            else:
                look_touch = event.index
                last_look = event.position
        else:
            if event.index == move_touch:
                move_touch = -1
                move_vector = Vector2.ZERO
                joystick_knob.position = Vector2(48, 48)
            if event.index == look_touch:
                look_touch = -1
    if event is InputEventScreenDrag:
        if event.index == move_touch:
            _update_move(event.position)
        elif event.index == look_touch:
            _rotate_view(event.relative)

func _update_move(pos: Vector2) -> void:
    var center := Vector2(105, get_viewport().get_visible_rect().size.y - 110)
    var delta := pos - center
    move_vector = (delta / 58.0).limit_length(1.0)
    joystick_knob.position = Vector2(48, 48) + move_vector * 34.0

func _rotate_view(delta: Vector2) -> void:
    yaw -= delta.x * LOOK_SENS
    pitch = clampf(pitch - delta.y * LOOK_SENS, -0.9, 0.65)
    player.rotation.y = yaw
    camera_pivot.rotation.x = pitch

func _physics_process(delta: float) -> void:
    if player == null:
        return
    var input_dir := Vector3(move_vector.x, 0, move_vector.y)
    if Input.is_key_pressed(KEY_W): input_dir.z -= 1
    if Input.is_key_pressed(KEY_S): input_dir.z += 1
    if Input.is_key_pressed(KEY_A): input_dir.x -= 1
    if Input.is_key_pressed(KEY_D): input_dir.x += 1
    input_dir = input_dir.limit_length(1.0)
    var direction := (player.transform.basis * input_dir).normalized()
    player.velocity.x = direction.x * WALK_SPEED
    player.velocity.z = direction.z * WALK_SPEED
    if not player.is_on_floor():
        player.velocity.y -= 22.0 * delta
    else:
        player.velocity.y = -0.1
    player.move_and_slide()

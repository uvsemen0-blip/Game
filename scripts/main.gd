extends Node3D

const WALK_SPEED := 5.2
const LOOK_SENS := 0.0035
const GRAB_DISTANCE := 4.2
const MOB_GROUP := "mobs"

var player: CharacterBody3D
var camera: Camera3D
var hud: Control
var move_input := Vector2.ZERO
var yaw := 0.0
var pitch := -0.08
var mobs: Array[CharacterBody3D] = []
var grabbed: CharacterBody3D
var punch_cooldown := 0.0
var third_arm: Node3D
var grab_hands: Node3D
var arm_swing := 0.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
    rng.randomize()
    _make_environment()
    _make_world()
    _make_player()
    _make_mobs()
    _make_hud()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
    if player == null:
        return
    var keyboard := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    var wish := move_input
    if keyboard.length() > wish.length():
        wish = keyboard
    var direction := (player.global_transform.basis * Vector3(wish.x, 0, wish.y)).normalized()
    player.velocity.x = direction.x * WALK_SPEED
    player.velocity.z = direction.z * WALK_SPEED
    if not player.is_on_floor():
        player.velocity.y -= 22.0 * delta
    elif Input.is_key_pressed(KEY_SPACE):
        player.velocity.y = 7.0
    player.move_and_slide()

    if punch_cooldown > 0.0:
        punch_cooldown -= delta
    _update_mobs(delta)
    _update_grabbed(delta)
    if third_arm:
        arm_swing = move_toward(arm_swing, 0.0, delta * 5.0)
        third_arm.rotation.x = arm_swing

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _look(event.relative)
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    if event is InputEventKey and event.pressed:
        if event.keycode == KEY_E:
            _grab_or_release()
        elif event.keycode == KEY_F:
            _punch()
        elif event.keycode == KEY_Q:
            _release_mob()

func _look(delta: Vector2) -> void:
    yaw -= delta.x * LOOK_SENS
    pitch = clampf(pitch - delta.y * LOOK_SENS, -1.35, 1.35)
    player.rotation.y = yaw
    camera.rotation.x = pitch

func _make_environment() -> void:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color(0.20, 0.48, 0.82)
    sky_mat.sky_horizon_color = Color(0.68, 0.82, 0.96)
    sky_mat.ground_bottom_color = Color(0.28, 0.34, 0.22)
    sky_mat.ground_horizon_color = Color(0.65, 0.72, 0.62)
    sky.sky_material = sky_mat
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.78, 0.82, 0.9)
    env.ambient_light_energy = 0.8
    world.environment = env
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-52, -30, 0)
    sun.light_energy = 1.15
    sun.shadow_enabled = true
    add_child(sun)

func _mat(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 1.0
    return material

func _box(parent: Node3D, name: String, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.name = name
    var cube := BoxMesh.new()
    cube.size = size
    mesh.mesh = cube
    mesh.position = pos
    mesh.material_override = _mat(color)
    parent.add_child(mesh)
    return mesh

func _solid_box(parent: Node3D, name: String, pos: Vector3, size: Vector3, color: Color) -> void:
    var body := StaticBody3D.new()
    body.name = name
    body.position = pos
    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = size
    shape.shape = box_shape
    body.add_child(shape)
    var visual := MeshInstance3D.new()
    var cube := BoxMesh.new()
    cube.size = size
    visual.mesh = cube
    visual.material_override = _mat(color)
    body.add_child(visual)
    add_child(body)

func _make_world() -> void:
    # Blocky grassland made from individual voxel-like cubes.
    for x in range(-10, 11):
        for z in range(-10, 11):
            _solid_box(self, "GrassBlock", Vector3(x * 2.0, -0.5, z * 2.0), Vector3(2, 1, 2), Color(0.31, 0.66, 0.24))
    for x in [-8, -4, 4, 8]:
        for z in [-8, -3, 3, 8]:
            if rng.randf() > 0.25:
                _make_tree(Vector3(x * 1.5, 0, z * 1.5))
    # A little village path and a wooden pen.
    for i in range(8):
        _solid_box(self, "PathBlock", Vector3(0, 0.03, float(i) * 2.0 - 8.0), Vector3(1.9, 0.08, 1.9), Color(0.58, 0.46, 0.29))
    for x in range(-3, 4):
        _solid_box(self, "Fence", Vector3(x * 1.4, 0.55, -5), Vector3(1.3, 1.1, 0.16), Color(0.48, 0.29, 0.12))
        _solid_box(self, "Fence", Vector3(x * 1.4, 0.55, 5), Vector3(1.3, 1.1, 0.16), Color(0.48, 0.29, 0.12))
    for z in range(-3, 4):
        _solid_box(self, "Fence", Vector3(-4.2, 0.55, z * 1.4), Vector3(0.16, 1.1, 1.3), Color(0.48, 0.29, 0.12))
        _solid_box(self, "Fence", Vector3(4.2, 0.55, z * 1.4), Vector3(0.16, 1.1, 1.3), Color(0.48, 0.29, 0.12))

func _make_tree(pos: Vector3) -> void:
    _solid_box(self, "TreeTrunk", pos + Vector3(0, 1.5, 0), Vector3(0.8, 3, 0.8), Color(0.39, 0.23, 0.10))
    for offset in [Vector3.ZERO, Vector3(0, 1, 0), Vector3(0.8, 0.5, 0), Vector3(-0.8, 0.5, 0), Vector3(0, 0.5, 0.8), Vector3(0, 0.5, -0.8)]:
        _solid_box(self, "Leaves", pos + Vector3(0, 3.2, 0) + offset, Vector3(1.8, 1.5, 1.8), Color(0.18, 0.52, 0.16))

func _make_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Steve"
    player.position = Vector3(0, 1.1, 12)
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.8
    var collision := CollisionShape3D.new()
    collision.shape = capsule
    player.add_child(collision)
    add_child(player)

    var pivot := Node3D.new()
    pivot.position.y = 0.62
    player.add_child(pivot)
    camera = Camera3D.new()
    camera.fov = 78
    pivot.add_child(camera)
    camera.make_current()

    # The third arm is deliberately visible in the lower middle of the screen.
    third_arm = Node3D.new()
    third_arm.position = Vector3(0.0, -0.48, -0.72)
    camera.add_child(third_arm)
    _box(third_arm, "ThirdArm", Vector3(0, -0.10, 0), Vector3(0.19, 0.48, 0.18), Color(0.78, 0.53, 0.36))
    _box(third_arm, "ThirdHand", Vector3(0, -0.34, -0.02), Vector3(0.28, 0.23, 0.25), Color(0.84, 0.62, 0.44))
    _box(third_arm, "Sleeve", Vector3(0, 0.10, 0), Vector3(0.25, 0.19, 0.24), Color(0.12, 0.42, 0.78))

    grab_hands = Node3D.new()
    grab_hands.visible = false
    camera.add_child(grab_hands)
    for side in [-1.0, 1.0]:
        _box(grab_hands, "SteveHand", Vector3(side * 0.43, -0.28, -0.72), Vector3(0.2, 0.2, 0.2), Color(0.84, 0.62, 0.44))
        _box(grab_hands, "SteveSleeve", Vector3(side * 0.43, -0.16, -0.68), Vector3(0.24, 0.25, 0.22), Color(0.12, 0.42, 0.78))

func _make_mobs() -> void:
    for i in range(4):
        _make_mob("Человек", "human", Vector3(-5 + i * 3.0, 0.9, -1 + (i % 2) * 3), Color(0.16, 0.42, 0.78))
    for i in range(3):
        _make_mob("Свинья", "pig", Vector3(-6 + i * 2.5, 0.65, 6), Color(0.92, 0.55, 0.62))
    for i in range(3):
        _make_mob("Корова", "cow", Vector3(5 + i * 2.5, 0.75, 4), Color(0.88, 0.86, 0.78))
    for i in range(4):
        _make_mob("Курица", "chicken", Vector3(-7 + i * 2.0, 0.45, -7), Color(0.94, 0.92, 0.82))
    for i in range(3):
        _make_mob("Овца", "sheep", Vector3(4 + i * 2.2, 0.7, -7), Color(0.93, 0.92, 0.84))

func _make_mob(label: String, kind: String, pos: Vector3, body_color: Color) -> void:
    var mob := CharacterBody3D.new()
    mob.name = label
    mob.position = pos
    mob.add_to_group(MOB_GROUP)
    mob.set_meta("kind", kind)
    mob.set_meta("label", label)
    mob.set_meta("wander", rng.randf_range(1.0, 4.0))
    mob.set_meta("direction", Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized())
    var radius := 0.28 if kind == "chicken" else 0.38
    var height := 0.9 if kind == "chicken" else (1.45 if kind == "human" else 1.15)
    var capsule := CapsuleShape3D.new()
    capsule.radius = radius
    capsule.height = height
    var collision := CollisionShape3D.new()
    collision.shape = capsule
    mob.add_child(collision)

    var head_y := 0.72 if kind == "human" else 0.48
    if kind == "human":
        _box(mob, "Torso", Vector3(0, 0.10, 0), Vector3(0.52, 0.65, 0.3), body_color)
        _box(mob, "Head", Vector3(0, 0.68, 0), Vector3(0.42, 0.42, 0.42), Color(0.82, 0.62, 0.45))
        _box(mob, "Hair", Vector3(0, 0.91, 0), Vector3(0.44, 0.12, 0.44), Color(0.24, 0.16, 0.09))
        for side in [-1.0, 1.0]:
            _box(mob, "Leg", Vector3(side * 0.14, -0.43, 0), Vector3(0.18, 0.48, 0.2), Color(0.18, 0.22, 0.55))
            _box(mob, "Arm", Vector3(side * 0.36, 0.12, 0), Vector3(0.16, 0.55, 0.18), Color(0.82, 0.62, 0.45))
    elif kind == "pig":
        _box(mob, "Body", Vector3(0, 0, 0), Vector3(0.9, 0.62, 0.55), body_color)
        _box(mob, "Head", Vector3(0, 0.35, -0.22), Vector3(0.58, 0.55, 0.55), body_color)
        _box(mob, "Snout", Vector3(0, 0.25, -0.53), Vector3(0.32, 0.22, 0.12), Color(0.98, 0.68, 0.72))
        for x in [-0.28, 0.28]:
            for z in [-0.18, 0.18]:
                _box(mob, "Leg", Vector3(x, -0.38, z), Vector3(0.16, 0.34, 0.16), Color(0.75, 0.39, 0.46))
    elif kind == "cow":
        _box(mob, "Body", Vector3(0, 0, 0), Vector3(1.0, 0.68, 0.62), body_color)
        _box(mob, "Head", Vector3(0, 0.4, -0.34), Vector3(0.5, 0.55, 0.5), body_color)
        _box(mob, "Muzzle", Vector3(0, 0.23, -0.62), Vector3(0.34, 0.2, 0.12), Color(0.72, 0.43, 0.40))
        _box(mob, "CowPatch", Vector3(0.18, 0.12, -0.32), Vector3(0.3, 0.35, 0.035), Color(0.16, 0.15, 0.14))
        for x in [-0.3, 0.3]:
            for z in [-0.2, 0.2]:
                _box(mob, "Leg", Vector3(x, -0.42, z), Vector3(0.17, 0.4, 0.17), Color(0.36, 0.27, 0.20))
    elif kind == "chicken":
        _box(mob, "Body", Vector3(0, 0, 0), Vector3(0.48, 0.48, 0.42), body_color)
        _box(mob, "Head", Vector3(0, 0.38, -0.08), Vector3(0.3, 0.3, 0.3), body_color)
        _box(mob, "Beak", Vector3(0, 0.32, -0.29), Vector3(0.16, 0.1, 0.12), Color(1.0, 0.58, 0.08))
        _box(mob, "Comb", Vector3(0, 0.58, -0.08), Vector3(0.12, 0.13, 0.12), Color(0.82, 0.12, 0.12))
        for x in [-0.12, 0.12]:
            _box(mob, "Leg", Vector3(x, -0.3, 0), Vector3(0.07, 0.24, 0.07), Color(0.88, 0.53, 0.10))
    else:
        _box(mob, "WoolBody", Vector3(0, 0, 0), Vector3(0.86, 0.68, 0.58), body_color)
        _box(mob, "WoolTop", Vector3(0, 0.35, 0), Vector3(0.72, 0.3, 0.62), Color(1, 0.98, 0.91))
        _box(mob, "Face", Vector3(0, 0.3, -0.35), Vector3(0.36, 0.42, 0.22), Color(0.25, 0.18, 0.16))
        for x in [-0.27, 0.27]:
            for z in [-0.18, 0.18]:
                _box(mob, "Leg", Vector3(x, -0.4, z), Vector3(0.15, 0.36, 0.15), Color(0.28, 0.23, 0.20))

    if kind == "human":
        var face := Node3D.new()
        face.name = "FaceEffects"
        face.position = Vector3(0, 0.68, -0.22)
        mob.add_child(face)
        face.set_meta("blush", false)
    add_child(mob)
    mobs.append(mob)

func _update_mobs(delta: float) -> void:
    for mob in mobs:
        if not is_instance_valid(mob) or mob == grabbed:
            continue
        var timer := float(mob.get_meta("wander", 1.0)) - delta
        if timer <= 0.0:
            mob.set_meta("wander", rng.randf_range(1.5, 4.0))
            mob.set_meta("direction", Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized())
        else:
            mob.set_meta("wander", timer)
        var direction: Vector3 = mob.get_meta("direction")
        mob.velocity.x = direction.x * 0.7
        mob.velocity.z = direction.z * 0.7
        if not mob.is_on_floor():
            mob.velocity.y -= 18.0 * delta
        mob.move_and_slide()
        if mob.global_position.distance_to(player.global_position) > 24:
            mob.velocity = Vector3.ZERO

func _find_target() -> CharacterBody3D:
    var from := camera.global_position
    var to := from + -camera.global_transform.basis.z * GRAB_DISTANCE
    var query := PhysicsRayQueryParameters3D.create(from, to)
    query.exclude = [player.get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return null
    var collider: Object = hit.get("collider")
    if collider is CharacterBody3D and collider.is_in_group(MOB_GROUP):
        return collider
    return null

func _grab_or_release() -> void:
    if grabbed:
        _release_mob()
        return
    grabbed = _find_target()
    if grabbed:
        grab_hands.visible = true
        grabbed.velocity = Vector3.ZERO
        _set_status("СХВАЧЕНО: " + str(grabbed.get_meta("label")))

func _update_grabbed(delta: float) -> void:
    if not is_instance_valid(grabbed):
        grabbed = null
        grab_hands.visible = false
        return
    var target := camera.global_position + -camera.global_transform.basis.z * 2.0 + Vector3.UP * -0.35
    grabbed.global_position = grabbed.global_position.lerp(target, minf(delta * 9.0, 1.0))
    grabbed.velocity = Vector3.ZERO
    grabbed.look_at(Vector3(player.global_position.x, grabbed.global_position.y, player.global_position.z), Vector3.UP)

func _release_mob() -> void:
    if grabbed:
        grabbed = null
        grab_hands.visible = false
        _set_status("ОТПУЩЕНО")

func _punch() -> void:
    if not grabbed or punch_cooldown > 0.0:
        return
    punch_cooldown = 0.55
    arm_swing = -1.15
    _white_block_burst(grabbed.global_position + Vector3(0, 0.35, -0.48))
    _show_blush_and_speech(grabbed)
    _sparkle(grabbed.global_position + Vector3(0, 0.7, 0))
    _set_status("ПРЯМОЙ УДАР ТРЕТЬЕЙ РУКОЙ!")

func _white_block_burst(center: Vector3) -> void:
    for i in range(18):
        var block := MeshInstance3D.new()
        var cube := BoxMesh.new()
        var s := rng.randf_range(0.08, 0.2)
        cube.size = Vector3.ONE * s
        block.mesh = cube
        block.material_override = _mat(Color(1, 1, 1))
        block.global_position = center + Vector3(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.3, 0.5), rng.randf_range(-0.3, 0.3))
        add_child(block)
        var end := block.position + Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1.3), rng.randf_range(-1, 1))
        var tween := create_tween()
        tween.tween_property(block, "position", end, 0.42)
        tween.parallel().tween_property(block, "scale", Vector3.ZERO, 0.42)
        tween.tween_callback(block.queue_free)

func _show_blush_and_speech(mob: CharacterBody3D) -> void:
    if mob.get_meta("kind") == "human":
        var face := mob.get_node_or_null("FaceEffects")
        if face and not face.get_meta("blush"):
            _box(face, "RedCheekLeft", Vector3(-0.13, 0.0, -0.015), Vector3(0.1, 0.07, 0.035), Color(1.0, 0.25, 0.32))
            _box(face, "RedCheekRight", Vector3(0.13, 0.0, -0.015), Vector3(0.1, 0.07, 0.035), Color(1.0, 0.25, 0.32))
            face.set_meta("blush", true)
    var bubble := Label3D.new()
    bubble.text = "Нети!"
    bubble.font_size = 56
    bubble.pixel_size = 0.006
    bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    bubble.modulate = Color(1.0, 0.35, 0.4)
    bubble.position = Vector3(0, 1.35, 0)
    mob.add_child(bubble)
    var tween := create_tween()
    tween.tween_property(bubble, "position:y", 2.1, 1.2)
    tween.parallel().tween_property(bubble, "modulate:a", 0.0, 1.2)
    tween.tween_callback(bubble.queue_free)

func _sparkle(center: Vector3) -> void:
    for i in range(12):
        var spark := MeshInstance3D.new()
        var cube := BoxMesh.new()
        cube.size = Vector3(0.07, 0.07, 0.07)
        spark.mesh = cube
        spark.material_override = _mat(Color(0.45, 0.9, 1.0))
        spark.position = center + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.2, 1.0), rng.randf_range(-0.4, 0.4))
        add_child(spark)
        var tween := create_tween()
        tween.tween_property(spark, "position", spark.position + Vector3(0, 0.6, 0), 0.55)
        tween.parallel().tween_property(spark, "scale", Vector3.ZERO, 0.55)
        tween.tween_callback(spark.queue_free)

func _make_hud() -> void:
    var HudScript = preload("res://scripts/touch_hud.gd")
    hud = HudScript.new()
    hud.name = "TouchHUD"
    add_child(hud)
    hud.move_changed.connect(func(value: Vector2): move_input = value)
    hud.look_changed.connect(_look)
    hud.grab_pressed.connect(_grab_or_release)
    hud.punch_pressed.connect(_punch)
    hud.release_pressed.connect(_release_mob)
    hud.jump_pressed.connect(_jump_player)

func _set_status(message: String) -> void:
    if hud and hud.has_method("set_status"):
        hud.set_status(message)

func _jump_player() -> void:
    if player and player.is_on_floor():
        player.velocity.y = 7.0

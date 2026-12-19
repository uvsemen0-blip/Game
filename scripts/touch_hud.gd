extends Control

signal move_changed(value: Vector2)
signal look_changed(delta: Vector2)
signal grab_pressed
signal punch_pressed
signal release_pressed
signal jump_pressed

var move_finger := -1
var look_finger := -1
var move_origin := Vector2.ZERO
var move_point := Vector2.ZERO
var look_last := Vector2.ZERO
var status := "НАЙДИ МОБА И НАЖМИ «ХВАТАТЬ»"
var button_grab: Button
var button_punch: Button
var button_release: Button
var button_jump: Button

func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _make_button("ХВАТАТЬ", Vector2(1, 0), Vector2(-154, 104), Vector2(140, 48), _on_grab)
    _make_button("УДАР", Vector2(1, 0), Vector2(-154, 160), Vector2(140, 48), _on_punch)
    _make_button("ОТПУСТИТЬ", Vector2(1, 0), Vector2(-154, 216), Vector2(140, 44), _on_release)
    _make_button("ПРЫЖОК", Vector2(1, 1), Vector2(-154, -72), Vector2(140, 52), _on_jump)
    queue_redraw()

func _make_button(caption: String, anchor: Vector2, offset: Vector2, size: Vector2, callback: Callable) -> Button:
    var b := Button.new()
    b.text = caption
    b.anchor_left = anchor.x
    b.anchor_right = anchor.x
    b.anchor_top = anchor.y
    b.anchor_bottom = anchor.y
    b.offset_left = offset.x
    b.offset_top = offset.y
    b.offset_right = offset.x + size.x
    b.offset_bottom = offset.y + size.y
    b.focus_mode = Control.FOCUS_NONE
    b.add_theme_font_size_override("font_size", 16)
    b.add_theme_color_override("font_color", Color.WHITE)
    b.add_theme_color_override("font_hover_color", Color.WHITE)
    b.add_theme_stylebox_override("normal", _button_style(Color(0.12, 0.22, 0.16, 0.88)))
    b.add_theme_stylebox_override("pressed", _button_style(Color(0.25, 0.48, 0.25, 0.95)))
    b.add_theme_stylebox_override("hover", _button_style(Color(0.2, 0.35, 0.22, 0.95)))
    b.pressed.connect(callback)
    add_child(b)
    return b

func _button_style(color: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.border_color = Color(0.75, 0.86, 0.68)
    style.set_border_width_all(2)
    style.set_corner_radius_all(8)
    return style

func _on_grab() -> void:
    grab_pressed.emit()

func _on_punch() -> void:
    punch_pressed.emit()

func _on_release() -> void:
    release_pressed.emit()

func _on_jump() -> void:
    jump_pressed.emit()

func set_status(value: String) -> void:
    status = value
    queue_redraw()

func _input(event: InputEvent) -> void:
    var screen := get_viewport_rect().size
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < screen.x * 0.43 and event.position.y > screen.y * 0.48:
                move_finger = event.index
                move_origin = event.position
                move_point = event.position
                _emit_move()
                queue_redraw()
            elif event.position.x > screen.x * 0.43 and event.position.x < screen.x * 0.82 and event.position.y > screen.y * 0.42:
                look_finger = event.index
                look_last = event.position
        else:
            if event.index == move_finger:
                move_finger = -1
                move_changed.emit(Vector2.ZERO)
                queue_redraw()
            if event.index == look_finger:
                look_finger = -1
    elif event is InputEventScreenDrag:
        if event.index == move_finger:
            move_point = event.position
            _emit_move()
            queue_redraw()
        elif event.index == look_finger:
            look_changed.emit(event.position - look_last)
            look_last = event.position

func _emit_move() -> void:
    var delta := move_point - move_origin
    if delta.length() > 54:
        delta = delta.normalized() * 54
    move_changed.emit(Vector2(delta.x / 54.0, delta.y / 54.0))

func _draw() -> void:
    var size := get_viewport_rect().size
    var center := move_origin if move_finger != -1 else Vector2(size.x * 0.16, size.y * 0.80)
    draw_circle(center, 49, Color(0.05, 0.08, 0.10, 0.35))
    draw_arc(center, 49, 0, TAU, 48, Color(1, 1, 1, 0.55), 2)
    var knob := move_point if move_finger != -1 else center
    draw_circle(knob, 21, Color(0.82, 0.9, 0.92, 0.62))
    var look_center := Vector2(size.x * 0.66, size.y * 0.80)
    draw_arc(look_center, 42, 0, TAU, 48, Color(1, 1, 1, 0.22), 2)
    draw_string(ThemeDB.fallback_font, Vector2(16, 32), status, HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.7, 17, Color.WHITE)

extends Camera3D
## 预览相机：按住左键拖动旋转，滚轮或双指缩放，WASD / 方向键平移，Q/E 升降

@export var target := Vector3(0.0, 2.5, 0.0)
@export var distance := 32.0
var yaw := deg_to_rad(35.0)
var pitch := deg_to_rad(-9.0)
var dragging := false


func _ready() -> void:
    fov = 50.0
    far = 1500.0
    _apply()


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        var mb := event as InputEventMouseButton
        if mb.button_index == MOUSE_BUTTON_LEFT:
            dragging = mb.pressed
        elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
            distance = maxf(4.0, distance * 0.9)
        elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
            distance = minf(150.0, distance * 1.1)
    elif event is InputEventMouseMotion and dragging:
        var mm := event as InputEventMouseMotion
        yaw -= mm.relative.x * 0.005
        pitch = clampf(pitch - mm.relative.y * 0.005, -1.45, 0.05)
    elif event is InputEventPanGesture:
        distance = clampf(distance * (1.0 + (event as InputEventPanGesture).delta.y * 0.05), 4.0, 150.0)
    elif event is InputEventMagnifyGesture:
        distance = clampf(distance / (event as InputEventMagnifyGesture).factor, 4.0, 150.0)


func _process(delta: float) -> void:
    var move := Vector3.ZERO
    if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move.z -= 1.0
    if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move.z += 1.0
    if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move.x -= 1.0
    if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move.x += 1.0
    if Input.is_key_pressed(KEY_E): move.y += 1.0
    if Input.is_key_pressed(KEY_Q): move.y -= 1.0
    if move != Vector3.ZERO:
        var flat := Basis(Vector3.UP, yaw)
        target += (flat * Vector3(move.x, 0.0, move.z) + Vector3(0.0, move.y, 0.0)) * delta * 10.0
    _apply()


func _apply() -> void:
    var offset := Vector3(cos(pitch) * sin(yaw), -sin(pitch), cos(pitch) * cos(yaw)) * distance
    global_position = target + offset
    look_at(target, Vector3.UP)

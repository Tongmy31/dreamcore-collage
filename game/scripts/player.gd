extends CharacterBody3D
## 第一人称玩家
## WASD / 方向键移动，Shift 快走，按住鼠标左键拖动转视角（鼠标不锁定，方便之后点击物体）
## 走到岛边缘（快到水面或悬崖）会被挡住

@export var walk_speed := 3.2      # 所有场景统一
@export var run_speed := 5.8
@export var eye_height := 1.6
@export var look_sensitivity := 0.004
@export var water_level := -1.45
@export var edge_margin := 0.35      # 地面低于 水面+这个值 就算边缘，不能再往前走

var cam: Camera3D
var pitch := 0.0
var dragging := false
var bob_t := 0.0
var step_player: AudioStreamPlayer
var steps: Array[AudioStream] = []
var last_safe := Vector3.ZERO
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
    var shape := CapsuleShape3D.new()
    shape.radius = 0.35
    shape.height = 1.7
    var col := CollisionShape3D.new()
    col.shape = shape
    col.position.y = 0.85
    add_child(col)

    cam = Camera3D.new()
    cam.position.y = eye_height
    cam.fov = 55.0          # 接近人眼，不会有广角拉伸感
    cam.near = 0.05
    cam.far = 1500.0
    add_child(cam)

    floor_snap_length = 0.5
    floor_max_angle = deg_to_rad(50.0)
    last_safe = global_position


func make_current() -> void:
    cam.make_current()


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
        dragging = (event as InputEventMouseButton).pressed
    elif event is InputEventMouseMotion and dragging:
        var mm := event as InputEventMouseMotion
        rotate_y(-mm.relative.x * look_sensitivity)
        pitch = clampf(pitch - mm.relative.y * look_sensitivity, deg_to_rad(-75.0), deg_to_rad(75.0))
        cam.rotation.x = pitch


func _physics_process(delta: float) -> void:
    var input := Vector2.ZERO
    if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): input.y -= 1.0
    if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): input.y += 1.0
    if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): input.x -= 1.0
    if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): input.x += 1.0

    var dir := transform.basis * Vector3(input.x, 0.0, input.y)
    dir.y = 0.0
    dir = dir.normalized()
    var speed := run_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed
    velocity.x = move_toward(velocity.x, dir.x * speed, 25.0 * delta)
    velocity.z = move_toward(velocity.z, dir.z * speed, 25.0 * delta)

    # 边缘检测：前方地面太低就挡住；能沿着边缘横向滑动
    var hv := Vector3(velocity.x, 0.0, velocity.z)
    if hv.length() > 0.05:
        var ahead := hv.normalized() * 0.6
        if not _ground_ok(global_position + ahead):
            var ok_x := _ground_ok(global_position + Vector3(ahead.x, 0.0, 0.0))
            var ok_z := _ground_ok(global_position + Vector3(0.0, 0.0, ahead.z))
            if not ok_x: velocity.x = 0.0
            if not ok_z: velocity.z = 0.0

    if is_on_floor():
        velocity.y = 0.0
    else:
        velocity.y -= gravity * delta
    move_and_slide()

    # 走路时视线轻微上下晃动
    var hs := Vector2(velocity.x, velocity.z).length()
    if is_on_floor() and hs > 0.1:
        var before := floori(bob_t / PI)
        bob_t += delta * hs * 2.4
        if floori(bob_t / PI) != before:
            _footstep(hs)
    cam.position.y = eye_height + sin(bob_t) * 0.035 * clampf(hs / walk_speed, 0.0, 1.0)

    # 保险：万一掉下去，回到最后站稳的位置
    if global_position.y < water_level - 1.0:
        global_position = last_safe
        velocity = Vector3.ZERO
    elif is_on_floor():
        last_safe = global_position


func _footstep(hs: float) -> void:
    # 每走一步（视线晃到最低点）放一个脚步声：随机换一个，音高也稍微变一下
    if steps.is_empty():
        for i in range(1, 7):
            steps.append(load("res://assets/audio/step_%d.wav" % i))
        step_player = AudioStreamPlayer.new()
        step_player.max_polyphony = 2
        add_child(step_player)
    step_player.stream = steps[randi() % steps.size()]
    step_player.pitch_scale = randf_range(0.9, 1.08)
    step_player.volume_db = -14.0 + clampf(hs / run_speed, 0.0, 1.0) * 5.0
    step_player.play()


func _ground_ok(p: Vector3) -> bool:
    var space := get_world_3d().direct_space_state
    var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 5.0)
    q.exclude = [get_rid()]
    var hit := space.intersect_ray(q)
    if hit.is_empty():
        return false                       # 前面没有地面（浮空岛的边缘）
    var y := (hit["position"] as Vector3).y
    if y < global_position.y - 1.2:
        return false                       # 前面是很陡的下坡或悬崖
    return y > water_level + edge_margin   # 前面快到水面了

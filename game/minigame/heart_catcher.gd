extends Node2D
## 像素小游戏：木马接爱心
## ← → 或 A / D 移动；接到 10 颗爱心通关；碰到 3 根钉子就重新开始
## 画面是 640 × 360 的低分辨率，之后会显示在 3D 房间里的老电脑屏幕上

signal won                                   # 通关（拿到门票）时发出
signal leave                                 # 拿到门票后点一下：离开电脑

const W := 640
const H := 360
const GROUND := 322                          # 地面高度（像素）
const HEARTS_TO_WIN := 10
const MAX_HITS := 3

const PX := 2                                 # 爱心和钉子：每个像素画成 2×2
const HORSE_TEX := preload("res://assets/minigame/horse.png")

# 爱心和钉子的像素图（# = 主色，o = 高光/暗部）
const HEART := [
	"..##.##..",
	".#o####..",
	"#o######.",
	"#########",
	".#######.",
	"..#####..",
	"...###...",
	"....#....",
]
const NAIL := [
	"ooooooo",
	".#####.",
	"..###..",
	"..###..",
	"..###..",
	"..###..",
	"..###..",
	"..###..",
	"...#...",
	"...#...",
]

enum State { TITLE, PLAY, FAIL, WIN }
var state := State.TITLE
var horse_x := W / 2.0
var facing := 1                               # 1 朝右，-1 朝左（原图马头朝右）
var run_t := 0.0
var items: Array = []                         # [类型, 位置, 速度]
var spawn_t := 0.0
var hearts := 0
var hits := 0
var flash := 0.0
var state_t := 0.0
var space_was_down := true
var rng := RandomNumberGenerator.new()


func _sfx(name: String, volume_db := -6.0) -> void:
	# 像素游戏的 8-bit 音效
	var ap := AudioStreamPlayer.new()
	ap.stream = load("res://assets/audio/mg_%s.wav" % name)
	ap.volume_db = volume_db
	add_child(ap)
	ap.play()
	ap.finished.connect(ap.queue_free)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rng.randomize()
	# 单独运行这个场景时，把窗口设成 480×270 的像素画面放大显示
	if get_parent() == get_tree().root:
		var win := get_window()
		win.content_scale_size = Vector2i(W, H)
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
		RenderingServer.set_default_clear_color(Color.BLACK)


func reset_game() -> void:
	items.clear()
	hearts = 0
	hits = 0
	horse_x = W / 2.0
	spawn_t = 0.6


func _confirm_pressed() -> bool:
	var down := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_ENTER) \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var just := down and not space_was_down
	space_was_down = down
	return just


func _process(delta: float) -> void:
	state_t += delta
	flash = maxf(0.0, flash - delta)
	var confirm := _confirm_pressed()
	match state:
		State.TITLE:
			if confirm:
				reset_game()
				_sfx("start")
				state = State.PLAY
				state_t = 0.0
		State.PLAY:
			_update_play(delta)
		State.FAIL:
			if state_t > 1.6:                 # 停一下，然后自动重新开始
				reset_game()
				state = State.PLAY
				state_t = 0.0
		State.WIN:
			if confirm and state_t > 0.8:
				leave.emit()               # 拿到门票后点一下就离开电脑（网页里按 ESC 会退出全屏，所以改成点击）
	queue_redraw()


func _update_play(delta: float) -> void:
	var dir := 0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): dir -= 1
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): dir += 1
	if dir != 0:
		facing = dir
		run_t += delta
	horse_x = clampf(horse_x + dir * 230.0 * delta, 40.0, W - 40.0)

	# 掉落物：越往后越快
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(0.45, 0.75)
		var kind := "heart" if rng.randf() < 0.62 else "nail"
		var speed := rng.randf_range(90.0, 135.0) + hearts * 8.0
		items.append([kind, Vector2(rng.randf_range(20.0, W - 20.0), -16.0), speed])

	var hb := _horse_box()
	for i in range(items.size() - 1, -1, -1):
		var it: Array = items[i]
		var p: Vector2 = it[1]
		p.y += float(it[2]) * delta
		it[1] = p
		var box := Rect2(p - Vector2(8, 8), Vector2(16, 16))
		if hb.intersects(box):
			items.remove_at(i)
			if it[0] == "heart":
				hearts += 1
				if hearts < HEARTS_TO_WIN:
					_sfx("heart")
				if hearts >= HEARTS_TO_WIN:
					state = State.WIN
					state_t = 0.0
					items.clear()
					_sfx("win", -4.0)
					won.emit()
					return
			else:
				hits += 1
				_sfx("nail")
				flash = 0.35
				if hits >= MAX_HITS:
					_sfx("fail")
					state = State.FAIL
					state_t = 0.0
					return
		elif p.y > GROUND + 10:
			items.remove_at(i)


func _horse_box() -> Rect2:
	# 只算马身中间的部分，碰撞更公平
	var top := GROUND - 70 + 14
	return Rect2(horse_x - 28, top, 56, 40)


# ---------------- 画面 ----------------

func _draw() -> void:
	_draw_background()
	if state == State.PLAY or state == State.FAIL:
		for it in items:
			_draw_sprite(HEART if it[0] == "heart" else NAIL, it[1],
				Color(1.0, 0.35, 0.55) if it[0] == "heart" else Color(0.72, 0.74, 0.80),
				Color(1.0, 0.80, 0.88) if it[0] == "heart" else Color(0.50, 0.52, 0.58))
	if state != State.WIN:
		_draw_horse()
	_draw_hud()
	match state:
		State.TITLE: _draw_title()
		State.FAIL: _draw_center_text(["OUCH!", "TRY AGAIN"], Color(1.0, 0.85, 0.9))
		State.WIN: _draw_ticket()
	if flash > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(1.0, 0.2, 0.3, flash * 0.6))


func _draw_background() -> void:
	# 一格一格的渐变天空（像老游戏机那样有明显的色阶）
	var bands := [Color(0.16, 0.20, 0.45), Color(0.22, 0.28, 0.58), Color(0.32, 0.36, 0.68),
		Color(0.48, 0.44, 0.74), Color(0.66, 0.52, 0.76), Color(0.84, 0.62, 0.78)]
	var bh := GROUND / bands.size()
	for i in bands.size():
		draw_rect(Rect2(0, i * bh, W, bh + 1), bands[i])
	# 像素云
	var t := Time.get_ticks_msec() / 1000.0
	for c in [[40.0, 50.0, 0.06], [260.0, 90.0, 0.04], [500.0, 36.0, 0.05], [150.0, 160.0, 0.03], [600.0, 130.0, 0.04]]:
		var x := fmod(float(c[0]) + t * 60.0 * float(c[2]), W + 80.0) - 40.0
		_draw_cloud(Vector2(floor(x), float(c[1])))
	# 地面：草地 + 粉色小路
	draw_rect(Rect2(0, GROUND, W, H - GROUND), Color(0.36, 0.62, 0.30))
	draw_rect(Rect2(0, GROUND, W, 3), Color(0.50, 0.78, 0.38))
	draw_rect(Rect2(0, GROUND + 12, W, 10), Color(0.92, 0.62, 0.66))
	for x in range(0, W, 16):
		draw_rect(Rect2(x + (8 if (x / 16) % 2 else 0), GROUND + 6, 2, 2), Color(0.30, 0.52, 0.24))


func _draw_cloud(p: Vector2) -> void:
	var c := Color(1.0, 0.92, 0.96)
	draw_rect(Rect2(p + Vector2(6, 0), Vector2(18, 6)), c)
	draw_rect(Rect2(p + Vector2(0, 6), Vector2(36, 6)), c)
	draw_rect(Rect2(p + Vector2(16, -4), Vector2(12, 4)), c)


func _draw_horse() -> void:
	var bob := 0.0
	if state == State.PLAY and run_t > 0.0:
		bob = -2.0 if int(run_t * 10.0) % 2 == 0 else 0.0
	var size := HORSE_TEX.get_size()
	var pos := Vector2(roundf(horse_x - size.x / 2.0), GROUND - size.y + bob + 2)
	if facing < 0:
		# 往左走：水平翻转，马头朝左
		draw_set_transform(Vector2(pos.x + size.x, pos.y), 0.0, Vector2(-1, 1))
		draw_texture(HORSE_TEX, Vector2.ZERO)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture(HORSE_TEX, pos)


func _draw_sprite(rows: Array, center: Vector2, main: Color, accent: Color) -> void:
	var w := (rows[0] as String).length()
	var h := rows.size()
	var o := Vector2(roundf(center.x - w * PX / 2.0), roundf(center.y - h * PX / 2.0))
	for y in h:
		var row: String = rows[y]
		for x in w:
			var ch := row[x]
			if ch == "#":
				draw_rect(Rect2(o + Vector2(x, y) * PX, Vector2.ONE * PX), main)
			elif ch == "o":
				draw_rect(Rect2(o + Vector2(x, y) * PX, Vector2.ONE * PX), accent)


func _draw_hud() -> void:
	if state == State.TITLE:
		return
	# 左上：爱心数量
	_draw_sprite(HEART, Vector2(20, 18), Color(1.0, 0.35, 0.55), Color(1.0, 0.8, 0.88))
	_text("%d / %d" % [hearts, HEARTS_TO_WIN], Vector2(36, 24), Color.WHITE, 16)
	# 右上：还能碰几根钉子
	for i in MAX_HITS:
		var used := i < hits
		_draw_sprite(NAIL, Vector2(W - 18 - i * 20, 20),
			Color(0.35, 0.35, 0.40) if used else Color(0.80, 0.82, 0.88),
			Color(0.25, 0.25, 0.30) if used else Color(0.55, 0.57, 0.62))


func _draw_title() -> void:
	draw_rect(Rect2(170, 115, 300, 110), Color(0.08, 0.06, 0.16, 0.85))
	draw_rect(Rect2(170, 115, 300, 2), Color(1.0, 0.7, 0.85))
	draw_rect(Rect2(170, 223, 300, 2), Color(1.0, 0.7, 0.85))
	_text_c("HEART CATCHER", 145, Color(1.0, 0.75, 0.88), 20)
	_text_c("catch 10 hearts, avoid the nails", 169, Color(0.85, 0.85, 1.0), 11)
	_text_c("<  >  move", 187, Color(0.85, 0.85, 1.0), 11)
	if int(state_t * 2.0) % 2 == 0:
		_text_c("PRESS SPACE", 211, Color.WHITE, 12)


func _draw_center_text(lines: Array, col: Color) -> void:
	draw_rect(Rect2(230, 145, 180, 60), Color(0.08, 0.06, 0.16, 0.85))
	for i in lines.size():
		_text_c(lines[i], 169 + i * 20, col, 16)


func _draw_ticket() -> void:
	# 像素门票：粉色票面、两侧缺口、虚线、星星
	var r := Rect2(220, 117, 200, 92)
	var bob := roundf(sin(state_t * 3.0) * 2.0)
	r.position.y += bob
	draw_rect(r.grow(2), Color(0.45, 0.20, 0.32))
	draw_rect(r, Color(1.0, 0.78, 0.84))
	draw_rect(Rect2(r.position + Vector2(6, 6), r.size - Vector2(12, 12)), Color(1.0, 0.88, 0.91))
	for side in [r.position.x - 2, r.end.x - 6]:
		draw_rect(Rect2(side, r.position.y + r.size.y / 2 - 6, 8, 12), Color(0.16, 0.20, 0.45))
	for y in range(int(r.position.y) + 10, int(r.end.y) - 10, 6):
		draw_rect(Rect2(r.position.x + 150, y, 2, 3), Color(0.80, 0.45, 0.58))
	_text("ADMIT ONE", r.position + Vector2(18, 30), Color(0.55, 0.20, 0.38), 14)
	_text("CAROUSEL", r.position + Vector2(18, 52), Color(0.80, 0.35, 0.55), 18)
	_text("No. 2003", r.position + Vector2(18, 74), Color(0.55, 0.30, 0.45), 11)
	_draw_sprite(HEART, r.position + Vector2(176, 46), Color(1.0, 0.35, 0.55), Color(1.0, 0.8, 0.88))
	_text_c("You got a ticket!", 241, Color.WHITE, 14)
	if int(state_t * 2.0) % 2 == 0:
		_text_c("click to leave the computer", 265, Color(0.85, 0.85, 1.0), 10)


func _text(s: String, pos: Vector2, col: Color, size: int) -> void:
	var f := ThemeDB.fallback_font
	draw_string(f, pos + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.5))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _text_c(s: String, y: float, col: Color, size: int) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(s, Vector2(roundf((W - w) / 2.0), y), col, size)

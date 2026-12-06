extends CanvasLayer
## 开场页：一座草坡，一架很长的白梯子一直伸到天上，梯子顶上漂着一扇粉色的门（门开着）
## 点击 / 空格 / 回车：镜头顺着梯子飞上去，钻进门里 → 黑 → 发出 entered 信号，游戏开始

signal entered

const TITLE := "When I Wake Up"
const START_TEXT := "game start"
const SUBTITLE := "a dream you are slowly waking from"

# 开场页草地的颜色（只影响开场页，不影响游戏里的草）：
# 游戏里两种绿差得比较多，会出现一块块明显的色斑；这里把两色拉得很近，只留一点自然的深浅变化
const LAWN_A := Color(0.33, 0.48, 0.26)
const LAWN_B := Color(0.37, 0.505, 0.27)

const BASE := Vector3(0.0, 5.29, 0.0)          # 梯子底（站在草坡上）
const TOP := Vector3(0.0, 27.6, -40.3)         # 梯子顶（门下面的平台边）
const DOOR_Y := 27.8                           # 门的地面高度
const DOOR_Z := -40.95                         # 门框正面（往前挪到白色平台上；以前是 -42.4，门框悬在平台后沿外面）
const SLAB_Z := -40.4                           # 白色平台中心（平台位置不变）
const CAM_POS := Vector3(0.0, 5.75, 4.2)
const CAM_LOOK := Vector3(0.0, 13.5, -30.0)

var sub: SubViewport
var view: TextureRect
var cam: Camera3D
var door_leaf: Node3D
var labels: Array[Label] = []
var entering := false
var t := 0.0
var cam_override := false


func _ready() -> void:
	layer = 10
	sub = SubViewport.new()
	sub.own_world_3d = true                     # 自己的小世界，不影响游戏里的天空和灯光
	sub.msaa_3d = Viewport.MSAA_4X
	sub.size = get_viewport().get_visible_rect().size
	add_child(sub)
	get_viewport().size_changed.connect(func(): sub.size = get_viewport().get_visible_rect().size)
	_build_world()

	view = TextureRect.new()
	view.texture = sub.get_texture()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/title_post.gdshader")
	view.material = pm
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	view.gui_input.connect(_on_click)
	add_child(view)
	_build_text()


func _on_click(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
		if _waiting_begin:
			_begin()
			return
		enter()


func _process(delta: float) -> void:
	t += delta
	var key_down := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_ENTER)
	if _key_block:
		_key_block = key_down            # 按着不放时不算第二次，松开后才能再按
	elif key_down and _waiting_begin:
		_key_block = true
		_begin()
	elif key_down and not entering:
		enter()
	if door_leaf:
		door_leaf.rotation.y = -1.25 + sin(t * 0.6) * 0.04          # 门被风吹得轻轻晃
	if cam and not cam_override:
		# 镜头很慢地呼吸一样晃动
		var off := Vector3(sin(t * 0.21) * 0.25, sin(t * 0.33) * 0.12, 0.0)
		cam.global_position = CAM_POS + off
		cam.look_at(CAM_LOOK + off * 0.5, Vector3.UP)


# ---------------- 场景 ----------------

func _mat(c: Color, rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic_specular = 0.15
	return m


func _spawn_grass(root: Node3D) -> void:
	# 和游戏里一样的草：一簇簇草叶铺在草坡上（离镜头近的地方）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for k in 5:
		var ang := r.randf() * TAU
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var off := Vector3(r.randf_range(-0.08, 0.08), 0.0, r.randf_range(-0.08, 0.08))
		var h := r.randf_range(0.7, 1.0)
		var wd := 0.04
		var lean := Vector3(r.randf_range(-0.18, 0.18), 0.0, r.randf_range(-0.18, 0.18))
		var b0 := off - d * wd
		var b1 := off + d * wd
		var m0 := off - d * wd * 0.6 + Vector3(0.0, h * 0.5, 0.0) + lean * 0.4
		var m1 := off + d * wd * 0.6 + Vector3(0.0, h * 0.5, 0.0) + lean * 0.4
		var tip := off + Vector3(0.0, h, 0.0) + lean
		for p in [b0, b1, m1, b0, m1, m0, m0, m1, tip]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.0, (p as Vector3).y))
			st.add_vertex(p)
	var clump := st.commit()
	var gm: ShaderMaterial = get_parent().call("_toon_grass_mat")     # 和游戏里同一种风格化的草
	gm.set_shader_parameter("color_a", LAWN_A)                        # 开场页单独换成更均匀的颜色，去掉色斑
	gm.set_shader_parameter("color_b", LAWN_B)
	gm.set_shader_parameter("fade_far", 70.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = clump
	var n := 70000
	mm.instance_count = n
	r.seed = 9
	for i in n:
		# 在镜头前方的扇形里撒草，草坡表面的高度按压扁的球算
		var z := r.randf_range(-62.0, 3.5)
		var x := r.randf_range(-1.0, 1.0) * (6.0 + (4.0 - z) * 0.9)
		var rr := Vector2(x, z + 30.0).length()
		if rr >= 39.5:
			continue
		var y := 8.0 * sqrt(1.0 - pow(rr / 40.0, 2.0))
		var s := r.randf_range(0.28, 0.5) * 0.6
		var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s * 1.3, s, s * 1.3))
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, y - 0.02, z)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = gm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)


func _box(size: Vector3, pos: Vector3, m: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_world() -> void:
	var root := Node3D.new()
	sub.add_child(root)

	var env := Environment.new()
	var sky := Sky.new()
	var sm: ShaderMaterial = get_parent().call("_toon_sky")         # 和游戏里同一个纯蓝天空
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_color = Color(0.86, 0.85, 0.88)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.9
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.10, 0.38, 0.56)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.86)
	sun.light_energy = 0.25
	sun.shadow_enabled = true
	sun.shadow_blur = 2.5
	sun.directional_shadow_max_distance = 120.0
	sun.rotation_degrees = Vector3(-38.0, -35.0, 0.0)
	root.add_child(sun)

	cam = Camera3D.new()
	cam.fov = 52.0
	cam.far = 2000.0
	root.add_child(cam)
	cam.global_position = CAM_POS
	cam.look_at(CAM_LOOK, Vector3.UP)
	cam.current = true

	# 草坡：一个压扁的大球；远处一片平地；右边远远的一抹山
	var grass := ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = """shader_type spatial;
render_mode specular_disabled;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = vn(wp.xz * 0.35) * 0.5 + vn(wp.xz * 1.7) * 0.3 + vn(wp.xz * 9.0) * 0.2;
	vec3 a = vec3(0.20, 0.33, 0.07);
	vec3 b = vec3(0.30, 0.44, 0.11);
	ALBEDO = mix(a, b, n);
	ROUGHNESS = 1.0;
}"""
	grass.shader = gs
	var hill := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 128
	sp.rings = 64
	hill.mesh = sp
	var lawn: ShaderMaterial = get_parent().call("_toon_mat", LAWN_A, LAWN_B, 0.0)   # 颜色很接近 → 没有明显色斑
	hill.material_override = lawn
	hill.scale = Vector3(40.0, 8.0, 40.0)
	hill.position = Vector3(0.0, 0.0, -30.0)
	root.add_child(hill)
	var flat := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3000, 3000)
	flat.mesh = pm
	flat.material_override = lawn
	flat.position = Vector3(0.0, -0.4, -300.0)
	root.add_child(flat)
	# 远山已删掉（用户要求）。想恢复的话看 title_screen.gd.bak_nomount

	_spawn_grass(root)

	# 梯子：两根长杆 + 一节一节的横档
	var white := _mat(Color(0.95, 0.92, 0.88))          # 和房子的白边一样的奶油白
	var lad := Node3D.new()
	root.add_child(lad)
	var dir := (TOP - BASE)
	var length := dir.length()
	lad.position = BASE
	lad.look_at_from_position(BASE, TOP, Vector3.UP)     # -Z 朝着梯子顶
	var w := 1.15
	for x in [-w * 0.5, w * 0.5]:
		_box(Vector3(0.08, 0.07, length), Vector3(x, 0.0, -length * 0.5), white, lad)
	var rung := BoxMesh.new()
	rung.size = Vector3(w, 0.045, 0.11)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rung
	var n := int(length / 0.5)
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0.0, 0.03, -0.3 - i * 0.5)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = white
	lad.add_child(mmi)

	# 天上的门：平台 + 粉色门框 + 里面黑洞洞的 + 开着的薄荷绿门板
	var pink := _mat(Color(0.93, 0.70, 0.68))           # 粉色小房子的颜色
	var slab := _mat(Color(0.95, 0.92, 0.88))
	var dark := _mat(Color(0.08, 0.05, 0.12))
	var mint := _mat(Color(0.84, 0.50, 0.56), 0.7)     # 门板：玫瑰粉
	_box(Vector3(7.6, 0.5, 4.2), Vector3(0.0, DOOR_Y - 0.25, SLAB_Z), slab, root)
	var ow := 2.0
	var oh := 3.9
	var fw := 4.4
	var fh := 5.4
	var fd := 1.4
	var cz := DOOR_Z - fd * 0.5
	var pw := (fw - ow) * 0.5
	_box(Vector3(pw, fh, fd), Vector3(-(ow + pw) * 0.5, DOOR_Y + fh * 0.5, cz), pink, root)
	_box(Vector3(pw, fh, fd), Vector3((ow + pw) * 0.5, DOOR_Y + fh * 0.5, cz), pink, root)
	_box(Vector3(ow, fh - oh, fd), Vector3(0.0, DOOR_Y + oh + (fh - oh) * 0.5, cz), pink, root)
	_box(Vector3(ow, oh, 0.1), Vector3(0.0, DOOR_Y + oh * 0.5, DOOR_Z - fd + 0.06), dark, root)
	var hinge := Node3D.new()
	hinge.position = Vector3(ow * 0.5, DOOR_Y, DOOR_Z)
	root.add_child(hinge)
	_box(Vector3(ow, oh, 0.09), Vector3(-ow * 0.5, oh * 0.5, 0.05), mint, hinge)
	var knob := _box(Vector3(0.08, 0.08, 0.1), Vector3(-ow + 0.18, oh * 0.47, 0.14), _mat(Color(0.75, 0.72, 0.62), 0.4), hinge)
	knob.name = "knob"
	door_leaf = hinge


# ---------------- 文字 ----------------
# 用户在 Figma 里定的排版：
#   标题 "When I Wake Up"：Reenie Beanie 手写体，黑色，画面中上；开场时像用笔一笔一笔写出来，带沙沙声
#   "game start"：Press Start 2P 像素字，黑色，小字，画面中下（约 66% 高度），标题写完后淡入
# 字体文件在 assets/fonts/（网页版也能显示）。位置和字号按屏幕比例算，窗口变了自动重排。
# 副标题暂时隐藏（SHOW_SUBTITLE = false）。

const FONT_TITLE := "res://assets/fonts/ReenieBeanie.ttf"
const FONT_START := "res://assets/fonts/PressStart2P-Regular.ttf"
const SCRIBBLE_SFX := "res://assets/audio/title_scribble2.wav"   # 旧版：title_scribble.wav
const TEXT_COLOR := Color(0.0, 0.0, 0.0)
const SHOW_SUBTITLE := false
const TITLE_SIZE := 0.20          # 标题字号 = 屏幕高度 × 这个比例（越大字越大）
const TITLE_STROKE := 0.028       # 标题加粗描边 = 字号 × 这个比例（对应 Figma 72 号字 + 外部描边 1）
const WEB_CLICK_TO_BEGIN := true  # 网页版：先点一下再开始写标题（浏览器要求点击后才能出声）
const TITLE_MAX_W := 0.90         # 标题最宽占屏幕宽度的比例（窄屏时自动缩小，不会出画）
const SCRIBBLE_DB := -16.0        # 沙沙声音量（dB），越小越轻；之前是 -6
const WRITE_TIME := 3.2           # 整句写完用几秒（越小越快）

# "game start" 的投影（对应 Figma：X0 Y0，模糊 5，白色 FFFFFF 55%）
# Godot 的文字阴影不能模糊，这里用 3 层由小到大的白色描边叠起来，做出柔和的光晕
const START_SHADOW_COLOR := Color(1.0, 1.0, 1.0)
const START_SHADOW_OPACITY := 0.55      # 文字边上最浓处的透明度
const START_SHADOW_BLUR := 0.32         # 光晕范围 = 字号 × 这个比例（越大越散）

const TITLE_TOP := 0.332
const TITLE_BOTTOM := 0.532

var _title_l: Label
var _sub_l: Label
var _start_l: Label
var _start_glow: Array[Label] = []
var _write_mat: ShaderMaterial
var _scribble: AudioStreamPlayer
var _vol_tw: Tween
var _hint_l: Label
var _waiting_begin := false
var _key_block := false

func _build_text() -> void:
	var f_title: Font = load(FONT_TITLE)
	var f_start: Font = load(FONT_START)

	_title_l = _label(TITLE, 84, TEXT_COLOR, f_title)
	_write_mat = ShaderMaterial.new()
	_write_mat.shader = load("res://shaders/title_write.gdshader")
	_write_mat.set_shader_parameter("reveal_x", -100000.0)      # 一开始一个字都没有
	_title_l.material = _write_mat
	_title_l.add_theme_color_override("font_outline_color", TEXT_COLOR)   # 描边加粗（和字同色）
	view.add_child(_title_l)

	_sub_l = _label(SUBTITLE, 22, TEXT_COLOR, f_title)
	_sub_l.visible = SHOW_SUBTITLE
	view.add_child(_sub_l)

	_start_l = _label(START_TEXT, 18, TEXT_COLOR, f_start)
	view.add_child(_start_l)
	# 投影：3 层叠加，每层透明度 a，使最里面三层叠起来 ≈ START_SHADOW_OPACITY
	var layer_a := 1.0 - pow(1.0 - START_SHADOW_OPACITY, 1.0 / 3.0)
	for k in 3:
		var g := Label.new()
		g.text = START_TEXT
		g.add_theme_font_override("font", f_start)
		g.add_theme_color_override("font_color", Color(0, 0, 0, 0))   # 只画描边，不画字
		var c := START_SHADOW_COLOR
		c.a = layer_a
		g.add_theme_color_override("font_outline_color", c)
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		g.set_anchors_preset(Control.PRESET_FULL_RECT)
		g.show_behind_parent = true                                    # 在字的后面，跟着字一起淡入淡出
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_start_l.add_child(g)
		_start_glow.append(g)

	_layout_text()
	get_viewport().size_changed.connect(_layout_text)

	# 沙沙声：一段 2 秒的循环素材，笔落下时开声音，抬笔时关
	var st = load(SCRIBBLE_SFX)
	if st is AudioStreamWAV:
		var w := st as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	_scribble = AudioStreamPlayer.new()
	_scribble.stream = st
	_scribble.volume_db = -80.0
	add_child(_scribble)

	if OS.has_feature("web") and WEB_CLICK_TO_BEGIN:
		# 网页：浏览器在用户点击前不让播放声音 → 先显示 "click anywhere"，点一下再开始写
		_waiting_begin = true
		_hint_l = _label("click anywhere", 18, TEXT_COLOR, f_start)
		view.add_child(_hint_l)
		_place_label(_hint_l, 0.634, 0.694, get_viewport().get_visible_rect().size.y * 0.022)
		var ht := create_tween()
		ht.tween_interval(0.6)
		ht.tween_property(_hint_l, "modulate:a", 0.85, 1.0)
		ht.tween_callback(func():
			if _hint_l == null or not is_instance_valid(_hint_l):
				return
			var br := _hint_l.create_tween().set_loops()
			br.tween_property(_hint_l, "modulate:a", 0.3, 1.2).set_trans(Tween.TRANS_SINE)
			br.tween_property(_hint_l, "modulate:a", 0.85, 1.2).set_trans(Tween.TRANS_SINE))
	else:
		var tw := create_tween()
		tw.tween_interval(0.8)
		tw.tween_callback(_write_title)


func _begin() -> void:
	# 网页版第一次点击：收起提示，开始写标题
	_waiting_begin = false
	if _hint_l and is_instance_valid(_hint_l):
		labels.erase(_hint_l)
		var h := _hint_l
		_hint_l = null
		var ft := create_tween()
		ft.tween_property(h, "modulate:a", 0.0, 0.35)
		ft.tween_callback(h.queue_free)
	var tw := create_tween()
	tw.tween_interval(0.5)
	tw.tween_callback(_write_title)


func _write_title() -> void:
	# 笔尖匀速从左写到右，一气呵成，中间不停顿；沙沙声跟着连续响，开头和结尾柔和淡入淡出
	if entering:
		return
	var vs := get_viewport().get_visible_rect().size
	var font: Font = _title_l.get_theme_font("font")
	var fs := _title_l.get_theme_font_size("font_size")
	var text_w := font.get_string_size(TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x0 := (vs.x - text_w) * 0.5
	var soft := fs * 0.18
	var x1 := x0 + text_w + soft * 2.0 + fs * 0.3       # 多走一点，确保最后一笔（p 的尾巴、描边）完全出现
	_write_mat.set_shader_parameter("soft", soft)
	_write_mat.set_shader_parameter("mid_y", (TITLE_BOTTOM - TITLE_TOP) * vs.y * 0.5)
	_set_reveal(x0)
	_title_l.modulate.a = 1.0
	_scribble.volume_db = -60.0
	_scribble.play()

	var vt := create_tween()
	vt.tween_property(_scribble, "volume_db", SCRIBBLE_DB, 0.25)
	vt.tween_interval(max(WRITE_TIME - 0.6, 0.1))
	vt.tween_property(_scribble, "volume_db", -60.0, 0.35)
	_vol_tw = vt

	var tw := create_tween()
	tw.tween_method(_set_reveal, x0, x1, WRITE_TIME)           # 匀速，不加缓动
	tw.tween_callback(func():
		_set_reveal(100000.0)
		_scribble.stop())
	tw.tween_interval(0.4)
	tw.tween_property(_start_l, "modulate:a", 1.0, 1.0).set_trans(Tween.TRANS_SINE)


func _set_reveal(x: float) -> void:
	_write_mat.set_shader_parameter("reveal_x", x)


func _layout_text() -> void:
	if _title_l == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var h := vs.y
	var font: Font = _title_l.get_theme_font("font")
	var w_per_px := font.get_string_size(TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0
	var title_px: float = min(h * TITLE_SIZE, vs.x * TITLE_MAX_W / max(w_per_px, 0.01))
	#            label      上边        下边          字号
	_place_label(_title_l, TITLE_TOP, TITLE_BOTTOM, title_px)
	_title_l.add_theme_constant_override("outline_size", maxi(1, int(round(title_px * TITLE_STROKE))))
	if _hint_l and is_instance_valid(_hint_l):
		_place_label(_hint_l, 0.634, 0.694, h * 0.022)
	_place_label(_sub_l,   0.55,      0.60,         h * 0.045)
	_place_label(_start_l, 0.634,     0.694,        h * 0.022)
	var sfs := maxi(10, int(round(h * 0.022)))
	for k in _start_glow.size():
		var g := _start_glow[k]
		g.add_theme_font_size_override("font_size", sfs)
		var o := float(k + 1) / float(_start_glow.size())             # 1/3、2/3、1
		g.add_theme_constant_override("outline_size", maxi(1, int(round(sfs * START_SHADOW_BLUR * o))))


func _place_label(l: Label, top: float, bottom: float, font_px: float) -> void:
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = top
	l.anchor_bottom = bottom
	l.offset_left = 0.0
	l.offset_right = 0.0
	l.offset_top = 0.0
	l.offset_bottom = 0.0
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", maxi(10, int(round(font_px))))


func _label(text: String, size: int, col: Color, font: Font) -> Label:
	var l := Label.new()
	l.text = text
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.modulate.a = 0.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER     # 所有文字居中
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.append(l)
	return l


# ---------------- 进入游戏 ----------------

func enter() -> void:
	if entering:
		return
	entering = true
	if _scribble:
		_scribble.stop()
	for l in labels:
		create_tween().tween_property(l, "modulate:a", 0.0, 0.7)
	cam_override = true
	var from := cam.global_position
	var tw := create_tween()
	tw.tween_method(_fly.bind(from), 0.0, 1.0, 4.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_method(_set_fade, 1.0, 0.0, 1.3).set_delay(3.1)
	tw.tween_interval(0.3)
	tw.tween_callback(func():
		entered.emit()
		queue_free())


func _fly(k: float, from: Vector3) -> void:
	# 顺着梯子往上飞，到门口时正对着门，然后钻进黑漆漆的门洞
	var door_front := Vector3(0.0, DOOR_Y + 1.6, DOOR_Z + 6.0)
	var inside := Vector3(0.0, DOOR_Y + 1.6, DOOR_Z - 0.8)
	var p: Vector3
	if k < 0.8:
		var u := k / 0.8
		var mid := Vector3(0.0, 22.0, -26.0)
		p = from.lerp(mid, u).lerp(mid.lerp(door_front, u), u)       # 一条弧线
	else:
		p = door_front.lerp(inside, (k - 0.8) / 0.2)
	cam.global_position = p
	var look := CAM_LOOK.lerp(Vector3(0.0, DOOR_Y + 1.6, DOOR_Z - 3.0), smoothstep(0.0, 0.75, k))
	cam.look_at(look, Vector3.UP)


func _set_fade(v: float) -> void:
	(view.material as ShaderMaterial).set_shader_parameter("fade", v)

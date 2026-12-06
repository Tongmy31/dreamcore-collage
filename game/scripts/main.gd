extends Node3D
## 梦境浮岛 · 主场景
## 加载所有岛，搭建天空、光照、水面，生成草坪和小花，播放动画。

const WATER_LEVEL := -1.45        # 水面高度：岛边缘的草皮刚好没入水中
const BUBBLE_COUNT := 180         # 肥皂泡数量
const GRID := 0.5                 # 不长草区域的网格大小（米）

# 每座岛：模型、草丛数、小花数、中心不长草的半径（位置在 Blender 里摆好，随模型一起导入）
var islands_cfg := [
	{"id": "01", "scene": "res://assets/island_01_start.glb", "grass": 240000, "flowers": 0, "clear_radius": 0.0,
	 "grass_radius": 33.0, "grass_scale": 0.6, "grass_tile": 8.0, "grass_view": 55.0},
	{"id": "01b", "scene": "res://assets/island_01b_house.glb", "grass": 220000, "flowers": 0, "clear_radius": 0.0,
	 "grass_radius": 33.0, "grass_scale": 0.6, "grass_tile": 8.0, "grass_view": 55.0},
	{"id": "02r", "scene": "res://assets/island_02r_room.glb", "grass": 0, "flowers": 0, "clear_radius": 0.0},
	{"id": "05m", "scene": "res://assets/island_05m_maze.glb", "grass": 650000, "flowers": 0, "clear_radius": 38.2,
	 "grass_radius": 62.0, "grass_scale": 1.0, "grass_tile": 8.0, "grass_view": 45.0, "grass_ring": true},
	{"id": "09u", "scene": "res://assets/island_09u_water.glb", "grass": 0, "flowers": 0, "clear_radius": 0.0},
	{"id": "10e", "scene": "res://assets/island_10e_end.glb", "grass": 0, "flowers": 0, "clear_radius": 0.0},
	{"id": "02", "scene": "res://assets/island_02_security.glb", "grass": 5000, "flowers": 700, "clear_radius": 0.0},
	{"id": "03", "scene": "res://assets/island_03_carousel.glb", "grass": 22000, "flowers": 3000, "clear_radius": 6.0},
	{"id": "04", "scene": "res://assets/island_04_photo.glb", "grass": 5500, "flowers": 700, "clear_radius": 0.0},
	{"id": "05", "scene": "res://assets/island_05_bumper.glb", "grass": 8000, "flowers": 1000, "clear_radius": 0.0},
	{"id": "06", "scene": "res://assets/island_06_shop.glb", "grass": 4000, "flowers": 500, "clear_radius": 0.0},
	{"id": "07", "scene": "res://assets/island_07_coaster.glb", "grass": 11000, "flowers": 1300, "clear_radius": 0.0},
]
const START_ISLAND := "01"
# 测试用：游戏从哪个场景开始（0 正常从头玩 / 1 起点草地 / 2 粉色小房子 / 3 电脑房间 / 4 旋转木马岛 / 5 碰碰车迷宫 / 6 梯子之后的岛）
# 正式交作业前改回 0。运行中也可以按数字键 1～6 直接跳过去。
const DEBUG_START := 0
# 阶段：0 起点草地 → 1 粉色小房子 → 2 房子里的昏暗房间 → 3 浮岛世界
const STAGE_SPACES := [["01"], ["01b"], ["02r"], [], ["05m"], ["09u"], ["10e"]]   # 阶段 3 = 浮岛世界（其余所有岛），阶段 4 = 碰碰车迷宫
const WORLD_STAGE := 3
const WALK_RADIUS := {"01": 29.0, "01b": 29.0, "02r": 4.7, "05m": 110.0, "09u": 72.0, "10e": 6.0}
const MAZE_STAGE := 4
const UNDER_STAGE := 5
const END_FREE_ROAM := false      # 测试用：进结尾场景时跳过闹钟/起床动画，直接站在房间里随便看（交作业前改回 false）
const END_STAGE := 6             # 结尾：在卧室床上醒来，开门是断崖
const UNDERWATER_LOOK := false   # 关掉水下效果：和第一、二个空间一样的天空和光线          # 水下：一模一样的小房子 + 路尽头的巨大摩天轮
const TOON_ISLANDS := ["01", "01b"]   # 风格化（3渲2）样板：先只用在起点草地和小房子岛；清空就恢复原样
const FOG_START := 0.004          # 起点岛：一片草地，没有水
const START_WALK_RADIUS := 29.0   # 起点岛上能走动的范围
const FOG_WORLD := 0.0022
var island_nodes := {}            # id -> 岛的根节点
var island_centers: Array[Vector3] = []
var env: Environment
var fade_rect: ColorRect
var hint_label: Label
var busy := false                 # 播放过场时不能操作
var world_revealed := false
var press_pos := Vector2.ZERO
var hover_door := false
var water: MeshInstance3D
var stage := 0
var puzzle_solved := false      # 房间里的谜题（之后做）；测试时按 P 切换
var leaf_rest := {}               # 门扇关着时的角度
var film_mat: ShaderMaterial
var carousel_speed := 0.0         # 木马平时停着，坐上去才转
var riding := false
var sfx_cache := {}                    # 音效只加载一次，并提前注册成网页的声音样本（避免第一次播放卡顿/延迟）
var creak_t := 1.5                      # 长椅下一次嘎吱响的倒计时
var ride_music: AudioStreamPlayer       # 木马上的八音盒音乐
var car_hum: AudioStreamPlayer          # 碰碰车开车的嗡嗡声
var pc_start_p: AudioStreamPlayer       # 电脑房：开机声
var pc_hum_p: AudioStreamPlayer         # 电脑房：风扇/机箱嗡嗡声（循环）
var ride_t := 0.0
var ride_horse: Node3D
var ride_leaving := false
var carousel_blocker: StaticBody3D
var inventory_slots: Array[Panel] = []
var controls_label: Label
var controls_shown := false
var maze_map: Control
# 碰碰车
const CAR_COLORS := [Color(0.55, 0.86, 0.55), Color(0.74, 0.60, 0.94), Color(0.45, 0.66, 0.96),
	Color(0.50, 0.90, 0.92), Color(1.0, 0.86, 0.38), Color(1.0, 0.60, 0.78)]
const CAR_MAX := 5.5              # 最高速度 米/秒
const CAR_REV := 3.0              # 倒车最高速度
const CAR_ACCEL := 7.0
const CAR_BRAKE := 12.0
const CAR_DRAG := 2.5             # 松开油门后滑行减速
const CAR_TURN := 1.9             # 转向速度（弧度/秒）
const CAR_EYE := 1.3              # 坐在车里的眼睛高度
const NEXT_AFTER_MAZE := "09u"    # 爬完梯子到哪个地方（水下）
const CAR_SCALE := 1.15           # 碰碰车放大倍数
const HEDGE_HEIGHT := 3.0         # 树篱高度（米，Blender 里是 2.2）
var has_driven := false
# 水下
var under_fx: Node3D
var ferris_wheel: Node3D
var ferris_cabins: Array[Node3D] = []
var ferris_pivots: Array[Node3D] = []
var ferris_up: Node3D
var snow: CPUParticles3D
# 太阳花：玩家走近时转过来看着玩家
const SF_LOOK_RADIUS := 16.0
var sf_default := PI               # 平时花盘的朝向：朝着太阳（在 _setup_underwater 里按阳光方向算）
var sf_pos := PackedVector3Array()      # 每棵花的位置（世界坐标）
var sf_center := PackedVector3Array()   # 所在那块的中心
var sf_ang := PackedFloat32Array()      # 现在的朝向
var sf_mm: Array[MultiMesh] = []
var sf_idx := PackedInt32Array()
var sf_grid := {}                       # 6 米一格 → 这一格里有哪些花
var sf_active := {}                     # 正在转动 / 还没转回去的花
var sf_basis_scale := Basis()
# 坐摩天轮
const FERRIS_IDLE_SPEED := 0.035     # 平时的转速（弧度/秒）
const FERRIS_RIDE_SPEED := 0.075     # 坐上去之后转慢一点，从上车到最高处大约 30 秒（原来 0.12，约 18 秒）
var ferris_click: StaticBody3D
var ferris_riding := false
var ferris_cab: MeshInstance3D
var ferris_turned := 0.0
var ferris_top_y := 0.0
var ferris_leaving := false
# 结尾
var alarm: AudioStreamPlayer
var whale: Node3D
var whale_tw: Tween              # 鲸鱼当前这次游动的动画（新的一次开始前先停掉旧的）
var end_cam: Camera3D
var end_door_open := false
var end_whale_started := false
var whale_mats: Array[ShaderMaterial] = []
var whale_from := Vector3.ZERO
var whale_to := Vector3.ZERO
var end_from := Transform3D()
var end_to := Transform3D()
var end_pitch0 := 0.0
var fall_from := Transform3D()
var lean_from: Transform3D
var lean_dz := 1.5
const END_DIST := 140.0          # 最后镜头离房子多远
const END_TITLE_AT := 9.0        # 鲸鱼开始游之后第几秒写出结尾标题
const END_WHALE_TIME := 32.0     # 最后的远景里鲸鱼从左游到右用几秒（越大越慢）
const TitleScreen := preload("res://scripts/title_screen.gd")   # 结尾标题照搬开场页的字体、位置、字号
const HintLabel := preload("res://scripts/hint_label.gd")       # 游戏里所有提示字：和开场页 "game start" 同样的像素字 + 白色投影
const END_PITCH := -0.27         # 最后稍微往下看：房子在画面上方，崖壁和梯子一直到谷底
const ISLAND_R := 19.0           # 圆形浮岛能长草种花的半径
const WHEEL_DIST := 30.0         # 摩天轮离出生点多远（米）
const WHEEL_CLEAR := 8.0         # 摩天轮周围空出的圆形草地半径
var sky_default: Material
var sky_under: ShaderMaterial
const UNDER_SUN := Vector3(0.0, 1.0, -0.55)   # 水下太阳的方向：在头顶偏前方（摩天轮那边）
# 起点：吊在云下面的长椅
const SWING_HEIGHT := 2.4         # 长椅离地多高（米）
const ROPE_LEN := 7.5             # 绳子长度（云在长椅上方多高）
var swing_pivot: Node3D
var swing_bench: Node3D
var title_layer: CanvasLayer      # 开场页
var waking := false               # 还坐在长椅上，等玩家跳下去
var jump_from := Vector3.ZERO
var jump_to := Vector3.ZERO
var cars: Array[CharacterBody3D] = []
var driving_car: CharacterBody3D
var car_vel := Vector3.ZERO
var car_look_yaw := 0.0
var car_look_pitch := 0.0
var car_shake := 0.0
var car_dragging := false
var ladder_base: Node3D
var near_ladder := false
const RIDE_CALM := 18.0           # 慢慢转、看风景的时间（秒）
const RIDE_SPEED := 0.32          # 看风景时的转速
const RIDE_TOP_SPEED := 0.95      # 加速后的最高转速（只是"明显变快"，不会转得眼花）
const RIDE_ACCEL := 5.0           # 加速 + 白光 + 模糊 一共持续多少秒
var pc_open := false              # 正在看电脑屏幕
var pc_layer: CanvasLayer
var pc_viewport: SubViewport
var pc_game: Node2D
var pc_root: Control
var sun: DirectionalLight3D
var fill_light: DirectionalLight3D
var screen_light: OmniLight3D
var space_centers := {}           # id -> 地面中心
var arrivals := {}                # id -> 到达这个空间时玩家的位置和朝向
var door_leaves := {}             # id -> 会打开的门扇
var spawn_xform := Transform3D(Basis(), Vector3(0.0, 1.0, 10.0))

var carousel_root: Node3D
var horses: Array[Node3D] = []
var horse_base_y: Array[float] = []
var bubble_mm: MultiMesh
var bubble_data: Array = []       # 每个泡泡：[位置, 上升速度, 摆动相位, 大小]
var rng := RandomNumberGenerator.new()
var fps_label: Label
var player: CharacterBody3D
var overview_cam: Camera3D
var overview_mode := false
var fps_timer := 0.0


func _ready() -> void:
	rng.seed = 20261125
	_preload_sfx()
	_setup_environment()
	_setup_light()

	for cfg in islands_cfg:
		_load_island(cfg)
	_load_deco("res://assets/deco_islets.glb")
	_set_stage(0)                   # 一开始只看得到起点草地

	_spawn_carousel_blocker()
	_spawn_cars()
	_spawn_water()
	water.visible = world_revealed
	_spawn_bubbles()
	_spawn_player()
	_spawn_overview_camera()
	_spawn_film_filter()
	_spawn_hud()
	_setup_swing()
	_setup_underwater()
	_setup_end_grass()
	if DEBUG_START != 0:
		_jump_to(DEBUG_START - 1)
	else:
		_show_title()                 # 开场页：点一下进入游戏，然后在长椅上醒来


# ---------------- 环境与光照 ----------------

func _setup_environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.9
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
	env.fog_enabled = true
	env.fog_light_color = Color(0.70, 0.66, 0.90)
	env.fog_density = FOG_START
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _setup_light() -> void:
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.90, 0.78)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.rotation_degrees = Vector3(-32.0, -140.0, 0.0)
	add_child(sun)
	# 补光：从太阳对面斜上方来的一点柔光，没有影子，背光面也能看到细节
	fill_light = DirectionalLight3D.new()
	fill_light.light_color = Color(0.88, 0.90, 1.0)
	fill_light.light_energy = 0.40
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-55.0, 40.0, 0.0)
	add_child(fill_light)


# ---------------- 岛和木马的材质 ----------------

# ---------------- 风格化（3渲2）样板 ----------------

var toon_blotch: NoiseTexture2D
const TOON_GRASS_A := Color(0.29, 0.46, 0.26)      # 色调参考：偏灰的橄榄绿草坡
const TOON_GRASS_B := Color(0.42, 0.53, 0.28)      # 远处/斑块：偏暖的黄绿
const TOON_SHADOW := Color(0.16, 0.36, 0.48)        # 阴影：深蓝绿（墙的背光面会映出天空的蓝）
const TOON_RIM := Color(0.92, 0.82, 0.50)
const END_CLIFF_A := Color(0.20, 0.35, 0.17)      # 结尾的崖壁：比崖顶深一点、两种颜色很接近
const END_CLIFF_B := Color(0.26, 0.41, 0.19)


func _toon_blotch() -> NoiseTexture2D:
	# 大块、分了几级的斑驳灰度图（像视频里那张黑白贴图），用来在两种颜色之间过渡
	if toon_blotch == null:
		var nz := FastNoiseLite.new()
		nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		nz.frequency = 0.012
		nz.fractal_octaves = 3
		nz.seed = 11
		var g := Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		g.offsets = PackedFloat32Array([0.0, 0.38, 0.5, 0.62])
		g.colors = PackedColorArray([Color(0, 0, 0), Color(0.34, 0.34, 0.34), Color(0.67, 0.67, 0.67), Color(1, 1, 1)])
		toon_blotch = NoiseTexture2D.new()
		toon_blotch.width = 512
		toon_blotch.height = 512
		toon_blotch.seamless = true
		toon_blotch.noise = nz
		toon_blotch.color_ramp = g
	return toon_blotch


var toon_sky: ShaderMaterial


func _toon_sky() -> ShaderMaterial:
	if toon_sky == null:
		toon_sky = ShaderMaterial.new()
		toon_sky.shader = load("res://shaders/sky.gdshader")
		toon_sky.set_shader_parameter("cloud_amount", 0.0)
		toon_sky.set_shader_parameter("moon_amount", 0.0)          # 月亮先关掉（想要时改成 1.0）
		toon_sky.set_shader_parameter("top_color", Color(0.01, 0.24, 0.51))
		toon_sky.set_shader_parameter("mid_color", Color(0.01, 0.29, 0.55))
		toon_sky.set_shader_parameter("horizon_color", Color(0.02, 0.36, 0.58))
		toon_sky.set_shader_parameter("bottom_color", Color(0.02, 0.36, 0.58))
	return toon_sky


func _toon_mat(a: Color, b: Color, rim := 0.35) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/toon.gdshader")
	m.set_shader_parameter("color_a", a)
	m.set_shader_parameter("color_b", b)
	m.set_shader_parameter("blotch", _toon_blotch())
	m.set_shader_parameter("rim_amount", rim)
	m.set_shader_parameter("shadow_tint", TOON_SHADOW)
	m.set_shader_parameter("rim_color", TOON_RIM)
	return m


func _toon_grass_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/grass_toon.gdshader")
	m.set_shader_parameter("color_a", TOON_GRASS_A)
	m.set_shader_parameter("color_b", TOON_GRASS_B)
	m.set_shader_parameter("blotch", _toon_blotch())
	m.set_shader_parameter("shadow_tint", TOON_SHADOW)
	m.set_shader_parameter("rim_color", TOON_RIM)
	m.set_shader_parameter("rim_amount", 0.5)
	return m


func _toon_rock(mi: MeshInstance3D) -> ShaderMaterial:
	# 岛下面的石头：风格化的粉色岩石，顶上一圈草顺着石头往下长，和草地自然接上
	var c := Color(0.56, 0.46, 0.44)
	var m := _toon_mat(c.darkened(0.04), Color(c.r + 0.06, c.g + 0.02, c.b + 0.08), 0.0)
	var box := mi.global_transform * mi.get_aabb()
	m.set_shader_parameter("moss_top", box.end.y)
	m.set_shader_parameter("moss_depth", clampf(box.size.y * 0.16, 0.8, 4.0))
	m.set_shader_parameter("moss_a", TOON_GRASS_A)          # 和草地完全同一套颜色，接缝看不出来
	m.set_shader_parameter("moss_b", TOON_GRASS_B)
	m.set_shader_parameter("shadow_keep", 0.4)
	return m


var rock_grass_clump: ArrayMesh


func _rock_reach(p: Vector3, depth: float) -> float:
	# 草从石头顶往下长多深：和石头着色器里的算法一样（参差不齐，一条条垂下来）
	var a := (p.x + p.z) * 0.9
	var b := (p.x - p.z) * 2.6
	var n1 := _vn(a, 0.5)
	var n2 := _vn(b, 3.1)
	return depth * (0.2 + 0.8 * (n1 * 0.65 + n2 * 0.35))


func _hsh(x: float, y: float) -> float:
	var v := sin(x * 127.1 + y * 311.7) * 43758.5453
	return v - floorf(v)


func _vn(x: float, y: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := lerpf(_hsh(ix, iy), _hsh(ix + 1.0, iy), fx)
	var b := lerpf(_hsh(ix, iy + 1.0), _hsh(ix + 1.0, iy + 1.0), fx)
	return lerpf(a, b, fy)


func _spawn_rock_grass(mi: MeshInstance3D) -> void:
	# 岛边缘：在石头最上面那一圈真的长出草（顺着石头的坡度），把草地和石头接起来
	var box := mi.global_transform * mi.get_aabb()
	var top := box.end.y
	var depth := clampf(box.size.y * 0.16, 0.8, 4.0)
	if rock_grass_clump == null:
		rock_grass_clump = _make_grass_clump()
	var xf := mi.global_transform
	var xforms: Array[Transform3D] = []
	var r := RandomNumberGenerator.new()
	r.seed = hash(mi.name)
	for sidx in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(sidx)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx = PackedInt32Array(range(verts.size()))
		for i in range(0, idx.size(), 3):
			var p0: Vector3 = xf * verts[idx[i]]
			var p1: Vector3 = xf * verts[idx[i + 1]]
			var p2: Vector3 = xf * verts[idx[i + 2]]
			var c := (p0 + p1 + p2) / 3.0
			if top - c.y > depth * 1.05:
				continue
			var nrm := (p1 - p0).cross(p2 - p0)
			var area := nrm.length() * 0.5
			nrm = nrm.normalized()
			if nrm.dot(c - box.get_center()) < 0.0:
				nrm = -nrm
			if nrm.y < -0.35:
				continue                    # 朝下的石头底面不长草
			var cnt := int(area * 7.0 + r.randf())
			for k in cnt:
				var u := r.randf()
				var v := r.randf()
				if u + v > 1.0:
					u = 1.0 - u
					v = 1.0 - v
				var p := p0 + (p1 - p0) * u + (p2 - p0) * v
				var reach := _rock_reach(p, depth)
				if top - p.y > reach * 0.92:
					continue                # 只长在草盖住的那一片里
				var up := nrm.lerp(Vector3.UP, 0.45).normalized()
				var bas := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, r.randf() * TAU)
				var sc := r.randf_range(0.18, 0.32)
				bas = bas * Basis.from_scale(Vector3(sc * 1.3, sc, sc * 1.3))
				xforms.append(Transform3D(bas, p - up * 0.02))
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rock_grass_clump
	mm.instance_count = xforms.size()
	var center := box.get_center()
	for i in xforms.size():
		var t := xforms[i]
		t.origin -= center
		mm.set_instance_transform(i, t)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "RockGrass_" + String(mi.name)
	mmi.multimesh = mm
	mmi.material_override = _toon_grass_mat()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 160.0
	mmi.visibility_range_end_margin = 10.0
	mi.add_child(mmi)
	mmi.global_position = center
	mmi.global_basis = Basis()


func _toonify_island(island: Node3D) -> void:
	# 把这座岛上的纯色材质换成风格化材质：同样的颜色，再配一个稍亮的颜色做斑驳变化
	for node in island.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var n := String(mi.name)
		if n.ends_with("_ground"):
			mi.material_override = _toon_mat(TOON_GRASS_A, TOON_GRASS_B, 0.0)   # 地面和草同一套颜色
			continue
		var sm := mi.material_override as StandardMaterial3D
		if sm == null or sm.emission_enabled:
			continue                       # 自己会发光的（路灯玻璃）保持原样
		var c := sm.albedo_color
		if c.v < 0.1:
			continue                       # 黑洞洞的门洞、窗洞保持纯黑
		var is_door := n.contains("door_leaf") or n.contains("door_frame") or n.contains("house_leaf") or n.contains("door_knob")
		if not is_door:
			continue                       # 房子、小路、路灯：先保持和其他岛一样的样子，只改门
		if not is_door and c.r > c.g + 0.08 and c.r > c.b + 0.08:
			c.b = maxf(c.b, c.r * 0.93)    # 色调参考：粉色往偏紫的淡粉（丁香粉）靠
			c.g = maxf(c.g, c.r * 0.80)
		var c2 := c.lightened(0.12)
		if n.ends_with("_rock"):
			c2 = Color(c.r + 0.06, c.g + 0.02, c.b + 0.08)
		var tm := _toon_mat(c.darkened(0.04), c2)
		if is_door:
			# 粉色的油漆门（参考：两块凸起嵌板的平板门）：纯色，不加斑驳，细节都在模型的线脚上
			tm.set_shader_parameter("color_a", Color(0.93, 0.58, 0.67))
			tm.set_shader_parameter("color_b", Color(0.93, 0.58, 0.67))
			if n.contains("door_leaf") or n.contains("house_leaf"):
				tm.set_shader_parameter("vcol_shade", 1.0)   # 门板：线脚和凹槽的明暗画在模型里
		if n.contains("door_knob"):
			tm.set_shader_parameter("color_a", Color(0.80, 0.80, 0.83))   # 银色的门把手
			tm.set_shader_parameter("color_b", Color(0.88, 0.88, 0.90))
		if n.begins_with("prop_"):
			tm.set_shader_parameter("shadow_keep", 0.7)     # 门、路灯、房子在背光处保持粉色，只稍微偏冷
		mi.material_override = tm


func _lawn_mat() -> StandardMaterial3D:
	# 草地地面：颜色接近远处草的平均色，没有反光，草变矮消失后地面看起来还是一片草
	var m := _mat(Color(0.26, 0.40, 0.09), 1.0)
	m.metallic_specular = 0.0
	return m


func _mat(color: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _load_island(cfg: Dictionary) -> void:
	var id: String = cfg["id"]
	var island: Node3D = (load(cfg["scene"]) as PackedScene).instantiate()
	island.name = "Island_" + id
	# 第一个岛上的路灯删掉了（用户要求）：灯杆 + 灯罩一起去掉，连带的碰撞、暖光、草地空位都不会再生成
	# 想恢复：删掉下面这几行即可（或用 main.gd.bak_nolamp）
	for lamp_name in ["prop_lamp_post", "prop_lamp_glass"]:
		var lamp_node := island.find_child(lamp_name, true, false)
		if lamp_node:
			lamp_node.get_parent().remove_child(lamp_node)
			lamp_node.free()
	add_child(island)
	island_nodes[id] = island
	_style_island(island)
	if id in TOON_ISLANDS:
		_toonify_island(island)

	var ground := island.find_child("island_%s_ground" % id, true, false) as MeshInstance3D
	if ground == null:
		push_warning("没有找到 island_%s_ground" % id)
		return
	ground.create_trimesh_collision()          # 草地可以走
	if id != "02r":
		island_centers.append(ground.global_position)   # 房间里不要泡泡

	# 不长草的区域：中心圆 + 小路 + 路灯和门的底座
	var info := {"center": ground.global_position, "clear": float(cfg["clear_radius"]), "cells": {},
		"outer": float(cfg.get("grass_radius", 0.0)), "gscale": float(cfg.get("grass_scale", 1.0)),
		"tile": float(cfg.get("grass_tile", 0.0)), "view": float(cfg.get("grass_view", 0.0)),
		"tries": int(cfg.get("grass_tries", 3)), "ring": bool(cfg.get("grass_ring", false))}
	space_centers[id] = ground.global_position
	var path := island.find_child("island_%s_path" % id, true, false) as MeshInstance3D
	if path:
		_mark_mesh_cells(path, info["cells"], 0.25)
	for node in island.find_children("prop_*", "MeshInstance3D", true, false):
		var n := String(node.name)
		if n.contains("lamp_post") or n.contains("door_frame") or n.contains("steps") or n.contains("house_wall"):
			_mark_aabb_cells(node as MeshInstance3D, info["cells"], 0.15)

	var surface := _build_surface_sampler(ground)
	var radius := ground.get_aabb().size.x * 0.5
	_spawn_grass(surface, info, int(cfg["grass"]), id)
	if int(cfg["flowers"]) > 0:
		_spawn_flowers(surface, info, int(cfg["flowers"]), radius, id)

	# 出生点：长椅前面，面朝门
	var sp := island.find_child("island_%s_spawn" % id, true, false) as Node3D
	var door := island.find_child("island_%s_door" % id, true, false) as Node3D
	if sp and door:
		var look := door.global_position - sp.global_position
		look.y = 0.0
		look = look.normalized()
		var pos := sp.global_position + look * 1.1
		pos.y = sp.global_position.y + 0.2
		arrivals[id] = Transform3D(Basis(Vector3.UP, atan2(-look.x, -look.z)), pos)
		if id == START_ISLAND:
			spawn_xform = arrivals[id]
	elif sp:
		# 没有门的空间（迷宫）：面朝 -z（迷宫的方向）
		arrivals[id] = Transform3D(Basis(), sp.global_position + Vector3.UP * 0.2)
	# 会打开的门扇：起点的门往里转，小房子的门往外转
	for pair in [["prop_door_leaf", -105.0], ["prop_house_leaf", 78.0], ["prop_room_leaf", 80.0]]:
		var leaf := island.find_child(pair[0], true, false) as Node3D
		if leaf:
			door_leaves[id] = [leaf, deg_to_rad(pair[1])]
			leaf_rest[id] = leaf.rotation.y


func _load_deco(path: String) -> void:
	var deco: Node3D = (load(path) as PackedScene).instantiate()
	deco.name = "DecoIslets"
	add_child(deco)
	island_nodes["deco"] = deco
	_style_island(deco)


func _in_stage(id: String, n: int) -> bool:
	if n == UNDER_STAGE:
		# 太阳花岛：自己 + 旋转木马那边的浮岛世界都看得到（迷宫、房间等其他空间不显示）
		return id == "09u" or _in_stage(id, WORLD_STAGE)
	if n != WORLD_STAGE:
		return id in STAGE_SPACES[n]
	for k in STAGE_SPACES.size():
		if k != WORLD_STAGE and id in STAGE_SPACES[k]:
			return false
	return true


func _set_stage(n: int) -> void:
	stage = n
	world_revealed = n == WORLD_STAGE or n == UNDER_STAGE   # 太阳花岛也在浮岛世界里，有水面
	if maze_map:
		maze_map.visible = n == MAZE_STAGE
		if n == MAZE_STAGE:
			maze_map.set("player", player)
			var g := (island_nodes["05m"] as Node3D).find_child("island_05m_ground", true, false) as Node3D
			maze_map.set("center", g.global_position)
	# 房间里：没有阳光，几乎没有环境光，只靠电脑屏幕照亮
	var dark := n == 2
	if dark and player:
		# 进房间：视线稍微朝下，正好看到地上的电脑（原来是抬着头的）
		var cam: Camera3D = player.get("cam")
		cam.rotation.x = -0.22
		player.set("pitch", -0.22)
	_pc_ambience(dark)
	if sun:
		sun.visible = not dark
	if fill_light:
		fill_light.visible = not dark
	env.ambient_light_energy = 0.10 if dark else 0.55
	var toon_stage := n <= 1 and not TOON_ISLANDS.is_empty()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if dark else Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.45, 0.50, 0.75)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if dark else Environment.REFLECTION_SOURCE_SKY
	if not dark:
		# 天空现在是深蓝色：环境光改成中性色，免得所有东西都被染成蓝紫
		# 全局光：主要靠四面八方的环境光照亮（像阴天的天光），太阳只是很弱的一点方向感
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.5         # 一半取天空（朝上/朝侧面的面有柔和的明暗），一半是中性色，不会整体变蓝
		env.ambient_light_color = Color(0.86, 0.85, 0.88)
		env.ambient_light_energy = 0.9
	if toon_stage:
		env.ambient_light_energy = 0.85
	env.tonemap_exposure = 1.0 if dark else 0.9
	env.fog_enabled = not dark
	if screen_light:
		screen_light.visible = dark
	if film_mat:
		# 胶片滤镜平时会把暗部提亮成灰紫色；房间里关掉，让黑的地方真的黑
		film_mat.set_shader_parameter("lift", Vector3(0.02, 0.018, 0.035) if dark else Vector3(0.02, 0.012, 0.03))
		film_mat.set_shader_parameter("vignette", 0.45 if dark else 0.26)
		# 风格化样板：去掉写实的柔焦、色差，颗粒也少一点，画面更干净
		film_mat.set_shader_parameter("soft_mix", 0.05 if toon_stage else 0.18)
		film_mat.set_shader_parameter("aberration", 0.25 if toon_stage else 1.0)
		film_mat.set_shader_parameter("grain_amount", 0.02 if toon_stage else 0.04)
		# 色调参考图是干净的中性色：去掉原来暖粉的滤色和偏紫的暗部
		film_mat.set_shader_parameter("tint", Vector3(1.0, 1.0, 1.0) if toon_stage else Vector3(1.03, 0.98, 0.99))
		if toon_stage:
			film_mat.set_shader_parameter("lift", Vector3(0.0, 0.01, 0.02))
	for id in island_nodes:
		(island_nodes[id] as Node3D).visible = _in_stage(id, n)
	if water:
		water.visible = world_revealed
	for child in get_children():
		if child is MultiMeshInstance3D and (String(child.name).begins_with("Grass_") or String(child.name).begins_with("Flowers_")):
			var id := String(child.name).get_slice("_", String(child.name).get_slice_count("_") - 1)
			(child as Node3D).visible = _in_stage(id, n)
	env.fog_density = FOG_WORLD if world_revealed else FOG_START
	if n == END_STAGE:
		env.fog_density = 0.0007          # 结尾的大远景要看得很远
	# 水下：浓浓的蓝绿色水雾（远处的房子慢慢消失在水里），光偏青色，走路慢一点
	var under := UNDERWATER_LOOK and n == UNDER_STAGE
	if sky_default == null:
		sky_default = env.sky.sky_material
		sky_under = ShaderMaterial.new()
		sky_under.shader = load("res://shaders/underwater_sky.gdshader")
		sky_under.set_shader_parameter("sun_dir", UNDER_SUN)
	if under:
		env.sky.sky_material = sky_under
		env.fog_density = 0.0055
		env.fog_light_color = Color(0.03, 0.14, 0.25)
		env.fog_sky_affect = 0.15
		env.ambient_light_color = Color(0.38, 0.58, 0.68)
		env.ambient_light_energy = 0.7
		if sun:
			sun.light_color = Color(0.70, 0.92, 0.98)
			sun.light_energy = 0.6
			sun.look_at_from_position(Vector3.ZERO, -UNDER_SUN.normalized(), Vector3.FORWARD)
	else:
		env.sky.sky_material = _toon_sky()                # 所有场景：第一个场景的纯蓝天空
		env.fog_light_color = Color(0.10, 0.38, 0.56)
		env.fog_sky_affect = 0.0
		if sun:
			sun.light_color = Color(1.0, 0.94, 0.86)
			sun.light_energy = 0.25                           # 太阳很弱：不再是一束直射光，亮面不会白成一片
			sun.rotation_degrees = Vector3(-32.0, -140.0, 0.0)
	if toon_stage:
		env.sky.sky_material = _toon_sky()        # 风格化样板：干净的纯蓝渐变天空，没有云
		env.fog_light_color = Color(0.10, 0.38, 0.56)   # 远处的雾和地平线同一种蓝，草地远处融进天空，没有发白的过渡
	if film_mat:
		film_mat.set_shader_parameter("underwater", 1.0 if under else 0.0)
	if under_fx:
		under_fx.visible = under
	var bub := get_node_or_null("Bubbles") as Node3D
	if bub:
		bub.visible = not under and n != END_STAGE      # 水下和结尾都不要肥皂泡


func _shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


func _screen_mat() -> StandardMaterial3D:
	var m := _mat(Color(0.10, 0.16, 0.16), 0.15)
	m.emission_enabled = true
	m.emission = Color(0.55, 0.85, 0.80)
	m.emission_energy_multiplier = 0.9
	return m


func _setup_hedge(mi: MeshInstance3D) -> void:
	# 毛边：同一个模型叠 6 层，越外层越稀疏
	for i in 6:
		var shell := MeshInstance3D.new()
		shell.mesh = mi.mesh
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/hedge_shell.gdshader")
		m.set_shader_parameter("layer", (i + 1) / 6.0)
		shell.material_override = m
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(shell)
	# 树篱顶上的粉色小花
	var s := _build_surface_sampler(mi)
	var box := mi.global_transform * mi.get_aabb()
	var top_y := box.end.y - 0.5                  # 顶面 + 顶部圆角的上半段
	var xf: Array[Transform3D] = []
	var cols: Array[Color] = []
	var pal := [Color(0.95, 0.66, 0.80), Color(0.90, 0.56, 0.74), Color(0.98, 0.80, 0.88), Color(0.84, 0.62, 0.82),
		Color(1.0, 0.90, 0.94), Color(0.97, 0.50, 0.66)]
	var tries := 0
	var base_y := box.position.y
	var ht := box.size.y
	while xf.size() < 110000 and tries < 1200000:
		tries += 1
		var hit := _sample_surface(s)
		var p: Vector3 = hit[0]
		var nrm: Vector3 = hit[1]
		var patch := sin(p.x * 0.55) * cos(p.z * 0.47) + sin(p.x * 1.7 + p.z * 1.3) * 0.5
		if nrm.y >= 0.45 and p.y >= top_y:
			# 顶上：有的地方开得特别密，有的地方稀一点（但不会空）
			if patch < -0.2 and rng.randf() > 0.45:
				continue
		else:
			# 墙面：花从顶上往下垂挂，越往下越少，一簇一簇的
			var h := clampf((p.y - base_y) / ht, 0.0, 1.0)
			var drip := sin(p.x * 2.3 + p.z * 1.9) * 0.5 + sin(p.x * 0.8 - p.z * 1.1) * 0.5
			var keep := pow(h, 1.6) * (0.55 + drip * 0.45)
			if rng.randf() > keep * 0.75:
				continue
		# 大小不一：大多数是小花，偶尔有大朵的
		var r := rng.randf()
		var sz := rng.randf_range(0.05, 0.10) if r < 0.7 else (rng.randf_range(0.10, 0.16) if r < 0.93 else rng.randf_range(0.17, 0.26))
		var pos := p + nrm * (0.12 + sz * 0.3) + Vector3.UP * sz * 0.4 * maxf(nrm.y, 0.0)
		xf.append(Transform3D(Basis.from_scale(Vector3(sz, sz, sz)), pos))
		var c := (pal[rng.randi() % pal.size()] as Color).lerp(Color.WHITE, rng.randf() * 0.25)
		cols.append(c)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	mm.mesh = quad
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/flower.gdshader")
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = fm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(mmi)
	mmi.global_transform = Transform3D.IDENTITY


func _style_island(island: Node3D) -> void:
	var bulb := _mat(Color(1.0, 0.86, 0.6), 0.4)
	bulb.emission_enabled = true
	bulb.emission = Color(1.0, 0.82, 0.55)
	bulb.emission_energy_multiplier = 1.8
	var lamp_glass := _mat(Color(1.0, 0.92, 0.74), 0.3)
	lamp_glass.emission_enabled = true
	lamp_glass.emission = Color(1.0, 0.82, 0.55)
	lamp_glass.emission_energy_multiplier = 2.2

	# 名字里包含这些字就用对应的材质（按顺序匹配，先具体后笼统）
	var styles := [
		["carousel_canopy", _mat(Color(0.84, 0.50, 0.56), 0.6)],
		["carousel_center", _mat(Color(0.94, 0.88, 0.62), 0.7)],
		["carousel_platform", _mat(Color(0.86, 0.60, 0.64), 0.7)],
		["carousel_poles", _mat(Color(0.80, 0.70, 0.46), 0.4, 0.6)],
		["carousel_horse", _mat(Color(0.96, 0.92, 0.80), 0.5)],
		["carousel_bulbs", bulb],
		["prop_lamp_glass", lamp_glass],
		["prop_door_knob", _mat(Color(0.80, 0.68, 0.44), 0.35, 0.7)],
		["prop_pc_screen", _screen_mat()],
		["room_walls", _shader_mat("res://shaders/room_mural.gdshader")],
		["room_ceiling", _shader_mat("res://shaders/room_ceiling.gdshader")],
		["island_02r_ground", _shader_mat("res://shaders/room_floor.gdshader")],
		["room_knob", _mat(Color(0.80, 0.68, 0.44), 0.35, 0.7)],
		["prop_room", _mat(Color(0.90, 0.88, 0.84), 0.6)],
		["_dark", _mat(Color(0.03, 0.02, 0.03), 1.0)],
		["window_frame", _mat(Color(0.56, 0.72, 0.62), 0.6)],
		["house_leaf", _mat(Color(0.95, 0.92, 0.88), 0.6)],
		["house_trim", _mat(Color(0.95, 0.92, 0.88), 0.6)],
		["house_fixtures", _mat(Color(0.95, 0.92, 0.88), 0.6)],
		["steps_edge", _mat(Color(0.97, 0.90, 0.86), 0.7)],
		["steps", _mat(Color(0.90, 0.60, 0.60), 0.85)],
		["house", _mat(Color(0.93, 0.70, 0.68), 0.9)],
		["prop_", _mat(Color(0.88, 0.60, 0.64), 0.6)],
		["ferris_rotor", _mat(Color(0.84, 0.50, 0.56), 0.5, 0.2)],      # 摩天轮：和木马顶棚一样的玫瑰粉
		["ferris_base", _mat(Color(0.80, 0.70, 0.46), 0.4, 0.6)],       # 底座：木马杆子的旧金色
		["ferris_cab", _mat(Color(0.96, 0.92, 0.80), 0.5)],             # 车厢：木马的奶油白
		["island_09u_ground", _lawn_mat()],
		["island_09u_path", _mat(Color(0.90, 0.66, 0.66), 0.9)],
		["_path", _mat(Color(0.90, 0.66, 0.66), 0.9)],
		["island_01_ground", _lawn_mat()],
		["island_01b_ground", _lawn_mat()],
		["maze_floor", _shader_mat("res://shaders/stone_path.gdshader")],
		["island_05m_ground", _lawn_mat()],
		["maze_hedge", _shader_mat("res://shaders/hedge.gdshader")],
		["_ground", _mat(Color(0.22, 0.36, 0.10), 1.0)],
		["_rock", _mat(Color(0.56, 0.46, 0.44), 0.95)],
	]

	for node in island.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var n := String(mi.name)
		if n.contains("_cloud"):
			mi.visible = false            # 岛贴着水面，不需要挂在边缘的云
			continue
		if n == "island_10e_ground":
			# 结尾：上面是草原，竖直的面是长满草的崖壁（都用第一个场景的风格化草地）
			mi.set_surface_override_material(0, _toon_mat(TOON_GRASS_A, TOON_GRASS_B, 0.0))
			var cliff := _toon_mat(END_CLIFF_A.darkened(0.12), END_CLIFF_B.darkened(0.12), 0.0)
			cliff.set_shader_parameter("blotch_scale", 0.35)        # 细碎的斑点：远看像一层草毯，不是大块迷彩
			mi.set_surface_override_material(1, cliff)
			continue
		if n.ends_with("_ground") and n != "island_02r_ground":
			mi.material_override = _toon_mat(TOON_GRASS_A, TOON_GRASS_B, 0.0)   # 所有草地：和第一个场景一样
			continue
		if n.ends_with("_rock"):
			mi.material_override = _toon_rock(mi)
			_spawn_rock_grass(mi)
			continue
		if n.begins_with("end_"):
			# 结尾的房子和卧室：用模型自带的颜色；墙、地板、家具加碰撞
			if n.begins_with("end_wall") or n == "end_floor":
				mi.create_trimesh_collision()
			elif n.begins_with("end_furn") or n == "end_door_leaf":
				mi.create_convex_collision(true, true)
			if n == "end_ceil":
				var lamp := OmniLight3D.new()
				lamp.light_color = Color(1.0, 0.88, 0.72)
				lamp.light_energy = 0.9
				lamp.omni_range = 7.0
				lamp.position = mi.get_aabb().get_center() + Vector3(0.0, -0.4, 0.0)
				mi.add_child(lamp)
			continue
		for pair in styles:
			if n.contains(pair[0]):
				mi.material_override = pair[1]
				break
		# 道具加碰撞（玻璃、门把手除外）
		# 台阶本身不加碰撞，用看不见的坡道代替，这样可以直接走上去
		if n.begins_with("col_"):
			mi.create_convex_collision(true, true)
			mi.visible = false
			continue
		if n.begins_with("deco_pile_"):
			_make_pile_body(mi)              # 杂物堆：每件都是能被车撞飞的物体
			continue
		if n == "maze_hedge":
			var k := HEDGE_HEIGHT / mi.get_aabb().size.y
			mi.position.y += mi.get_aabb().position.y * (1.0 - k)   # 底部贴地，往上长高
			mi.scale.y *= k
			mi.create_trimesh_collision()
			_setup_hedge(mi)
		elif n == "maze_floor":
			mi.create_trimesh_collision()
		elif n.begins_with("prop_room"):
			# 房间：墙和天花板按精确形状；只有门扇能点；门框等不加碰撞
			if n == "prop_room_walls" or n == "prop_room_ceiling":
				mi.create_trimesh_collision()
			elif n == "prop_room_leaf":
				mi.create_convex_collision(true, true)
		elif n == "prop_pc_screen":
			# 屏幕的光：房间里唯一的光源
			screen_light = OmniLight3D.new()
			screen_light.light_color = Color(0.62, 0.90, 0.85)
			screen_light.light_energy = 1.6
			screen_light.omni_range = 8.0
			screen_light.omni_attenuation = 1.3
			screen_light.position = mi.get_aabb().get_center() + Vector3(0.0, 0.05, -0.35)
			mi.add_child(screen_light)
			screen_light.visible = false
		elif n.begins_with("prop_house"):
			# 小房子：墙按精确形状，门扇和烟囱按外形；门框、窗框等装饰不加碰撞，免得挡住门
			if n == "prop_house_wall":
				mi.create_trimesh_collision()
			elif n == "prop_house_leaf" or n == "prop_house_chimney":
				mi.create_convex_collision(true, true)
		elif n.begins_with("prop_pc"):
			pass
		elif n.begins_with("prop_") and not n.contains("glass") and not n.contains("knob") and not n.contains("door_leaf") \
				and not n.begins_with("prop_steps"):
			mi.create_convex_collision(true, true)
		# 路灯里放一盏暖光
		if n == "prop_lamp_glass":
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.80, 0.55)
			light.light_energy = 1.2
			light.omni_range = 7.0
			light.position = mi.get_aabb().get_center()
			mi.add_child(light)

	var root := island.find_child("carousel_root", true, false) as Node3D
	if root:
		carousel_root = root
		for child in carousel_root.get_children():
			if String(child.name).begins_with("carousel_horse"):
				horses.append(child)
				horse_base_y.append(child.position.y)


# ---------------- 不长草的区域（用网格记录） ----------------

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / GRID), floori(p.z / GRID))


func _mark_mesh_cells(mi: MeshInstance3D, cells: Dictionary, margin: float) -> void:
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var xf := mi.global_transform
	var reach := int(ceil(margin / GRID)) + 1
	for v in verts:
		var w: Vector3 = xf * v
		var c := _cell(w)
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var cc := Vector2i(c.x + dx, c.y + dz)
				var center := Vector2((cc.x + 0.5) * GRID, (cc.y + 0.5) * GRID)
				if center.distance_to(Vector2(w.x, w.z)) < margin + GRID * 0.7:
					cells[cc] = true
	# 小路是一条带子，顶点之间的空隙也要填上：沿着三角形再撒一遍点
	var idx: PackedInt32Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		var a: Vector3 = xf * verts[idx[i]]
		var b: Vector3 = xf * verts[idx[i + 1]]
		var c2: Vector3 = xf * verts[idx[i + 2]]
		for k in 6:
			var u := randf()
			var t := randf()
			if u + t > 1.0:
				u = 1.0 - u
				t = 1.0 - t
			cells[_cell(a + (b - a) * u + (c2 - a) * t)] = true


func _mark_aabb_cells(mi: MeshInstance3D, cells: Dictionary, margin: float) -> void:
	var box := mi.global_transform * mi.get_aabb()
	var x := box.position.x - margin
	while x < box.end.x + margin:
		var z := box.position.z - margin
		while z < box.end.z + margin:
			cells[_cell(Vector3(x, 0.0, z))] = true
			z += GRID * 0.5
		x += GRID * 0.5


func _blocked(p: Vector3, info: Dictionary) -> bool:
	var c: Vector3 = info["center"]
	var d := Vector2(p.x - c.x, p.z - c.z).length()
	if float(info["clear"]) > 0.0 and d < float(info["clear"]):
		return true
	if float(info.get("outer", 0.0)) > 0.0 and d > float(info["outer"]):
		return true
	return (info["cells"] as Dictionary).has(_cell(p))


# ---------------- 在地面上随机取点 ----------------

func _build_surface_sampler(mi: MeshInstance3D) -> Dictionary:
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		idx = arrays[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		for i in verts.size():
			idx.append(i)

	var xf := mi.global_transform
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var c := PackedVector3Array()
	var cum := PackedFloat32Array()
	var total := 0.0
	for i in range(0, idx.size(), 3):
		var p0: Vector3 = xf * verts[idx[i]]
		var p1: Vector3 = xf * verts[idx[i + 1]]
		var p2: Vector3 = xf * verts[idx[i + 2]]
		total += (p1 - p0).cross(p2 - p0).length() * 0.5
		a.append(p0)
		b.append(p1)
		c.append(p2)
		cum.append(total)
	return {"a": a, "b": b, "c": c, "cum": cum, "total": total}


func _sample_surface(s: Dictionary) -> Array:
	var cum: PackedFloat32Array = s["cum"]
	var i: int = mini(cum.bsearch(rng.randf() * float(s["total"])), cum.size() - 1)
	var u := rng.randf()
	var v := rng.randf()
	if u + v > 1.0:
		u = 1.0 - u
		v = 1.0 - v
	var p0: Vector3 = s["a"][i]
	var p1: Vector3 = s["b"][i]
	var p2: Vector3 = s["c"][i]
	var n := (p1 - p0).cross(p2 - p0).normalized()
	if n.y < 0.0:
		n = -n
	return [p0 + (p1 - p0) * u + (p2 - p0) * v, n]


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x, p.z).length()


# ---------------- 草坪 ----------------

func _make_grass_clump(blades := 5) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for k in blades:
		var ang := r.randf() * TAU
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var off := Vector3(r.randf_range(-0.08, 0.08), 0.0, r.randf_range(-0.08, 0.08))
		var h := r.randf_range(0.7, 1.0)
		var w := 0.04
		var lean := Vector3(r.randf_range(-0.18, 0.18), 0.0, r.randf_range(-0.18, 0.18))
		var b0 := off - dir * w
		var b1 := off + dir * w
		var m0 := off - dir * w * 0.6 + Vector3(0.0, h * 0.5, 0.0) + lean * 0.4
		var m1 := off + dir * w * 0.6 + Vector3(0.0, h * 0.5, 0.0) + lean * 0.4
		var tip := off + Vector3(0.0, h, 0.0) + lean
		for p in [b0, b1, m1, b0, m1, m0, m0, m1, tip]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.0, p.y))
			st.add_vertex(p)
	return st.commit()


func _spawn_grass(surface: Dictionary, info: Dictionary, count: int, id: String) -> void:
	var xforms: Array[Transform3D] = []
	var tries := 0
	var c3: Vector3 = info["center"]
	var r0: float = info["clear"]
	var r1: float = info["outer"]
	while xforms.size() < count and tries < count * int(info["tries"]):
		tries += 1
		var p: Vector3
		var n := Vector3.UP
		if info["ring"]:
			# 方形迷宫外面的草地：在圆里均匀取点，跳过迷宫本身（clear = 迷宫半边长）
			var ang := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * r1
			p = c3 + Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
			var lx := p.x - c3.x
			var lz := p.z - c3.z
			if absf(lx) < r0 and absf(lz) < r0:
				continue
			if lx > -9.3 and lx < 0.3 and lz > 37.2 and lz < 47.5:
				continue                                   # 迷宫入口那一小段石板路上不长草
		else:
			var hit := _sample_surface(surface)
			p = hit[0]
			n = hit[1]
			if _blocked(p, info) or p.y < WATER_LEVEL - 0.05:
				continue
		var up := Vector3.UP.lerp(n, 0.5).normalized()
		var bas := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
		var s := rng.randf_range(0.28, 0.5) * float(info["gscale"])
		bas = bas * Basis.from_scale(Vector3(s * 1.3, s, s * 1.3))
		xforms.append(Transform3D(bas, p - up * 0.02))

	# 按格子分块：每块单独渲染，看不见的块直接跳过，远处的块不画
	var tile: float = info["tile"]
	var buckets := {}
	for xf in xforms:
		var key := Vector2i(floori(xf.origin.x / tile), floori(xf.origin.z / tile)) if tile > 0.0 else Vector2i.ZERO
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(xf)

	var grass_mat := _toon_grass_mat()          # 所有岛的草：第一个场景的风格化草
	if float(info["view"]) > 0.0:
		# 远处的草慢慢变矮、贴到地上，再消失：不会出现一圈"草突然没了"的边
		grass_mat.set_shader_parameter("fade_far", float(info["view"]))
	var clump := _make_grass_clump()
	var k := 0
	for key in buckets:
		var list: Array = buckets[key]
		var center := Vector3.ZERO
		for xf in list:
			center += (xf as Transform3D).origin
		center /= float(list.size())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = clump
		mm.instance_count = list.size()
		for i in list.size():
			var t: Transform3D = list[i]
			t.origin -= center                 # 以格子中心为原点，远近按格子中心算
			mm.set_instance_transform(i, t)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Grass_t%d_%s" % [k, id]
		mmi.position = center
		mmi.multimesh = mm
		mmi.material_override = grass_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if float(info["view"]) > 0.0:
			mmi.visibility_range_end = float(info["view"]) + 10.0     # 等草完全变矮之后才不画
			mmi.visibility_range_end_margin = 4.0
		add_child(mmi)
		k += 1


# ---------------- 小花：一簇簇长在岛的外圈 ----------------

func _spawn_flowers(surface: Dictionary, info: Dictionary, count: int, radius: float, id: String) -> void:
	var palette := [
		Color(0.93, 0.56, 0.68), Color(0.86, 0.44, 0.60), Color(0.96, 0.78, 0.84),
		Color(0.78, 0.58, 0.86), Color(1.0, 0.94, 0.86), Color(0.98, 0.70, 0.76),
	]
	# 花簇中心：大多在外圈
	var c3: Vector3 = info["center"]
	var centers: Array[Vector2] = []
	for i in int(46.0 * radius / 12.5):
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(radius * 0.6, radius)
		centers.append(Vector2(c3.x, c3.z) + Vector2(cos(ang), sin(ang)) * rad)

	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var tries := 0
	while xforms.size() < count and tries < count * 25:
		tries += 1
		var hit := _sample_surface(surface)
		var p: Vector3 = hit[0]
		var n: Vector3 = hit[1]
		if _blocked(p, info) or p.y < WATER_LEVEL:
			continue
		var q := Vector2(p.x, p.z)
		var near := false
		var cluster := 0
		for ci in centers.size():
			if q.distance_to(centers[ci]) < 1.6:
				near = true
				cluster = ci
				break
		# 花簇里密，花簇外偶尔零星一朵
		if not near and rng.randf() > 0.04:
			continue
		var s := rng.randf_range(0.13, 0.22)
		var pos := p + n * rng.randf_range(0.2, 0.42)
		xforms.append(Transform3D(Basis.from_scale(Vector3(s, s, s)), pos))
		var col: Color = palette[(cluster + (1 if rng.randf() < 0.25 else 0)) % palette.size()]
		colors.append(col.lerp(Color.WHITE, rng.randf() * 0.15))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mm.mesh = quad
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])

	var flower_mat := ShaderMaterial.new()
	flower_mat.shader = load("res://shaders/flower.gdshader")
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Flowers_" + id
	mmi.multimesh = mm
	mmi.material_override = flower_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# ---------------- 水面 ----------------

func _spawn_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900.0, 900.0)
	var water_mat := ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	water = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = water_mat
	water.position.y = WATER_LEVEL
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


# ---------------- 肥皂泡 ----------------

func _spawn_bubbles() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 20
	sphere.rings = 10
	bubble_mm = MultiMesh.new()
	bubble_mm.transform_format = MultiMesh.TRANSFORM_3D
	bubble_mm.mesh = sphere
	bubble_mm.instance_count = BUBBLE_COUNT
	for i in BUBBLE_COUNT:
		var base: Vector3 = island_centers[i % island_centers.size()]
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(2.0, 30.0)
		var pos := base + Vector3(cos(ang) * rad, rng.randf_range(WATER_LEVEL, 16.0), sin(ang) * rad)
		var size := rng.randf_range(0.08, 0.55) if rng.randf() < 0.85 else rng.randf_range(0.6, 1.2)
		bubble_data.append([pos, rng.randf_range(0.15, 0.45), rng.randf() * TAU, size])

	var bubble_mat := ShaderMaterial.new()
	bubble_mat.shader = load("res://shaders/bubble.gdshader")
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Bubbles"
	mmi.multimesh = bubble_mm
	mmi.material_override = bubble_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_update_bubbles(0.0)


func _update_bubbles(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in bubble_data.size():
		var d: Array = bubble_data[i]
		var pos: Vector3 = d[0]
		pos.y += float(d[1]) * delta
		if pos.y > 18.0:
			pos.y = WATER_LEVEL + 0.2
		d[0] = pos
		var sway := Vector3(sin(t * 0.6 + float(d[2])) * 0.6, 0.0, cos(t * 0.45 + float(d[2])) * 0.6)
		var s: float = d[3]
		bubble_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), pos + sway))


# ---------------- 玩家与相机 ----------------

func _spawn_carousel_blocker() -> void:
	# 木马外围一圈看不见的墙（以后坐木马时再打开）
	var body := StaticBody3D.new()
	body.name = "CarouselBlocker"
	carousel_blocker = body
	var shape := CylinderShape3D.new()
	shape.radius = 5.9
	shape.height = 9.0
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 4.5
	body.add_child(col)
	add_child(body)
	if carousel_root:
		body.global_position = carousel_root.global_position


func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(load("res://scripts/player.gd"))
	player.set("water_level", WATER_LEVEL)
	add_child(player)
	player.global_transform = spawn_xform
	player.call("make_current")


func _spawn_overview_camera() -> void:
	overview_cam = Camera3D.new()
	overview_cam.set_script(load("res://scripts/orbit_camera.gd"))
	overview_cam.set("target", Vector3(0.0, 6.0, 0.0))
	overview_cam.set("distance", 85.0)
	add_child(overview_cam)
	_set_overview(false)


func _set_overview(on: bool) -> void:
	overview_mode = on
	overview_cam.set_process(on)
	overview_cam.set_process_unhandled_input(on)
	player.set_physics_process(not on)
	player.set_process_unhandled_input(not on)
	if on:
		overview_cam.make_current()
	else:
		player.call("make_current")


func _unhandled_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm and driving_car and car_dragging and not busy:
		driving_car.rotate_y(-mm.relative.x * 0.004)        # 拖鼠标 = 转动整辆车
		car_look_pitch = clampf(car_look_pitch - mm.relative.y * 0.004, -0.8, 0.6)
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or busy or overview_mode or pc_open:
		return
	if mb.pressed:
		press_pos = mb.position
		car_dragging = true
		return
	car_dragging = false
	if mb.position.distance_to(press_pos) < 6.0:      # 松开时几乎没动 = 点击
		if driving_car:
			if near_ladder:
				_get_out_at_ladder()
			return
		var hit := _pick(mb.position)
		if _is_car(hit):
			_start_drive(hit["collider"] as CharacterBody3D)
		elif _is_ferris(hit):
			_start_ferris()
		elif _is_end_door(hit):
			_open_end_door()
		elif _is_door(hit):
			_open_door()
		elif _is_pc(hit):
			_open_pc()
		elif _is_carousel(hit):
			_start_ride()


func _pick(screen_pos: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 4.0      # 只能点 4 米以内的东西
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _is_door(hit: Dictionary) -> bool:
	if hit.is_empty() or stage >= WORLD_STAGE:
		return false
	var node := hit["collider"] as Node
	while node:
		var nn := String(node.name)
		if nn.contains("door") or nn.contains("house_leaf") or nn.contains("room_leaf"):
			return true
		node = node.get_parent()
	return false


func _is_pc(hit: Dictionary) -> bool:
	if hit.is_empty() or stage != 2:
		return false
	var node := hit["collider"] as Node
	while node:
		if String(node.name).begins_with("prop_pc") or String(node.name).begins_with("col_pc"):
			return true
		node = node.get_parent()
	return false


# ---------------- 电脑屏幕（像素小游戏） ----------------

func _build_pc_screen() -> void:
	pc_layer = CanvasLayer.new()
	pc_layer.layer = 3
	pc_layer.visible = false
	add_child(pc_layer)

	pc_viewport = SubViewport.new()
	pc_viewport.size = Vector2i(640, 360)
	pc_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	pc_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pc_game = (load("res://minigame/heart_catcher.tscn") as PackedScene).instantiate()
	pc_game.connect("leave", func():
		if pc_open and busy:
			_close_pc())
	pc_game.process_mode = Node.PROCESS_MODE_DISABLED
	pc_viewport.add_child(pc_game)
	pc_layer.add_child(pc_viewport)
	pc_game.connect("won", _on_pc_won)

	pc_root = Control.new()
	pc_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pc_root.mouse_filter = Control.MOUSE_FILTER_STOP
	pc_layer.add_child(pc_root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.18)     # 很淡的一层，背后能看到房间
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc_root.add_child(dim)

	# 显示器外框（米白色塑料），屏幕 768×432 = 小游戏画面的 1.2 倍
	var sw := 768.0
	var sh := 432.0
	var bezel := _panel(Vector2(sw + 110, sh + 150), Color(0.83, 0.80, 0.71), 34, Color(0.62, 0.59, 0.51))
	bezel.set_anchors_preset(Control.PRESET_CENTER)
	bezel.position = -bezel.size / 2.0
	pc_root.add_child(bezel)
	var recess := _panel(Vector2(sw + 36, sh + 36), Color(0.30, 0.29, 0.26), 26, Color(0.20, 0.19, 0.17))
	recess.position = Vector2(37, 37)
	bezel.add_child(recess)
	var screen := TextureRect.new()
	screen.texture = pc_viewport.get_texture()
	screen.size = Vector2(sw, sh)
	screen.position = Vector2(18, 18)
	screen.stretch_mode = TextureRect.STRETCH_SCALE
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var crt := ShaderMaterial.new()
	crt.shader = load("res://shaders/crt.gdshader")
	screen.material = crt
	recess.add_child(screen)
	# 下面的品牌字样、通风槽和电源灯
	var brand := Label.new()
	brand.text = "DREAM PC  2003"
	brand.add_theme_font_size_override("font_size", 15)
	brand.add_theme_color_override("font_color", Color(0.45, 0.43, 0.38))
	brand.position = Vector2(46, sh + 92)
	bezel.add_child(brand)
	for i in 8:
		var slot := ColorRect.new()
		slot.color = Color(0.66, 0.63, 0.55)
		slot.size = Vector2(26, 3)
		slot.position = Vector2(sw / 2.0 - 40 + 0.0, sh + 92 + i * 0.0) + Vector2(0, 0)
		slot.position = Vector2(sw / 2.0 + 10 + (i % 4) * 34, sh + 94 + (i / 4) * 8)
		bezel.add_child(slot)
	var led := _panel(Vector2(12, 12), Color(0.35, 0.95, 0.45), 6, Color(0.2, 0.5, 0.25))
	led.position = Vector2(sw + 50, sh + 96)
	bezel.add_child(led)
	var tip := Button.new()
	tip.flat = true
	tip.focus_mode = Control.FOCUS_NONE
	tip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tip.pressed.connect(func():
		if pc_open and busy:
			_close_pc())
	tip.add_theme_color_override("font_hover_color", Color(1, 1, 1, 0.95))
	tip.text = "Click here to leave the computer"
	tip.add_theme_font_size_override("font_size", 14)
	tip.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	tip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	tip.position.y -= 26
	tip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tip.alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc_root.add_child(tip)


func _panel(sz: Vector2, col: Color, radius: int, border: Color) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 18
	p.add_theme_stylebox_override("panel", sb)
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _open_pc() -> void:
	if pc_layer == null:
		_build_pc_screen()
	busy = true
	pc_open = true
	if pc_hum_p:
		create_tween().tween_property(pc_hum_p, "volume_db", -12.0, 0.6)     # 玩游戏时机箱声压低
	hint_label.text = ""
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	# 镜头往屏幕推近，再切到放大的显示器
	var cam: Camera3D = player.get("cam")
	var tw := create_tween()
	tw.tween_property(cam, "fov", 30.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		pc_layer.visible = true
		pc_root.modulate.a = 0.0
		pc_root.scale = Vector2(0.96, 0.96)
		pc_root.pivot_offset = get_viewport().get_visible_rect().size / 2.0
		pc_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		pc_game.process_mode = Node.PROCESS_MODE_INHERIT)
	tw.tween_property(pc_root, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(pc_root, "scale", Vector2.ONE, 0.35)


func _close_pc() -> void:
	var cam: Camera3D = player.get("cam")
	var tw := create_tween()
	tw.tween_property(pc_root, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func():
		pc_layer.visible = false
		pc_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		pc_game.process_mode = Node.PROCESS_MODE_DISABLED)
	tw.tween_property(cam, "fov", 55.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if pc_hum_p:
		tw.parallel().tween_property(pc_hum_p, "volume_db", -4.0, 0.8)
	tw.tween_callback(func():
		pc_open = false
		busy = false
		player.set_physics_process(true)
		player.set_process_unhandled_input(true))


func _on_pc_won() -> void:
	puzzle_solved = true            # 拿到门票：身后的门会通往旋转木马岛


func _is_carousel(hit: Dictionary) -> bool:
	if hit.is_empty() or stage != WORLD_STAGE or riding:
		return false
	return (hit["collider"] as Node) == carousel_blocker


func _start_ride() -> void:
	# 选离玩家最近的一匹马坐上去
	var best := INF
	for h in horses:
		var d := h.global_position.distance_to(player.global_position)
		if d < best:
			best = d
			ride_horse = h
	busy = true
	riding = true
	ride_leaving = false
	ride_t = 0.0
	player.set_physics_process(false)                 # 不能走，但还能转视角
	carousel_blocker.process_mode = Node.PROCESS_MODE_DISABLED
	fade_rect.color = Color(1.0, 0.97, 0.98, 0.0)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.4)
	tw.tween_callback(func():
		_place_on_horse()
		# 面朝木马前进的方向（切线方向），看外面的风景
		var out := ride_horse.global_position - carousel_root.global_position
		out.y = 0.0
		var tangent := out.cross(Vector3.UP).normalized()      # 马头朝的方向
		player.rotation.y = atan2(-tangent.x, -tangent.z)
		_play_sfx("res://assets/audio/carousel_windup.ogg", -3.0))     # 上马：先是上发条、开始转
	tw.tween_property(fade_rect, "color:a", 0.0, 0.6)
	tw.tween_interval(1.3)
	tw.tween_callback(func():
		# 发条上好：八音盒音乐响起来，音高跟着木马转速走
		if riding and not ride_leaving:
			ride_music = AudioStreamPlayer.new()
			ride_music.stream = _sfx_stream("res://assets/audio/carousel_musicbox.ogg")
			ride_music.volume_db = -5.0
			add_child(ride_music)
			ride_music.play())


func _place_on_horse() -> void:
	# 眼睛大约在马背上方 1.3 米（玩家原点在脚下，眼高 1.6）
	player.global_position = ride_horse.global_position + Vector3(0.0, -0.3, 0.0)


func _update_ride(delta: float) -> void:
	ride_t += delta
	var target: float
	if ride_t < RIDE_CALM:
		target = RIDE_SPEED
		carousel_speed = move_toward(carousel_speed, target, delta * 0.15)
	else:
		# 最后：平滑地加速，同时画面慢慢变白、变模糊
		var a := clampf((ride_t - RIDE_CALM) / RIDE_ACCEL, 0.0, 1.0)
		var e := a * a * (3.0 - 2.0 * a)
		carousel_speed = lerpf(RIDE_SPEED, RIDE_TOP_SPEED, e)
		fade_rect.color.a = pow(a, 1.8)
		if ride_music:
			ride_music.pitch_scale = lerpf(1.0, 1.3, e)          # 越转越快，音乐也越来越尖、越来越快
			ride_music.volume_db = lerpf(-5.0, -14.0, a)
		if film_mat:
			film_mat.set_shader_parameter("softness", 1.0 + e * 9.0)
			film_mat.set_shader_parameter("soft_mix", 0.18 + e * 0.75)
		if a >= 1.0 and not ride_leaving:
			_end_ride(true)
	if ride_music and ride_t < RIDE_CALM:
		ride_music.pitch_scale = clampf(0.8 + 0.2 * carousel_speed / RIDE_SPEED, 0.8, 1.0)
	# 视角跟着木马一起转
	player.rotate_y(-delta * carousel_speed)
	if ride_horse:
		_place_on_horse()
		var cam: Camera3D = player.get("cam")
		var i := horses.find(ride_horse)
		var t := Time.get_ticks_msec() / 1000.0
		var amp := clampf(carousel_speed / RIDE_SPEED, 0.0, 1.0)
		cam.rotation.z = sin(t * 2.2 + i * 0.9 + 1.2) * 0.025 * amp


func _end_ride(to_next: bool) -> void:
	ride_leaving = true
	_fade_out_free(ride_music, 0.5 if to_next else 1.0)
	ride_music = null
	hint_label.text = ""
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.2 if to_next else 0.4)
	tw.tween_callback(func():
		riding = false
		carousel_speed = 0.0
		(player.get("cam") as Camera3D).rotation.z = 0.0
		if film_mat:
			film_mat.set_shader_parameter("softness", 1.0)
			film_mat.set_shader_parameter("soft_mix", 0.18)
		carousel_blocker.process_mode = Node.PROCESS_MODE_INHERIT
		if to_next:
			_set_stage(MAZE_STAGE)                      # 坐完木马 → 碰碰车迷宫
			player.global_transform = arrivals["05m"]
		else:
			# 下马：站到木马旁边的草地上
			var out := player.global_position - carousel_root.global_position
			out.y = 0.0
			var p := carousel_root.global_position + out.normalized() * 7.0
			player.global_position = _ground_at(p) + Vector3.UP * 0.3
		player.set("velocity", Vector3.ZERO))
	tw.tween_interval(0.5 if to_next else 0.1)
	tw.tween_property(fade_rect, "color:a", 0.0, 1.6 if to_next else 0.5)
	tw.tween_callback(func():
		busy = false
		player.set_physics_process(true))


func _ground_at(p: Vector3) -> Vector3:
	var top := Vector3(p.x, p.y + 40.0, p.z)
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 80.0))
	return hit["position"] if not hit.is_empty() else p


func _island_arrival(id: String, look_at_id: String) -> Transform3D:
	var g := (island_nodes[id] as Node3D).find_child("island_%s_ground" % id, true, false) as Node3D
	var pos := _ground_at(g.global_position)
	var other := (island_nodes[look_at_id] as Node3D).find_child("island_%s_ground" % look_at_id, true, false) as Node3D
	var look := other.global_position - pos
	look.y = 0.0
	return Transform3D(Basis(Vector3.UP, atan2(-look.x, -look.z)), pos + Vector3.UP * 0.3)


const SFX_FILES := ["door_open.mp3", "land_grass.wav", "ferris_music.ogg", "end_music.ogg",
	"step_1.wav", "step_2.wav", "step_3.wav", "step_4.wav", "step_5.wav", "step_6.wav",
	"pc_startup.ogg", "carousel_windup.ogg", "carousel_musicbox.ogg", "car_hum.wav", "car_bump.wav", "item_knock.wav",
	"ladder_step_1.wav", "ladder_step_2.wav", "mg_start.wav", "mg_heart.wav", "mg_nail.wav", "mg_fail.wav", "mg_win.wav", "whale_call.wav"]


func _preload_sfx() -> void:
	# 游戏一开始就把所有声音读进来；网页版再把它们注册成样本，播放时就不用临时准备
	var files: Array = SFX_FILES.map(func(f): return "res://assets/audio/" + f)
	if _creak_path() != "":
		files.append(_creak_path())
	for f in files:
		var st := _sfx_stream(f)
		if st and OS.has_feature("web") and AudioServer.has_method("register_stream_as_sample"):
			AudioServer.call("register_stream_as_sample", st)


func _creak_path() -> String:
	# 长椅嘎吱声：用 audio 文件夹里的 bench_creak（wav / ogg / mp3 都行）；没有这个文件就不响
	for ext in ["wav", "ogg", "mp3"]:
		var p: String = "res://assets/audio/bench_creak." + str(ext)
		if ResourceLoader.exists(p):
			return p
	return ""


func _sfx_stream(path: String) -> AudioStream:
	if not sfx_cache.has(path):
		sfx_cache[path] = load(path)
	return sfx_cache[path]


func _play_sfx(path: String, volume_db := 0.0, pitch := 1.0) -> void:
	# 播放一次性音效（播完自动删掉）
	var st := _sfx_stream(path)
	if st == null:
		return
	var ap := AudioStreamPlayer.new()
	ap.stream = st
	ap.volume_db = volume_db
	ap.pitch_scale = pitch
	add_child(ap)
	ap.play()
	ap.finished.connect(ap.queue_free)


func _loop_player(path: String, volume_db: float) -> AudioStreamPlayer:
	# 循环播放的声音（环境音、引擎声）
	var st = _sfx_stream(path)
	if st is AudioStreamWAV:
		var w := st as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	elif st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	var ap := AudioStreamPlayer.new()
	ap.stream = st
	ap.volume_db = volume_db
	add_child(ap)
	return ap


func _fade_out_free(ap: AudioStreamPlayer, t := 0.6) -> void:
	if ap == null or not is_instance_valid(ap):
		return
	var tw := create_tween()
	tw.tween_property(ap, "volume_db", -50.0, t)
	tw.tween_callback(ap.queue_free)


func _pc_ambience(on: bool) -> void:
	# 电脑房：一进门响一段电脑开机的声音，之后就安静了
	if on:
		if pc_start_p:
			return
		pc_start_p = AudioStreamPlayer.new()
		pc_start_p.stream = _sfx_stream("res://assets/audio/pc_startup.ogg")
		pc_start_p.volume_db = -8.0
		add_child(pc_start_p)
		pc_start_p.play()
		pc_start_p.finished.connect(pc_start_p.queue_free)
	else:
		if pc_start_p and is_instance_valid(pc_start_p):
			_fade_out_free(pc_start_p, 0.8)
		pc_start_p = null


func _ladder_clank(i: int) -> void:
	_play_sfx("res://assets/audio/ladder_step_%d.wav" % (i % 2 + 1), -3.0 - float(i) * 0.35, randf_range(0.93, 1.07))


func _open_door() -> void:
	busy = true
	_play_sfx("res://assets/audio/door_open.mp3", -2.0)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	hint_label.text = ""
	var tw := create_tween()
	var entry: Array = door_leaves.get(STAGE_SPACES[stage][0], []) if stage < WORLD_STAGE else []
	if not entry.is_empty():
		var leaf: Node3D = entry[0]
		tw.tween_property(leaf, "rotation:y", leaf.rotation.y + float(entry[1]), 1.6)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if stage == 1:
		# 走进黑暗的门洞：镜头往前推，画面渐黑
		fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
		var fwd := -player.global_transform.basis.z
		tw.tween_interval(0.3)
		tw.tween_property(player, "global_position", player.global_position + fwd * 1.6, 1.4)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(fade_rect, "color:a", 1.0, 1.4)
	else:
		fade_rect.color = Color(1.0, 0.97, 0.98, 0.0)
		tw.tween_property(fade_rect, "color:a", 1.0, 1.0)
	tw.tween_callback(_arrive_next_island)
	tw.tween_interval(0.6)
	tw.tween_property(fade_rect, "color:a", 0.0, 1.8)
	tw.tween_callback(func():
		busy = false
		player.set_physics_process(true)
		player.set_process_unhandled_input(true))


func _arrive_next_island() -> void:
	var nxt := stage + 1
	var xf: Transform3D
	if stage == 0:
		xf = arrivals["01b"]                 # 起点草地 → 粉色小房子
	elif stage == 1:
		xf = arrivals["02r"]                 # 小房子 → 昏暗的房间
	elif not puzzle_solved:
		nxt = 1                              # 没解开：推门只会回到小房子门外
		xf = _house_doorstep()
	else:
		nxt = WORLD_STAGE                    # 解开了：来到旋转木马岛
		xf = _carousel_arrival()
	_set_stage(nxt)
	_close_all_doors()
	player.global_transform = xf
	player.set("velocity", Vector3.ZERO)


func _jump_to(n: int) -> void:
	# 测试用：直接跳到某个场景
	if pc_open:
		return
	if driving_car:
		_leave_car()
	var xf: Transform3D
	match n:
		0:
			xf = arrivals["01"]
			call_deferred("_wake_on_bench")
		1: xf = arrivals["01b"]
		2: xf = arrivals["02r"]
		4: xf = arrivals["05m"]
		5: xf = arrivals["09u"]      # 爬完梯子之后：太阳花和摩天轮
		6:
			xf = arrivals["10e"]
			call_deferred("_start_end_scene")
		_:
			n = WORLD_STAGE
			_set_stage(n)              # 先显示岛，射线才能找到地面
			xf = _carousel_arrival()
	_set_stage(n)
	_close_all_doors()
	player.global_transform = xf
	player.set("velocity", Vector3.ZERO)


func _close_all_doors() -> void:
	for id in door_leaves:
		(door_leaves[id][0] as Node3D).rotation.y = leaf_rest[id]


func _house_doorstep() -> Transform3D:
	# 小房子门口的平台上，背对房门，面朝台阶下面
	var door := (island_nodes["01b"] as Node3D).find_child("island_01b_door", true, false) as Node3D
	var pos := door.global_position + Vector3(0.0, 0.3, 0.75)
	return Transform3D(Basis(Vector3.UP, PI), pos)


func _carousel_arrival() -> Transform3D:
	var isl := island_nodes["03"] as Node3D
	var entry := isl.find_child("island_03_entry", true, false) as Node3D
	var center := (isl.find_child("island_03_ground", true, false) as Node3D).global_position
	var from: Vector3 = entry.global_position if entry else center + Vector3(9.0, 0.0, 0.0)
	var top := from + Vector3.UP * 20.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 40.0))
	var pos: Vector3 = hit["position"] if not hit.is_empty() else from
	var look := center - pos
	look.y = 0.0
	return Transform3D(Basis(Vector3.UP, atan2(-look.x, -look.z)), pos + Vector3.UP * 0.3)


func _process_hover() -> void:
	if busy or overview_mode:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		hint_label.text = ""
		return
	var hit := _pick(get_viewport().get_mouse_position())
	hover_door = _is_door(hit)
	var hover_pc := _is_pc(hit)
	var hover_ride := _is_carousel(hit)
	var hover_car := _is_car(hit)
	var hover_ferris := _is_ferris(hit)
	var hover_end_door := _is_end_door(hit)
	if hover_end_door:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		hint_label.text = "Click to open the door"
		return
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hover_door or hover_pc or hover_ride or hover_car or hover_ferris or near_ladder else Input.CURSOR_ARROW)
	if ferris_riding:
		hint_label.text = ""
	elif hover_ferris:
		hint_label.text = "Click to ride the Ferris wheel"
	elif waking:
		hint_label.text = "Press Space to jump down"
	elif driving_car:
		hint_label.text = "Click to get out of the car" if near_ladder else ""
	elif _can_climb():
		hint_label.text = "Press E to climb the ladder"
	elif hover_car:
		hint_label.text = "Click to drive the bumper car"
	elif hover_door:
		hint_label.text = "Click to open the door"
	elif hover_pc:
		hint_label.text = "Click to use the computer"
	elif hover_ride:
		hint_label.text = "Click to ride the carousel"
	elif stage == MAZE_STAGE and not has_driven:
		hint_label.text = "Walk up to a bumper car and click to get in"
	else:
		hint_label.text = ""


func _unhandled_key_input(event: InputEvent) -> void:
	var kp := event as InputEventKey
	if kp and kp.pressed and not kp.echo and kp.keycode == KEY_SPACE and waking and not busy:
		_jump_from_bench()
		return
	if kp and kp.pressed and not kp.echo and kp.keycode == KEY_E and _can_climb():
		_climb_ladder()
		return
	if kp and kp.pressed and not kp.echo and kp.keycode == KEY_ESCAPE and pc_open and busy:
		_close_pc()
		return
	if kp and kp.pressed and not kp.echo and not busy and kp.keycode >= KEY_1 and kp.keycode <= KEY_7:
		_jump_to(kp.keycode - KEY_1)
		return
	if kp and kp.pressed and not kp.echo and kp.keycode == KEY_P:
		puzzle_solved = not puzzle_solved
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_C:
		_set_overview(not overview_mode)


# ---------------- 界面：帧率和操作提示 ----------------

func _spawn_film_filter() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/film_post.gdshader")
	rect.material = m
	film_mat = m
	layer.add_child(rect)
	add_child(layer)


func _spawn_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	fps_label = Label.new()
	fps_label.position = Vector2(12, 8)
	fps_label.add_theme_font_size_override("font_size", 18)
	fps_label.add_theme_color_override("font_color", Color(0.25, 0.15, 0.3))
	fps_label.visible = false              # 帧数和测试文字不显示（需要看帧数时改成 true）
	layer.add_child(fps_label)

	# 操作说明：平时不显示，只在开头从长椅上跳下来之后出现一会儿
	controls_label = HintLabel.new()
	controls_label.text = "WASD  move      Shift  run      Hold left mouse  look around"
	controls_label.add_theme_font_size_override("font_size", 18)
	controls_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	controls_label.add_theme_color_override("font_shadow_color", Color(0.2, 0.15, 0.25, 0.7))
	controls_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	controls_label.position.y -= 60
	controls_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	controls_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_label.modulate.a = 0.0
	layer.add_child(controls_label)

	# 迷宫小地图（右上角，只在迷宫里显示）
	maze_map = Control.new()
	maze_map.set_script(load("res://scripts/maze_map.gd"))
	maze_map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	maze_map.position = Vector2(-264, 24)
	maze_map.visible = false
	layer.add_child(maze_map)

	# 道具栏：屏幕下方 5 个空格子，之后放门票、扭蛋、照片等
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.position.y -= 70
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.visible = false              # 先隐藏，之后再决定道具栏怎么做
	for i in 5:
		var slot := Panel.new()
		slot.custom_minimum_size = Vector2(54, 54)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 1.0, 1.0, 0.10)
		sb.border_color = Color(1.0, 0.92, 0.96, 0.45)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		slot.add_theme_stylebox_override("panel", sb)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(slot)
		inventory_slots.append(slot)
	layer.add_child(bar)

	hint_label = HintLabel.new()
	hint_label.add_theme_font_size_override("font_size", 20)
	hint_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	hint_label.add_theme_color_override("font_shadow_color", Color(0.3, 0.15, 0.3, 0.7))
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hint_label.position.y += 40
	hint_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(hint_label)

	fade_rect = ColorRect.new()
	fade_rect.color = Color(1.0, 0.97, 0.98, 0.0)
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade_rect)
	add_child(layer)


# ---------------- 动画 ----------------

func _physics_process(delta: float) -> void:
	if driving_car and not busy:
		_update_drive(delta)
	if world_revealed or player == null:
		return
	var radius: float = WALK_RADIUS.get(STAGE_SPACES[stage][0], START_WALK_RADIUS)
	var center: Vector3 = space_centers[STAGE_SPACES[stage][0]]
	var off := player.global_position - center
	var flat := Vector2(off.x, off.z)
	if flat.length() > radius:
		flat = flat.normalized() * radius
		player.global_position = Vector3(center.x + flat.x, player.global_position.y, center.z + flat.y)


func _process(delta: float) -> void:
	if stage == UNDER_STAGE and not sf_pos.is_empty():
		_update_sunflowers(delta)
	if ferris_wheel and stage == UNDER_STAGE:
		# 摩天轮慢慢地转；吊舱一直保持向下挂着
		var spd := FERRIS_RIDE_SPEED if ferris_riding else FERRIS_IDLE_SPEED
		ferris_wheel.rotate_object_local(Vector3.RIGHT, -delta * spd)
		for i in ferris_cabins.size():
			ferris_cabins[i].global_position = ferris_pivots[i].global_position
			ferris_cabins[i].global_basis = ferris_up.global_basis
		if ferris_riding and ferris_cab:
			player.global_position = _ferris_seat(ferris_cab)
			ferris_turned += delta * spd
			# 车厢升到最高处：画面慢慢变白、变模糊，转场到下一个地方
			if not ferris_leaving and ferris_cab.global_position.y > ferris_top_y - 0.6:
				_ferris_to_next()
	if swing_pivot:
		# 长椅像秋千一样，很慢地前后轻轻晃
		var st := Time.get_ticks_msec() / 1000.0
		swing_pivot.rotation.x = sin(st * 0.55) * 0.022
		swing_pivot.rotation.z = sin(st * 0.37 + 1.0) * 0.008
		if waking:
			player.global_position = swing_bench.global_transform * Vector3(0.0, 0.47, 0.05)
			# 坐在长椅上：木头和绳子时不时嘎吱嘎吱地响
			creak_t -= delta
			if creak_t <= 0.0:
				creak_t = randf_range(2.2, 4.5)
				var cp := _creak_path()
				if cp != "":
					_play_sfx(cp, randf_range(-12.0, -6.0), randf_range(0.9, 1.08))
	if carousel_root:
		carousel_root.rotate_y(-delta * carousel_speed)   # 负号：顺着马头方向转
		var t := Time.get_ticks_msec() / 1000.0
		for i in horses.size():
			var h := horses[i]
			# 起伏幅度：木马模型放大了 2.5 倍，0.14 ≈ 真实的 35 厘米
			var amp := clampf(carousel_speed / RIDE_SPEED, 0.0, 1.0) * 0.14
			h.position.y = horse_base_y[i] + sin(t * 2.2 + i * 0.9) * amp
	_update_bubbles(delta)
	if riding:
		_update_ride(delta)
	_process_hover()
	fps_timer += delta
	if fps_label and fps_timer > 0.5:
		fps_timer = 0.0
		fps_label.text = "FPS: %d" % Engine.get_frames_per_second() + ("    [test] puzzle solved" if puzzle_solved else "")


# ---------------- 碰碰车 ----------------

func _spawn_cars() -> void:
	var isl := island_nodes.get("05m") as Node3D
	if isl == null:
		return
	ladder_base = isl.find_child("maze_ladder_base", true, false) as Node3D
	var scene := load("res://assets/bumper_car.glb") as PackedScene
	var rubber := _mat(Color(0.12, 0.10, 0.14), 0.8)
	for i in 6:
		var mk := isl.find_child("maze_car_%d" % (i + 1), true, false) as Node3D
		if mk == null:
			continue
		var body := CharacterBody3D.new()
		body.name = "BumperCar_%d" % (i + 1)
		body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		isl.add_child(body)
		var face := (ladder_base.global_position - mk.global_position) if ladder_base else Vector3.FORWARD
		var yaw := atan2(-face.x, -face.z) + rng.randf_range(-0.45, 0.45)     # 大致朝向迷宫，随意停着
		body.global_transform = Transform3D(Basis(Vector3.UP, yaw), mk.global_position)
		var model := scene.instantiate() as Node3D
		model.scale = Vector3.ONE * CAR_SCALE
		body.add_child(model)
		# 圆柱碰撞体：离地 0.2 米，只会撞到树篱和别的车，不会蹭到地面
		var shape := CylinderShape3D.new()
		shape.radius = 0.72 * CAR_SCALE        # 按车宽算，窄路也能过
		shape.height = 0.8 * CAR_SCALE
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position.y = 0.2 + shape.height * 0.5
		body.add_child(col)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = CAR_COLORS[i]
		paint.roughness = 0.3
		paint.metallic = 0.15
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var m := node as MeshInstance3D
			for si in m.mesh.get_surface_count():
				var sm := m.mesh.surface_get_material(si)
				var nm: String = sm.resource_name if sm else ""
				m.set_surface_override_material(si, rubber if nm.contains("rubber") else paint)
		cars.append(body)


func _is_car(hit: Dictionary) -> bool:
	if hit.is_empty() or stage != MAZE_STAGE or driving_car:
		return false
	return cars.has(hit["collider"])


func _start_drive(car: CharacterBody3D) -> void:
	busy = true
	hint_label.text = ""
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.3)
	tw.tween_callback(func():
		driving_car = car
		has_driven = true
		car_vel = Vector3.ZERO
		car_look_yaw = 0.0
		car_look_pitch = 0.0
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
		player.collision_layer = 0
		player.collision_mask = 0
		player.set("velocity", Vector3.ZERO)
		maze_map.set("player", car)
		if car_hum == null:
			car_hum = _loop_player("res://assets/audio/car_hum.wav", -40.0)
			car_hum.play()
		_place_in_car(0.0))
	tw.tween_property(fade_rect, "color:a", 0.0, 0.5)
	tw.tween_callback(func(): busy = false)


func _place_in_car(delta: float) -> void:
	var cam: Camera3D = player.get("cam")
	player.global_position = driving_car.global_position + Vector3(0.0, 0.0, 0.0)
	player.global_rotation = Vector3(0.0, driving_car.global_rotation.y + car_look_yaw, 0.0)
	car_shake = move_toward(car_shake, 0.0, delta * 0.9)
	var spd := car_vel.length()
	var t := Time.get_ticks_msec() / 1000.0
	var hum := sin(t * 31.0) * 0.004 * clampf(spd / CAR_MAX, 0.0, 1.0)
	cam.position = Vector3(randf_range(-1.0, 1.0) * car_shake * 0.25, CAR_EYE + hum + randf_range(-1.0, 1.0) * car_shake * 0.2, 0.0)
	cam.rotation = Vector3(car_look_pitch + randf_range(-1.0, 1.0) * car_shake * 0.08, 0.0, randf_range(-1.0, 1.0) * car_shake * 0.1)


func _update_drive(delta: float) -> void:
	var car := driving_car
	var throttle := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): throttle += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): throttle -= 1.0
	var steer := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): steer += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): steer -= 1.0

	var fwd := -car.global_transform.basis.z
	var spd := car_vel.dot(fwd)
	if throttle > 0.0:
		spd = move_toward(spd, CAR_MAX, (CAR_ACCEL if spd >= 0.0 else CAR_BRAKE) * delta)
	elif throttle < 0.0:
		spd = move_toward(spd, -CAR_REV, (CAR_BRAKE if spd > 0.0 else CAR_ACCEL * 0.6) * delta)
	else:
		spd = move_toward(spd, 0.0, CAR_DRAG * delta)
	# 转向：车速越快转得越灵；倒车时方向反过来；原地也能慢慢转
	var turn_k := clampf(absf(spd) / 3.0, 0.35, 1.0)
	car.rotate_y(steer * CAR_TURN * turn_k * (1.0 if spd >= -0.1 else -1.0) * delta)
	fwd = -car.global_transform.basis.z
	var lat := car_vel - fwd * car_vel.dot(fwd)          # 撞墙弹开的侧向速度，慢慢消失
	lat = lat.move_toward(Vector3.ZERO, 9.0 * delta)
	car_vel = fwd * spd + lat
	car_vel.y = 0.0

	if car_hum:
		# 引擎声：车越快，声音越高越响
		var k := clampf(absf(spd) / CAR_MAX, 0.0, 1.0)
		car_hum.pitch_scale = lerpf(car_hum.pitch_scale, 0.7 + 0.6 * k, minf(delta * 6.0, 1.0))
		car_hum.volume_db = lerpf(car_hum.volume_db, -38.0 + 12.0 * k, minf(delta * 6.0, 1.0))
	var hit := car.move_and_collide(car_vel * delta)
	if hit:
		var n := hit.get_normal()
		n.y = 0.0
		n = n.normalized()
		var impact := -car_vel.dot(n)
		var rb := hit.get_collider() as RigidBody3D
		if rb:
			# 撞到杂物：把它撞飞（往前 + 往旁边 + 往上），车几乎不减速，继续往前冲
			var hit_spd := car_vel.length()
			var side := (rb.global_position - car.global_position)
			side.y = 0.0
			side = side.normalized() if side.length() > 0.01 else Vector3.ZERO
			var push := (car_vel * 1.3 + side * hit_spd * 0.6 + Vector3.UP * (2.0 + hit_spd * 0.5)) * rb.mass
			rb.apply_impulse(push, hit.get_position() - rb.global_position + Vector3.UP * 0.2)
			rb.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * rb.mass * hit_spd * 0.3)
			car_vel *= 0.93
			car_shake = maxf(car_shake, clampf(hit_spd * 0.02, 0.03, 0.12))
			_play_sfx("res://assets/audio/item_knock.wav", -20.0 + clampf(hit_spd, 0.0, 5.0) * 1.2, randf_range(0.8, 1.25))
			# 撞开之后的一小会儿车可以穿过这件东西，不会被卡住
			car.add_collision_exception_with(rb)
			get_tree().create_timer(0.7).timeout.connect(func():
				if is_instance_valid(car) and is_instance_valid(rb):
					car.remove_collision_exception_with(rb))
			car.move_and_collide(hit.get_remainder())
		elif impact > 1.2:
			# 正面撞上：往回弹，撞得越快弹得越远，镜头抖一下
			car_vel = car_vel.bounce(n) * 0.6
			_play_sfx("res://assets/audio/car_bump.wav", -22.0 + clampf(impact, 0.0, 6.0) * 1.5, randf_range(0.9, 1.1))
			car_shake = maxf(car_shake, clampf(impact * 0.045, 0.05, 0.4))
		else:
			# 轻轻蹭到：贴着墙滑过去
			car_vel = car_vel.slide(n)
			car.move_and_collide(hit.get_remainder().slide(n))
	# 车子保持在地面上
	var top := car.global_position + Vector3.UP * 1.5
	var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 4.0)
	q.exclude = [car.get_rid()]
	var gh := get_world_3d().direct_space_state.intersect_ray(q)
	if not gh.is_empty():
		car.global_position.y = (gh["position"] as Vector3).y
	_place_in_car(delta)

	near_ladder = false
	if ladder_base:
		var d := ladder_base.global_position - car.global_position
		near_ladder = Vector2(d.x, d.z).length() < 6.0


func _leave_car() -> void:
	var cam: Camera3D = player.get("cam")
	cam.position = Vector3(0.0, 1.6, 0.0)
	cam.rotation = Vector3.ZERO
	player.set("pitch", 0.0)
	player.collision_layer = 1
	player.collision_mask = 1
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	maze_map.set("player", player)
	driving_car = null
	near_ladder = false
	_fade_out_free(car_hum, 0.4)
	car_hum = null
	car_vel = Vector3.ZERO


func _ladder_side() -> Vector3:
	# 梯子是一块薄板（沿 x 方向），从玩家所在的那一面爬
	var d := player.global_position - ladder_base.global_position
	return Vector3(0.0, 0.0, 1.0 if d.z >= 0.0 else -1.0)


func _get_out_at_ladder() -> void:
	# 下车：站在梯子前面两米多，面朝梯子，可以自己走过去
	busy = true
	hint_label.text = ""
	var car := driving_car
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.35)
	tw.tween_callback(func():
		var d := car.global_position - ladder_base.global_position
		var side := Vector3(0.0, 0.0, 1.0 if d.z >= 0.0 else -1.0)
		_leave_car()
		player.global_position = _ground_at(ladder_base.global_position + side * 2.6) + Vector3.UP * 0.2
		player.global_rotation = Vector3(0.0, atan2(side.x, side.z), 0.0)
		player.set("velocity", Vector3.ZERO))
	tw.tween_property(fade_rect, "color:a", 0.0, 0.5)
	tw.tween_callback(func(): busy = false)


func _can_climb() -> bool:
	if stage != MAZE_STAGE or driving_car or ladder_base == null or busy:
		return false
	var d := player.global_position - ladder_base.global_position
	return Vector2(d.x, d.z).length() < 1.8


func _climb_ladder() -> void:
	# 按 E：贴到梯子前，一节一节往上爬，越爬越亮，白光里到达下一个岛
	busy = true
	hint_label.text = ""
	player.set_physics_process(false)
	var side := _ladder_side()
	var cam: Camera3D = player.get("cam")
	var start := _ground_at(ladder_base.global_position + side * 0.55)
	fade_rect.color = Color(1.0, 0.97, 0.98, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(player, "global_position", start, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(player, "global_rotation", Vector3(0.0, atan2(side.x, side.z), 0.0), 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(cam, "rotation:x", 0.55, 0.8).set_trans(Tween.TRANS_SINE)     # 抬头看梯子顶
	tw.set_parallel(false)
	# 一步一步：每步升高 0.45 米，镜头跟着手脚轻轻起伏
	for i in 26:
		var step := 0.42 - minf(float(i), 10.0) * 0.012           # 越爬越快
		tw.tween_callback(_ladder_clank.bind(i))
		tw.tween_property(player, "global_position:y", 0.45, step).as_relative().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(cam, "rotation:z", 0.03 if i % 2 == 0 else -0.03, step).set_trans(Tween.TRANS_SINE)
	# 爬到一半开始，白光慢慢盖满画面，同时画面变模糊
	var white := create_tween()
	white.tween_interval(3.2)
	white.tween_method(_set_white, 0.0, 1.0, 4.5).set_ease(Tween.EASE_IN)
	white.tween_callback(_arrive_after_ladder)


func _set_white(v: float) -> void:
	fade_rect.color.a = v
	if film_mat:
		film_mat.set_shader_parameter("softness", 1.0 + v * 9.0)
		film_mat.set_shader_parameter("soft_mix", 0.18 + v * 0.75)


func _arrive_after_ladder() -> void:
	var cam: Camera3D = player.get("cam")
	cam.rotation = Vector3.ZERO
	player.set("pitch", 0.0)
	if film_mat:
		film_mat.set_shader_parameter("softness", 1.0)
		film_mat.set_shader_parameter("soft_mix", 0.18)
	# 下一个地方：水下的房子和摩天轮
	_set_stage(UNDER_STAGE)
	player.global_transform = arrivals["09u"]
	player.set("velocity", Vector3.ZERO)
	var tw := create_tween()
	tw.tween_interval(0.8)
	# 从梯子上跳下来落在草地上：和开头从长椅跳下来一样的落地声，镜头往下一沉
	tw.tween_property(cam, "position:y", 1.2, 0.12).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(fade_rect, "color:a", 0.0, 2.0)
	tw.parallel().tween_property(cam, "position:y", 1.6, 0.45).set_trans(Tween.TRANS_SINE).set_delay(0.12)
	tw.tween_callback(func():
		busy = false
		player.set_physics_process(true))


func _make_pile_body(mi: MeshInstance3D) -> void:
	# 把杂物模型放进一个刚体里：外形用简化的凸包，开车撞上去会被推开、翻倒
	var body := RigidBody3D.new()
	body.name = "Body_" + String(mi.name)
	var xf := mi.global_transform
	mi.get_parent().add_child(body)
	body.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	mi.reparent(body, true)
	var hull := mi.mesh.create_convex_shape(true, true) as ConvexPolygonShape3D
	var pts := PackedVector3Array()
	for q in hull.points:
		pts.append(mi.transform * q)          # 带上模型的缩放
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var size := (mi.transform * mi.get_aabb()).size
	body.mass = clampf(size.x * size.y * size.z * 2.0, 2.0, 25.0)
	body.linear_damp = 0.6
	body.angular_damp = 1.2
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.1
	body.physics_material_override = pm


# ---------------- 起点：吊在云下面的长椅 ----------------

func _setup_swing() -> void:
	var isl := island_nodes["01"] as Node3D
	var bench := isl.find_child("prop_bench", true, false) as Node3D
	var door := isl.find_child("island_01_door", true, false) as Node3D
	if bench == null or door == null:
		return
	swing_bench = bench
	var base := bench.global_position
	var look := door.global_position - base
	look.y = 0.0
	# 绳子挂在云上；转轴在云里，长椅挂在下面，面朝门的方向
	swing_pivot = Node3D.new()
	swing_pivot.name = "SwingPivot"
	isl.add_child(swing_pivot)
	swing_pivot.global_position = base + Vector3.UP * (SWING_HEIGHT + ROPE_LEN)
	swing_pivot.global_rotation = Vector3(0.0, atan2(-look.x, -look.z), 0.0)
	bench.reparent(swing_pivot, false)
	bench.transform = Transform3D(Basis(), Vector3(0.0, -ROPE_LEN, 0.0))

	var rope_mat := _mat(Color(0.62, 0.52, 0.40), 0.9)
	for sx in [-0.8, 0.8]:
		var rope := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.035
		cyl.bottom_radius = 0.035
		cyl.radial_segments = 6
		cyl.rings = 1
		cyl.height = ROPE_LEN - 0.45 + 1.5
		rope.mesh = cyl
		rope.material_override = rope_mat
		rope.position = Vector3(sx, (-ROPE_LEN + 0.45 + 1.5) * 0.5, 0.0)
		swing_pivot.add_child(rope)

	# 云：在 Blender 里建好的蓬松积云模型
	var cloud := (load("res://assets/swing_cloud.glb") as PackedScene).instantiate() as Node3D
	cloud.name = "SwingCloud"
	isl.add_child(cloud)
	cloud.global_position = swing_pivot.global_position + Vector3.UP * 4.2
	cloud.global_rotation = Vector3(0.0, swing_pivot.global_rotation.y, 0.0)
	var cm := ShaderMaterial.new()
	cm.shader = load("res://shaders/cloud.gdshader")
	for node in cloud.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		m.material_override = cm
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 外面套几层半透明的绒毛，像棉花糖一样软
		for i in 12:
			var shell := MeshInstance3D.new()
			shell.mesh = m.mesh
			var sm := ShaderMaterial.new()
			sm.shader = load("res://shaders/cloud_shell.gdshader")
			sm.set_shader_parameter("layer", (i + 1) / 12.0)
			sm.render_priority = i
			shell.material_override = sm
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.add_child(shell)


func _show_title() -> void:
	# 开场页（scripts/title_screen.gd）：点击进入后在长椅上醒来
	busy = true
	if player:
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
	title_layer = load("res://scripts/title_screen.gd").new()
	title_layer.connect("entered", func():
		title_layer = null
		player.set_process_unhandled_input(true)      # 开场页时关掉了转视角，这里还给玩家
		_wake_on_bench())
	add_child(title_layer)


func _wake_on_bench() -> void:
	# 游戏开始：玩家坐在吊着的长椅上，慢慢眨眼醒过来
	if swing_bench == null:
		return
	waking = true
	busy = true
	player.set_physics_process(false)
	player.set("velocity", Vector3.ZERO)
	player.global_rotation = Vector3(0.0, swing_pivot.global_rotation.y, 0.0)
	# 月亮放在醒来时视线的右前方、高高的天上，一抬头就能看到
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized().rotated(Vector3.UP, deg_to_rad(-28.0))
	_toon_sky().set_shader_parameter("moon_dir", (fwd * cos(deg_to_rad(34.0)) + Vector3.UP * sin(deg_to_rad(34.0))).normalized())
	var cam: Camera3D = player.get("cam")
	cam.position.y = 1.05                     # 坐着的眼睛高度
	cam.rotation.x = -0.45                    # 低着头，看着脚下的草地
	player.set("pitch", -0.45)
	player.global_position = swing_bench.global_transform * Vector3(0.0, 0.47, 0.05)
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	var tw := create_tween()
	tw.tween_interval(0.8)
	tw.tween_property(fade_rect, "color:a", 0.55, 0.9).set_trans(Tween.TRANS_SINE)     # 第一次睁眼
	tw.tween_property(fade_rect, "color:a", 1.0, 0.35)
	tw.tween_interval(0.4)
	tw.tween_property(fade_rect, "color:a", 0.25, 0.8).set_trans(Tween.TRANS_SINE)     # 再睁开一点
	tw.tween_property(fade_rect, "color:a", 0.85, 0.3)
	tw.tween_property(fade_rect, "color:a", 0.0, 1.6).set_trans(Tween.TRANS_SINE)      # 完全醒来
	tw.parallel().tween_property(cam, "rotation:x", -0.12, 2.2).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		player.set("pitch", cam.rotation.x)
		fade_rect.color = Color(1.0, 0.97, 0.98, 0.0)
		busy = false)


func _jump_from_bench() -> void:
	# 按空格：从长椅上往前跳下去，落地时镜头往下一沉
	waking = false
	busy = true
	hint_label.text = ""
	if _creak_path() != "":
		_play_sfx(_creak_path(), -4.0, 1.0)        # 一起身，长椅重重地嘎吱一声
	var cam: Camera3D = player.get("cam")
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var from := player.global_position
	var to := _ground_at(from + fwd * 2.0) + Vector3.UP * 0.05
	jump_from = from
	jump_to = to
	var tw := create_tween()
	tw.tween_method(_jump_step, 0.0, 1.0, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(cam, "position:y", 1.6, 0.75)
	tw.tween_callback(_play_sfx.bind("res://assets/audio/land_grass.wav", -6.0, 1.0))   # 落到草地上的闷响
	tw.tween_property(cam, "position:y", 1.2, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(cam, "position:y", 1.6, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		player.set_physics_process(true)
		busy = false
		_show_controls())


func _jump_step(t: float) -> void:
	var p := jump_from.lerp(jump_to, t)
	p.y += sin(t * PI) * 0.6
	player.global_position = p


func _show_controls() -> void:
	# 第一次落地后，在屏幕下方淡入操作说明，过几秒自己淡出
	if controls_shown:
		return
	controls_shown = true
	var tw := create_tween()
	tw.tween_interval(0.4)
	tw.tween_property(controls_label, "modulate:a", 1.0, 0.8)
	tw.tween_interval(6.0)
	tw.tween_property(controls_label, "modulate:a", 0.0, 1.5)


# ---------------- 水下：一模一样的小房子、笔直的粉色路、路尽头的巨大摩天轮 ----------------

func _caustic_mat(c: Color, strength: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/caustic_surface.gdshader")
	m.set_shader_parameter("base_color", c)
	m.set_shader_parameter("caustic_strength", strength)
	return m


func _setup_underwater() -> void:
	var isl := island_nodes.get("09u") as Node3D
	if isl == null:
		return
	var origin := (isl.find_child("island_09u_root", true, false) as Node3D).global_position   # 出生点那一头
	# 圆形浮岛：中心和半径（岛的边缘有一圈下垂的草皮和岩石）
	var ic := (isl.find_child("island_09u_ground", true, false) as Node3D).global_position
	var ir := ISLAND_R
	under_fx = Node3D.new()
	under_fx.name = "UnderwaterFX"
	isl.add_child(under_fx)

	# 1. 太阳花：同一个模型，一排排整齐地铺满草地，花盘都朝着来的方向；路两边留空
	var flower_scene := (load("res://assets/sunflower_unit.glb") as PackedScene).instantiate() as Node3D
	var fmi: MeshInstance3D
	for node in flower_scene.find_children("*", "MeshInstance3D", true, false):
		fmi = node as MeshInstance3D
	var mesh := fmi.mesh.duplicate() as Mesh
	flower_scene.free()
	for si in mesh.get_surface_count():
		var sm := mesh.surface_get_material(si) as StandardMaterial3D
		if sm:
			sm = sm.duplicate() as StandardMaterial3D
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED        # 花瓣和叶子是薄片，两面都要看得到
			# 花瓣边缘按贴图的透明通道"剪"掉：要么完全显示要么完全不显示，
			# 不会有黑边，也不会让后面的花透过来
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			sm.alpha_scissor_threshold = 0.5
			sm.albedo_color.a = 1.0
			sm.roughness = 0.8
			mesh.surface_set_material(si, sm)
	var xforms: Array[Transform3D] = []
	var hrng := RandomNumberGenerator.new()
	hrng.seed = 909
	var fs := 2.6 / 7.0                           # 模型 7 米高 → 约 2.6 米，比玩家高一点
	# 平时所有花盘都朝向右边（站在路上面朝摩天轮时的右手边 = +X）
	sf_default = -PI * 0.5
	var face := Basis(Vector3.UP, sf_default) * Basis.from_scale(Vector3.ONE * fs)
	sf_basis_scale = Basis.from_scale(Vector3.ONE * fs)
	var row := 0
	var z := 22.0
	while z > -135.0:
		var off := 0.0 if row % 2 == 0 else 1.3      # 一排错开半格
		var x := -76.0 + off
		while x < 76.0:
			var hx := x + hrng.randf_range(-0.25, 0.25)
			var hz := z + hrng.randf_range(-0.3, 0.3)
			var near_road := absf(hx) < 2.9
			var near_wheel := Vector2(hx, hz + WHEEL_DIST).length() < WHEEL_CLEAR
			var on_island := Vector2(origin.x + hx - ic.x, origin.z + hz - ic.z).length() < ir - 2.0
			if not near_road and not near_wheel and on_island:
				xforms.append(Transform3D(face, origin + Vector3(hx, 0.0, hz)))
			x += 2.6
		z -= 2.8
		row += 1
	# 按 24 米一块分开渲染，太远的块不画（远处本来也看不清）
	var chunks := {}
	for xf in xforms:
		var key := Vector2i(floori(xf.origin.x / 24.0), floori(xf.origin.z / 24.0))
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(xf)
	for key in chunks:
		var list: Array = chunks[key]
		var center := Vector3.ZERO
		for xf in list:
			center += (xf as Transform3D).origin
		center /= float(list.size())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			var t: Transform3D = list[i]
			var fi := sf_pos.size()
			sf_pos.append(t.origin)
			sf_center.append(center)
			sf_ang.append(sf_default)
			sf_mm.append(mm)
			sf_idx.append(i)
			var gk := Vector2i(floori(t.origin.x / 6.0), floori(t.origin.z / 6.0))
			if not sf_grid.has(gk):
				sf_grid[gk] = []
			(sf_grid[gk] as Array).append(fi)
			t.origin -= center
			mm.set_instance_transform(i, t)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Sunflowers"
		mmi.multimesh = mm
		# 岛不大，花全部显示（坐摩天轮从高处往下看也能看到整片）
		isl.add_child(mmi)
		mmi.global_position = center
	# 碰撞：每棵花的茎是一根细柱子
	var body := StaticBody3D.new()
	isl.add_child(body)
	body.global_transform = Transform3D.IDENTITY
	# 碰撞体包住整棵花（花盘约 1.2 米宽），走过去会被花挡住，而不是从花盘里穿过去
	var stem := CylinderShape3D.new()
	stem.radius = 0.6
	stem.height = 2.6
	for xf in xforms:
		var cs := CollisionShape3D.new()
		cs.shape = stem
		cs.position = xf.origin + Vector3.UP * 1.3
		body.add_child(cs)

	# 草地：和迷宫外面一样的厚草，用同一块 8×8 米的草皮重复铺（省内存），远处的不画
	var grass_mat := _toon_grass_mat()
	grass_mat.set_shader_parameter("clear_center", origin + Vector3(0.0, 0.0, -WHEEL_DIST))
	grass_mat.set_shader_parameter("clear_radius", WHEEL_CLEAR)
	var clump := _make_grass_clump()
	var tiles := [_grass_tile(clump, false), _grass_tile(clump, true)]
	var k := 0
	grass_mat.set_shader_parameter("keep_center", ic)
	grass_mat.set_shader_parameter("keep_radius", ir)
	var tz := 24.0
	while tz > -136.0:
		var tx := -80.0
		while tx <= 80.0:
			if Vector2(origin.x + tx - ic.x, origin.z + tz - ic.z).length() < ir + 6.0:   # 只在岛上铺草
				var t := MultiMeshInstance3D.new()
				t.name = "Grass_u%d_09u" % k
				t.multimesh = tiles[1] if absf(tx) < 1.0 else tiles[0]
				t.material_override = grass_mat
				t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				t.visibility_range_end = 80.0          # 从摩天轮上往下看也看得到
				t.visibility_range_end_margin = 10.0
				add_child(t)
				t.global_position = origin + Vector3(tx, 0.0, tz)
				t.visible = false
				k += 1
			tx += 8.0
		tz -= 8.0

	# 2. 摩天轮：轮子转动，吊舱保持朝下
	ferris_wheel = isl.find_child("ferris_rotor", true, false) as Node3D   # 不能叫 *_wheel：Godot 会把它当成车轮
	ferris_up = isl.find_child("ferris_root", true, false) as Node3D
	if ferris_wheel and ferris_up:
		# 车厢在模型里已经摆好（ferris_cab_0..17），每帧移到对应的挂点上，并保持竖直
		for i in 64:
			var cab := ferris_up.find_child("ferris_cab_%d" % i, true, false) as Node3D
			var pv := ferris_wheel.find_child("cabin_pivot_%d" % i, true, false) as Node3D
			if cab == null or pv == null:
				break
			ferris_cabins.append(cab)
			ferris_pivots.append(pv)
		_paint_ferris(isl)
		# 点击用的碰撞体：罩住摩天轮的底座（也挡住玩家走进底座里）
		ferris_click = StaticBody3D.new()
		ferris_click.name = "FerrisClick"
		isl.add_child(ferris_click)
		var cyl := CylinderShape3D.new()
		cyl.radius = 6.0
		cyl.height = 5.0
		var ccs := CollisionShape3D.new()
		ccs.shape = cyl
		ferris_click.add_child(ccs)
		ferris_click.global_position = origin + Vector3(0.0, 2.5, -WHEEL_DIST)
	print("[ferris] wheel=", ferris_wheel, " root=", ferris_up, " cabins=", ferris_cabins.size())

	# 4. 粉色的路：加宽一点，从脚下笔直地通向摩天轮
	var road := isl.find_child("island_09u_path", true, false) as Node3D
	if road:
		pass                            # 路在 Blender 里已经做成 3 米宽、从出生点一直到摩天轮脚下
	# 摩天轮挪近（原来在 285 米外）
	var fr := isl.find_child("ferris_root", true, false) as Node3D
	if fr:
		fr.global_position = origin + Vector3(0.0, 0.0, -WHEEL_DIST)
		fr.scale = Vector3.ONE * 0.38    # 和小岛相配：约 25 米高

	under_fx.visible = false


func _grass_tile(clump: Mesh, road_gap: bool) -> MultiMesh:
	# 一块 8×8 米的草皮（中心在原点）；road_gap = 中间留出粉色路的位置
	var r := RandomNumberGenerator.new()
	r.seed = 4242 if road_gap else 2424
	var list: Array[Transform3D] = []
	# 固定撒 3600 次，路上的直接跳过 → 路边和别处的草一样密
	for _i in 3600:
		var p := Vector3(r.randf_range(-4.0, 4.0), -0.02, r.randf_range(-4.0, 4.0))
		if road_gap and absf(p.x) < 1.6:
			continue
		var s := r.randf_range(0.28, 0.5)
		var bas := Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(s * 1.3, s, s * 1.3))
		list.append(Transform3D(bas, p))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = clump
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	return mm


func _update_sunflowers(delta: float) -> void:
	# 玩家周围一圈的太阳花慢慢转过来，花盘正对着玩家；走远了再慢慢转回去
	var pp := player.global_position
	var near := {}
	var gx := floori(pp.x / 6.0)
	var gz := floori(pp.z / 6.0)
	var reach := ceili(SF_LOOK_RADIUS / 6.0)
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var key := Vector2i(gx + dx, gz + dz)
			if sf_grid.has(key):
				for fi in sf_grid[key]:
					near[fi] = true
	for fi in sf_active:
		near[fi] = true
	var k := 1.0 - exp(-3.5 * delta)
	for fi in near:
		var i: int = fi
		var to := pp - sf_pos[i]
		to.y = 0.0
		var target := sf_default
		if to.length() < SF_LOOK_RADIUS and to.length() > 0.3:
			target = atan2(-to.x, -to.z)     # 模型的花盘朝 -Z；转这个角度后正对玩家
		var cur := sf_ang[i]
		var nxt := lerp_angle(cur, target, k)
		if target == sf_default and absf(angle_difference(nxt, sf_default)) < 0.002:
			nxt = sf_default
			sf_active.erase(i)
		else:
			sf_active[i] = true
		if nxt != cur:
			sf_ang[i] = nxt
			sf_mm[i].set_instance_transform(sf_idx[i], Transform3D(Basis(Vector3.UP, nxt) * sf_basis_scale, sf_pos[i] - sf_center[i]))


func _paint_ferris(_isl: Node3D) -> void:
	# 摩天轮上色，和旋转木马同一套颜色：玫瑰粉 + 旧金色 + 奶油白
	var rose := _mat(Color(0.84, 0.50, 0.56), 0.6)            # 木马顶棚的玫瑰粉
	var pink := _mat(Color(0.86, 0.60, 0.64), 0.7)            # 木马底盘的粉
	var gold := _mat(Color(0.80, 0.70, 0.46), 0.4, 0.6)       # 木马杆子的旧金色
	var cream := _mat(Color(0.96, 0.92, 0.80), 0.5)           # 木马的奶油白
	# 车厢按在轮子上的角度排序（编号顺序和位置顺序不一样），这样颜色才能一个隔一个
	var angs := []
	for i in ferris_cabins.size():
		var lp := ferris_pivots[i].position
		angs.append([atan2(lp.y, lp.z), ferris_cabins[i]])
	angs.sort_custom(func(x, y): return x[0] < y[0])
	var cab_order := {}
	for k in angs.size():
		cab_order[angs[k][1]] = k
	for node in ferris_up.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var nm := String(mi.name)
		var n := mi.mesh.get_surface_count()
		for si in n:
			var m: Material = gold
			if nm.begins_with("ferris_rotor"):
				m = rose if si == 0 else gold            # 轮圈玫瑰粉，辐条旧金色
			elif nm.begins_with("ferris_base"):
				m = pink if si == 0 else gold
			elif nm.begins_with("ferris_cab"):
				m = cream if int(cab_order.get(mi, 0)) % 2 == 0 else rose   # 沿着轮子一圈，奶油白和玫瑰粉交替
			mi.set_surface_override_material(si, m)
		mi.material_override = null


# ---------------- 坐摩天轮 ----------------

func _is_ferris(_hit: Dictionary) -> bool:
	# 摩天轮很大：只要走到底座附近（20 米内）并且大致看着它，点击就能坐上去
	if stage != UNDER_STAGE or ferris_riding or ferris_click == null or busy:
		return false
	var to := ferris_click.global_position - player.global_position
	to.y = 0.0
	if to.length() > 16.0:
		return false
	var cam := get_viewport().get_camera_3d()
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized().dot(to.normalized()) > 0.6


func _ferris_seat(cab: MeshInstance3D) -> Vector3:
	# 车厢底部中间（模型原点在车厢顶上的挂点）
	var bb := cab.get_aabb()
	var local := Vector3(bb.get_center().x, bb.position.y + 0.25, bb.get_center().z)
	return cab.global_transform * local


func _start_ferris() -> void:
	# 选轮子侧边、正在往上升的那个车厢（不从最底下进，免得视线被底座挡住）
	var hub := ferris_wheel.global_position
	var top := -INF
	var bottom := INF
	for c in ferris_cabins:
		top = maxf(top, c.global_position.y)
		bottom = minf(bottom, c.global_position.y)
	var r := (top - bottom) * 0.5
	ferris_top_y = top
	var before: Array[float] = []
	for c in ferris_cabins:
		before.append(c.global_position.y)
	ferris_wheel.rotate_object_local(Vector3.RIGHT, -0.05)          # 试着转一点，看哪些车厢在往上走
	var rising: Array[bool] = []
	for i in ferris_cabins.size():
		rising.append(ferris_pivots[i].global_position.y > before[i] - 0.0001 + 0.0)
	ferris_wheel.rotate_object_local(Vector3.RIGHT, 0.05)
	var best := INF
	var target_y := hub.y - r * 0.45
	for i in ferris_cabins.size():
		var d := absf(before[i] - target_y)
		if rising[i] and d < best:
			best = d
			ferris_cab = ferris_cabins[i] as MeshInstance3D
	if ferris_cab == null:
		return
	busy = true
	hint_label.text = ""
	fade_rect.color = Color(1.0, 0.97, 0.98, 0.0)
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.4)
	tw.tween_callback(func():
		ferris_riding = true
		ferris_leaving = false
		ferris_turned = 0.0
		player.set_physics_process(false)
		player.collision_layer = 0
		player.collision_mask = 0
		player.set("velocity", Vector3.ZERO)
		var rcam: Camera3D = player.get("cam")
		rcam.position.y = 1.45                     # 坐着，眼睛在车厢边沿上面一点
		rcam.rotation = Vector3(-0.12, 0.0, 0.0)   # 平视稍微往下：看外面的风景，而不是车顶
		player.set("pitch", -0.12)
		player.global_position = _ferris_seat(ferris_cab)
		# 面朝来的方向（看着整片太阳花田）
		player.global_rotation = Vector3(0.0, PI, 0.0)
		_ferris_music_start())
	tw.tween_property(fade_rect, "color:a", 0.0, 0.8)
	tw.tween_callback(func(): busy = false)


var ferris_music: AudioStreamPlayer


func _audio_file(name: String) -> String:
	# audio 文件夹里叫这个名字的声音（wav / ogg / mp3 都行），没有就返回空
	for ext in ["ogg", "mp3", "wav"]:
		var p: String = "res://assets/audio/" + name + "." + str(ext)
		if ResourceLoader.exists(p):
			return p
	return ""


func _ferris_music_start() -> void:
	# 坐上摩天轮：慢慢响起一段音乐（文件放在 assets/audio/ferris_music.ogg / .mp3 / .wav）
	var path := _audio_file("ferris_music")
	if path == "" or ferris_music:
		return
	ferris_music = AudioStreamPlayer.new()
	ferris_music.stream = _sfx_stream(path)
	ferris_music.volume_db = -40.0
	add_child(ferris_music)
	ferris_music.play()
	create_tween().tween_property(ferris_music, "volume_db", -1.0, 3.0)


func _end_ferris() -> void:
	# 转完一圈：回到地面，站在摩天轮前面，面朝摩天轮
	busy = true
	_fade_out_free(ferris_music, 0.8)
	ferris_music = null
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.6)
	tw.tween_callback(func():
		ferris_riding = false
		ferris_cab = null
		var cam: Camera3D = player.get("cam")
		cam.position.y = 1.6
		player.collision_layer = 1
		player.collision_mask = 1
		var base := ferris_click.global_position
		var spot := _ground_at(Vector3(base.x, base.y + 10.0, base.z + 8.0))
		player.global_position = spot + Vector3.UP * 0.2
		player.global_rotation = Vector3.ZERO           # 面朝 -Z = 摩天轮
		player.set_physics_process(true))
	tw.tween_property(fade_rect, "color:a", 0.0, 0.8)
	tw.tween_callback(func(): busy = false)


func _ferris_to_next() -> void:
	# 车厢升到最高处：白光 + 模糊 → 结尾（闹钟响，在床上醒来）
	ferris_leaving = true
	busy = true
	if ferris_music:
		# 和旋转木马一样：转场时音乐越来越快、越来越尖，同时跟着白光慢慢消失
		var mtw := create_tween()
		mtw.tween_property(ferris_music, "pitch_scale", 1.35, 3.5).set_ease(Tween.EASE_IN)
		mtw.parallel().tween_property(ferris_music, "volume_db", -10.0, 3.5).set_ease(Tween.EASE_IN)
		mtw.tween_property(ferris_music, "volume_db", -50.0, 0.4)
		mtw.tween_callback(ferris_music.queue_free)
	ferris_music = null
	fade_rect.color = Color(1.0, 0.97, 0.98, 0.0)
	var tw := create_tween()
	tw.tween_method(_set_white, 0.0, 1.0, 3.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		ferris_riding = false
		ferris_cab = null
		player.collision_layer = 1
		player.collision_mask = 1
		_set_white(0.0)
		_start_end_scene())


# ---------------- 结尾：闹钟 → 床上醒来 → 窗外的鲸鱼 → 开门是断崖 ----------------

func _end_node(nm: String) -> Node3D:
	return (island_nodes["10e"] as Node3D).find_child(nm, true, false) as Node3D


func _make_alarm_sound() -> AudioStreamWAV:
	# 用代码合成"嘀嘀嘀嘀——"的闹钟声（之后可以换成真正的音效文件）
	var rate := 22050
	var data := PackedByteArray()
	var pattern := [[0.10, true], [0.06, false], [0.10, true], [0.06, false], [0.10, true], [0.06, false], [0.10, true], [0.55, false]]
	for seg in pattern:
		var n := int(float(seg[0]) * rate)
		for i in n:
			var v := 0.0
			if seg[1]:
				var t := float(i) / rate
				v = (1.0 if sin(TAU * 2600.0 * t) > 0.0 else -1.0) * 0.28
				v *= clampf(float(i) / 200.0, 0.0, 1.0) * clampf(float(n - i) / 200.0, 0.0, 1.0)
			var iv := int(v * 32767.0)
			data.append(iv & 0xFF)
			data.append((iv >> 8) & 0xFF)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = data.size() / 2
	return w


func _start_end_scene() -> void:
	busy = true
	end_door_open = false
	end_whale_started = false
	_set_stage(END_STAGE)
	player.call("make_current")          # 重新开始时换回玩家自己的镜头
	_close_end_door()
	var hill := _end_node("end_view_hill")
	if hill:
		hill.visible = true
	var valley := _end_node("end_valley_ground")
	if valley:
		valley.visible = false               # 在屋里时看不到谷底：窗外崖边那一侧只有天空（最后的全景里才出现）
	fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	if alarm == null:
		alarm = AudioStreamPlayer.new()
		alarm.stream = _make_alarm_sound()
		add_child(alarm)
	if whale == null:
		whale = (load("res://assets/whale.glb") as PackedScene).instantiate() as Node3D
		whale.name = "Whale"
		(island_nodes["10e"] as Node3D).add_child(whale)
		_setup_whale_swim()
	if whale_tw:
		whale_tw.kill()                       # 重新开始结尾时，停掉上一次还没游完的鲸鱼
	whale.visible = false
	if END_FREE_ROAM:
		# 直接站在房间中间，面朝窗户，可以随便走动查看
		var c0 := _end_node("island_10e_ground").global_position
		player.global_position = Vector3(c0.x + 0.55, c0.y + 0.12, c0.z + 1.07)
		player.global_rotation = Vector3.ZERO
		var fcam: Camera3D = player.get("cam")
		fcam.position = Vector3(0.0, 1.6, 0.0)
		fcam.rotation = Vector3.ZERO
		player.set("pitch", 0.0)
		player.set("velocity", Vector3.ZERO)
		player.set_physics_process(true)
		player.set_process_unhandled_input(true)
		fade_rect.color.a = 0.0
		busy = false
		# 测试：鲸鱼每隔一会儿就从窗外游过一次，方便查看
		var wl := create_tween().set_loops()
		wl.tween_interval(2.0)
		wl.tween_callback(_play_sfx.bind("res://assets/audio/whale_call.wav", -3.0))
		wl.tween_interval(3.0)
		wl.tween_callback(_whale_pass_window)
		wl.tween_interval(19.0)
		return
	alarm.volume_db = -6.0
	alarm.play()
	# 躺在床上，看着天花板
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	player.set("velocity", Vector3.ZERO)
	var sp := _end_node("island_10e_spawn")
	player.global_position = sp.global_position + Vector3(0.0, -1.35, 0.0)
	player.global_rotation = Vector3(0.0, 0.0, 0.0)        # 头朝床头（-Z），脸朝上
	var cam: Camera3D = player.get("cam")
	cam.position = Vector3(0.0, 1.45, 0.0)
	# 预热：屏幕还黑着的时候，先朝窗户看一眼、让鲸鱼在窗外出现一下——草、鲸鱼、房间的材质都提前准备好，
	# 之后起床转身面朝窗户、鲸鱼游过时就不会卡一下
	cam.rotation = Vector3.ZERO
	var c_room := _end_node("island_10e_ground").global_position
	whale.scale = Vector3.ONE * 0.5
	whale.global_rotation = Vector3(0.0, -PI * 0.5, 0.0)
	whale.global_position = c_room + Vector3(2.0, 2.0, -6.4)
	whale.visible = true
	var pw := create_tween()
	pw.tween_interval(0.6)
	pw.tween_callback(func():
		whale.visible = false
		cam.rotation = Vector3(1.45, 0.0, 0.0))                             # 回到躺着看天花板
	var tw := create_tween()
	tw.tween_interval(2.2)                                                   # 黑暗里只听到闹钟
	tw.tween_property(fade_rect, "color:a", 0.55, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(fade_rect, "color:a", 1.0, 0.35)
	tw.tween_interval(0.5)
	tw.tween_property(fade_rect, "color:a", 0.2, 0.8).set_trans(Tween.TRANS_SINE)
	tw.tween_property(fade_rect, "color:a", 0.8, 0.3)
	tw.tween_property(fade_rect, "color:a", 0.0, 1.4).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.8)
	# 坐起来：视线从天花板转到前方，转身朝着床外
	tw.tween_property(cam, "rotation:x", 0.0, 1.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(player, "global_rotation:y", PI * 0.5, 1.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(cam, "position:y", 1.6, 1.6).set_trans(Tween.TRANS_SINE)
	# 下床：站到床边的地上
	var stand := _ground_at(sp.global_position + Vector3(-1.2, 0.5, 0.9))
	tw.tween_property(player, "global_position", stand + Vector3.UP * 0.05, 1.3).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(player, "global_rotation:y", 0.0, 1.3).set_trans(Tween.TRANS_SINE)   # 转身面朝窗户
	tw.parallel().tween_property(alarm, "volume_db", -40.0, 2.5)              # 闹钟声慢慢停下
	# 站起来（面朝窗户）：先听到远远的鲸鱼叫声（空灵的长回声），然后鲸鱼才从窗外游过
	tw.tween_callback(func():
		alarm.stop()
		player.set("pitch", 0.0)
		player.set_physics_process(true)
		player.set_process_unhandled_input(true)
		busy = false)
	tw.tween_interval(5.0)                                                    # 站起来后安静一会儿，再听到鲸鱼的叫声
	tw.tween_callback(_play_sfx.bind("res://assets/audio/whale_call.wav", -3.0))
	tw.tween_interval(3.0)
	tw.tween_callback(_whale_pass_window)


func _whale_pass_window() -> void:
	if stage != END_STAGE or end_door_open:
		return
	end_whale_started = true
	var c := (_end_node("island_10e_ground")).global_position   # 屋子中间
	whale.visible = true
	whale.scale = Vector3.ONE * 0.5                              # 约 15 米长
	whale.global_rotation = Vector3(0.0, -PI * 0.5, 0.0)         # 头朝 -X（游的方向）
	# 贴着后墙的窗户游过去：离窗外大约 8 米，正好在窗户的高度
	whale_from = c + Vector3(30.0, 2.0, -6.4)
	whale_to = c + Vector3(-42.0, 2.3, -6.4)
	whale.global_position = whale_from
	if whale_tw:
		whale_tw.kill()
	var tw := create_tween()
	whale_tw = tw
	tw.tween_method(_whale_step, 0.0, 1.0, 18.0)          # 大约 4 秒后游到窗前
	tw.tween_callback(func(): whale.visible = false)


func _is_end_door(hit: Dictionary) -> bool:
	if hit.is_empty() or stage != END_STAGE or end_door_open or busy:
		return false
	var node := hit["collider"] as Node
	while node:
		if String(node.name).begins_with("end_door_leaf"):
			return true
		node = node.get_parent()
	return false


func _close_end_door() -> void:
	var leaf := _end_node("end_door_leaf")
	if leaf:
		leaf.rotation.y = 0.0


func _open_end_door() -> void:
	# 开门：门外没有路，直接就是断崖和一架通到谷底的梯子；然后镜头慢慢拉远到全景
	end_door_open = true
	busy = true
	_play_sfx("res://assets/audio/door_open.mp3", -2.0, 0.92)    # 同一个门声，稍微低沉一点
	hint_label.text = ""
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	var leaf := _end_node("end_door_leaf")
	var cam: Camera3D = player.get("cam")
	var c := (_end_node("island_10e_ground")).global_position
	var door_pos := c + Vector3(0.0, 0.0, 3.45)                  # 门口（屋子前墙在 +Z 一侧，站到门槛上）
	var hill := _end_node("end_view_hill")
	if hill:
		hill.visible = false                 # 窗外的草坡只是给窗户看的，出门后就是一望无际的平原
	# 朝门外（+Z）转：走最短的方向，不会转好几圈
	var yaw := player.global_rotation.y
	var face_out := yaw + angle_difference(yaw, PI)
	var valley := _end_node("end_valley_ground")
	if valley:
		valley.visible = false               # 站在门口时看不到谷底：往下看是深不见底的
	var tw := create_tween()
	tw.tween_property(leaf, "rotation:y", PI * 0.5, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# 走到门槛上，平视门外：外面全是天空
	tw.parallel().tween_property(player, "global_position", Vector3(door_pos.x, player.global_position.y, door_pos.z - 0.6), 1.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(player, "global_rotation:y", face_out, 1.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(cam, "rotation:x", 0.0, 1.2).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.6)
	# 自己慢慢低头往下看：脚下是一架梯子，一直垂进深渊
	tw.tween_property(cam, "rotation:x", -1.15, 2.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(1.6)
	tw.tween_callback(_end_pull_back)


func _end_pull_back() -> void:
	# 低头看到梯子之后：镜头急速往下坠，扎进黑暗里 → 黑屏 → 慢慢亮起来，是参考图那个全景
	if end_cam == null:
		end_cam = Camera3D.new()
		end_cam.fov = 55.0
		end_cam.far = 3000.0
		add_child(end_cam)
	var pcam: Camera3D = player.get("cam")
	end_cam.global_transform = pcam.global_transform
	end_cam.make_current()
	fall_from = end_cam.global_transform
	# 梯子在门外（+Z 方向）：先往前扑出去，越过梯子，落在梯子外侧再往下掉
	var lad := _end_node("end_ladder")
	var lad_z := fall_from.origin.z + 0.5
	if lad:
		lad_z = (lad as Node3D).global_position.z
		var mi := lad as MeshInstance3D
		if mi and mi.mesh:
			var ab := mi.global_transform * mi.mesh.get_aabb()
			lad_z = ab.end.z
	lean_from = fall_from
	lean_dz = maxf(lad_z + 1.2 - fall_from.origin.z, 0.8)
	var tw := create_tween()
	# 被人从背后猛推一把：咚的一声，镜头往前一冲、头往下一甩，整个人扑出门外
	_play_push_thud()
	fade_rect.color = Color(0.0, 0.0, 0.0, 0.45)                 # 被撞的一瞬间眼前一黑
	tw.tween_property(fade_rect, "color:a", 0.0, 0.35)
	tw.parallel().tween_method(_end_lean_step, 0.0, 1.0, 0.7)
	tw.tween_callback(func(): fall_from = end_cam.global_transform)
	tw.tween_method(_end_fall_step, 0.0, 1.0, 2.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)   # 越掉越快
	tw.parallel().tween_property(fade_rect, "color:a", 1.0, 1.9).set_delay(0.7).set_ease(Tween.EASE_IN)
	tw.tween_interval(1.2)                    # 黑暗里停一会儿
	tw.tween_callback(_end_final_view)
	tw.tween_property(fade_rect, "color:a", 0.0, 3.0).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(2.0)
	tw.tween_callback(_whale_pass_sky)          # 鲸鱼从崖顶上方的天空慢慢从左游到右（约 32 秒，整个游出画面）
	tw.tween_interval(END_TITLE_AT)             # 鲸鱼游到画面里的时候
	tw.tween_callback(_show_end_title)          # 画面中间写出和开场页一模一样的标题
	tw.tween_interval(END_WHALE_TIME - END_TITLE_AT + 1.0)   # 等鲸鱼游出右边
	tw.tween_property(fade_rect, "color", Color(1.0, 0.97, 0.98, 1.0), 4.0)   # 慢慢变白（标题留在白底上）
	tw.parallel().tween_method(_end_music_out, 0.0, 1.0, 6.0)                 # 音乐像磁带慢慢停下来：越来越低、越来越慢，然后消失


func _end_music_out(t: float) -> void:
	if end_music == null:
		return
	end_music.pitch_scale = lerpf(1.0, 0.72, t * t)
	end_music.volume_db = lerpf(-2.0, -40.0, t * t)
	if t >= 1.0:
		end_music.stop()


func _end_lean_step(t: float) -> void:
	# 被推：前 0.15 秒猛地往前一冲（快进慢出），之后失去平衡继续往前栽出崖边
	var k := clampf(t / 0.15, 0.0, 1.0)
	var jolt := 1.0 - (1.0 - k) * (1.0 - k)
	var dz := lean_dz * (0.4 * jolt + 0.6 * t * t)
	var p := lean_from.origin + Vector3(0.0, -0.7 * t * t, dz)
	var f0 := -lean_from.basis.z
	var yaw := atan2(-f0.x, -f0.z)
	var pitch := asin(clampf(f0.y, -1.0, 1.0)) - 0.35 * jolt - 0.1 * t   # 头被往下一甩
	var roll := 0.14 * sin(k * PI) + 0.06 * t                               # 身体被撞歪
	var shake := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * 0.05 * (1.0 - t)
	end_cam.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), p + shake)


func _play_push_thud() -> void:
	# 合成一声闷响（低频 + 一点噪声，很快衰减）
	var rate := 22050
	var n := int(0.35 * rate)
	var data := PackedByteArray()
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * 14.0)
		var v := sin(TAU * (70.0 - 30.0 * t) * t) * 0.8 + randf_range(-1.0, 1.0) * 0.35 * exp(-t * 40.0)
		var iv := int(clampf(v * env, -1.0, 1.0) * 32767.0 * 0.9)
		data.append(iv & 0xFF)
		data.append((iv >> 8) & 0xFF)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	var ap := AudioStreamPlayer.new()
	ap.stream = w
	add_child(ap)
	ap.play()
	ap.finished.connect(ap.queue_free)


func _end_fall_step(t: float) -> void:
	# 往下坠：视角保持被推出去那一刻的样子不变，只有位置一路往下掉（越掉越快）
	var p := fall_from.origin + Vector3(0.0, -110.0 * t, 0.0)
	end_cam.global_transform = Transform3D(fall_from.basis, p)


func _end_final_view() -> void:
	var valley := _end_node("end_valley_ground")
	if valley:
		valley.visible = true
	var c := (_end_node("island_10e_ground")).global_position
	var eye := (player.get("cam") as Camera3D).global_position.y
	end_cam.global_transform = Transform3D(Basis.from_euler(Vector3(END_PITCH, 0.0, 0.0)), Vector3(c.x, eye, c.z + END_DIST))

var end_music: AudioStreamPlayer


func _whale_pass_sky() -> void:
	# 鲸鱼游过天空时响起结尾的音乐（降速 + 轻微走音的磁带感）
	var mpath := _audio_file("end_music")
	if mpath != "" and end_music == null:
		end_music = AudioStreamPlayer.new()
		end_music.stream = _sfx_stream(mpath)
		end_music.volume_db = -40.0
		add_child(end_music)
		end_music.play()
		create_tween().tween_property(end_music, "volume_db", -2.0, 4.0)
	var c := (_end_node("island_10e_ground")).global_position
	whale.scale = Vector3.ONE * 1.4
	whale.global_rotation = Vector3(0.0, PI * 0.5, 0.0)           # 头朝 +X（游的方向）
	# 从画面左边外面慢慢游到右边外面（鲸鱼约 40 米长，两头各多留一点）
	whale_from = c + Vector3(-200.0, 28.0, -40.0)
	whale_to = c + Vector3(200.0, 34.0, -40.0)
	if whale_tw:
		whale_tw.kill()                    # 窗外那次如果还没游完（开门开得早），先停掉，不然会把鲸鱼拖回去、最后还把它藏起来
	_whale_step(0.0)                       # 先放到起点（画面左边外面）再显示，不然第一帧会在上次的位置闪一下
	whale.visible = true
	var tw := create_tween()
	whale_tw = tw
	tw.tween_method(_whale_step, 0.0, 1.0, END_WHALE_TIME)
	tw.tween_callback(func(): whale.visible = false)


func _show_end_title() -> void:
	# 结尾标题：和开场页（title_screen.gd）同一个字体、位置、字号、描边、手写出现的方式和沙沙声
	var layer := CanvasLayer.new()
	layer.layer = 10                          # 在变白的那层上面：画面变白后标题还留着
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var l := Label.new()
	l.text = TitleScreen.TITLE
	l.add_theme_font_override("font", load(TitleScreen.FONT_TITLE))
	l.add_theme_color_override("font_color", TitleScreen.TEXT_COLOR)
	l.add_theme_color_override("font_outline_color", TitleScreen.TEXT_COLOR)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = TitleScreen.TITLE_TOP
	l.anchor_bottom = TitleScreen.TITLE_BOTTOM
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/title_write.gdshader")
	mat.set_shader_parameter("reveal_x", -100000.0)
	l.material = mat
	root.add_child(l)
	# 字号：和开场页 _layout_text() 一样的算法
	var vs := get_viewport().get_visible_rect().size
	var font: Font = load(TitleScreen.FONT_TITLE)
	var w_per_px := font.get_string_size(TitleScreen.TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0
	var title_px: float = min(vs.y * TitleScreen.TITLE_SIZE, vs.x * TitleScreen.TITLE_MAX_W / max(w_per_px, 0.01))
	var fs := maxi(10, int(round(title_px)))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_constant_override("outline_size", maxi(1, int(round(title_px * TitleScreen.TITLE_STROKE))))
	# 手写：笔尖匀速从左写到右（和开场页 _write_title() 一样）
	var text_w := font.get_string_size(TitleScreen.TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x0 := (vs.x - text_w) * 0.5
	var soft := fs * 0.18
	var x1 := x0 + text_w + soft * 2.0 + fs * 0.3
	mat.set_shader_parameter("soft", soft)
	mat.set_shader_parameter("mid_y", (TitleScreen.TITLE_BOTTOM - TitleScreen.TITLE_TOP) * vs.y * 0.5)
	mat.set_shader_parameter("reveal_x", x0)
	var st = load(TitleScreen.SCRIBBLE_SFX)
	if st is AudioStreamWAV:
		var w := st as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	var scr := AudioStreamPlayer.new()
	scr.stream = st
	scr.volume_db = -60.0
	add_child(scr)
	scr.play()
	var vt := create_tween()
	vt.tween_property(scr, "volume_db", TitleScreen.SCRIBBLE_DB, 0.25)
	vt.tween_interval(max(TitleScreen.WRITE_TIME - 0.6, 0.1))
	vt.tween_property(scr, "volume_db", -60.0, 0.35)
	var tw := create_tween()
	tw.tween_method(func(x: float): mat.set_shader_parameter("reveal_x", x), x0, x1, TitleScreen.WRITE_TIME)
	tw.tween_callback(func():
		mat.set_shader_parameter("reveal_x", 100000.0)
		scr.stop()
		scr.queue_free())


func _whale_step(t: float) -> void:
	whale.global_position = whale_from.lerp(whale_to, t)
	var tt := Time.get_ticks_msec() / 1000.0
	whale.global_position.y += sin(tt * 1.8) * 0.15     # 身体只轻轻起伏，摆动交给身体本身
	whale.rotation.z = sin(tt * 0.5) * 0.05
	whale.rotation.x = 0.0
	_update_whale_swim()


func _setup_whale_swim() -> void:
	# 把模型原来的材质换成"会游动"的着色器，贴图照用原来的
	whale_mats.clear()
	for node in whale.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(si) as StandardMaterial3D
			if src == null or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue                         # 透明的角膜保持原样
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/whale_swim.gdshader")
			m.set_shader_parameter("albedo", src.albedo_color)
			if src.albedo_texture:
				m.set_shader_parameter("albedo_tex", src.albedo_texture)
			if src.normal_enabled and src.normal_texture:
				m.set_shader_parameter("normal_tex", src.normal_texture)
				m.set_shader_parameter("has_normal", true)
			m.set_shader_parameter("roughness", src.roughness)
			mi.set_surface_override_material(si, m)
			whale_mats.append(m)
	_update_whale_swim()


func _update_whale_swim() -> void:
	var xf := whale.global_transform
	var inv := xf.affine_inverse()
	for m in whale_mats:
		m.set_shader_parameter("whale_xf", Projection(xf))
		m.set_shader_parameter("whale_inv", Projection(inv))


func _end_cam_step(t: float) -> void:
	# 按俯视草图：从门口出发，向左绕一个大弧线飞出去，最后停在正对房子的远处；
	# 镜头高度一直不变（和站在门口时一样高），水平方向慢慢转 180°：从面朝外 → 回头看着房子
	var e := t * t * (3.0 - 2.0 * t)
	var p0 := end_from.origin
	var c := (_end_node("island_10e_ground")).global_position
	var p2 := Vector3(c.x, p0.y, c.z + END_DIST)
	var p1 := Vector3(c.x - END_DIST * 0.55, p0.y, c.z + END_DIST * 0.45)   # 弧线往左鼓出去
	var p := p0.lerp(p1, e).lerp(p1.lerp(p2, e), e)
	var yaw := PI + PI * e                      # 面朝外(+Z) → 经过面朝右(+X) → 面朝房子(-Z)
	var pitch := lerpf(end_pitch0, END_PITCH, smoothstep(0.0, 0.5, t))
	end_cam.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), p)


func _setup_end_grass() -> void:
	# 结尾：和旋转木马岛、摩天轮岛一样的厚草。从窗户看出去，草要一直铺到很远，
	# 否则草停住的地方后面会露出一条"平地"，看起来像凸出来的一块
	var isl := island_nodes.get("10e") as Node3D
	if isl == null:
		return
	var c := (isl.find_child("island_10e_ground", true, false) as Node3D).global_position   # 屋子中间
	var edge := c.z + 3.0                     # 崖边（屋子前墙那条线）
	var lawn := _toon_mat(TOON_GRASS_A.lerp(TOON_GRASS_B, 0.3), TOON_GRASS_B, 0.0)
	lawn.set_shader_parameter("blotch_scale", 0.12)
	for nm in ["end_valley_ground"]:
		var g := isl.find_child(nm, true, false) as MeshInstance3D
		if g:
			g.material_override = lawn
	var gm := _toon_grass_mat()
	gm.set_shader_parameter("clear_center", c)
	gm.set_shader_parameter("clear_radius", 4.3)        # 屋子里不长草
	gm.set_shader_parameter("fade_far", 240.0)          # 快到最远处时草才慢慢变矮
	gm.set_shader_parameter("tint_var", 0.18)
	var clump := _make_grass_clump()
	var light_clump := _make_grass_clump(2)             # 远处的草：每簇只有 2 片叶子（远看一样，画起来轻很多，不卡）
	var dense := _grass_tile(clump, false)              # 近处：密
	var sparse := _grass_tile_n(light_clump, 1100, 77)  # 中间：稀一点（远看一样是一片草）
	var far := _grass_tile_n(light_clump, 1100, 91, 8.0)      # 很远：16 米一块（密度和以前的远处一样，块数少四倍）
	# 草只长在真实的崖顶上（崖边这一侧往里），崖边外面就是悬空，什么都不放
	# 窗户朝 -Z：草要左右两边都铺满（以前只铺了左半边，右边远处露出光秃秃的地面）
	var k := 0
	var tz := edge - 4.0
	while tz > c.z - 235.0:
		var tx := 235.0
		while tx > -235.0:
			var dist := Vector2(tx, tz - c.z).length()
			if dist < 120.0:
				_add_end_grass_tile(dense if dist < 30.0 else sparse, gm, Vector3(c.x + tx, c.y, tz), k)
				k += 1
			tx -= 8.0
		tz -= 8.0
	# 很远的一圈：16 米一块（格子中心对齐，不和上面 8 米的草块重叠）
	tz = c.z - 4.0 - 8.0
	while tz > c.z - 240.0:
		var tx := 240.0 - 8.0
		while tx > -240.0:
			var dist := Vector2(tx, tz - c.z).length()
			if dist >= 120.0 + 8.0 and dist < 240.0:
				_add_end_grass_tile(far, gm, Vector3(c.x + tx, c.y, tz), k)
				k += 1
			tx -= 16.0
		tz -= 16.0
	_setup_cliff_grass(isl)


func _setup_cliff_grass(isl: Node3D) -> void:
	# 崖壁：和崖顶一样的草（同一种草簇、同一个材质），从竖直的崖壁上横着长出来
	var ground := isl.find_child("island_10e_ground", true, false) as MeshInstance3D
	var lad := isl.find_child("end_ladder", true, false) as Node3D
	if ground == null or lad == null:
		return
	var box := ground.global_transform * ground.get_aabb()
	var face_z := box.end.z                    # 崖壁那一面（朝着门外 +Z）
	var top := box.end.y
	var bottom := box.position.y
	var cx := lad.global_position.x            # 梯子 / 门的正下方
	var gm := _toon_grass_mat()
	gm.set_shader_parameter("wall", true)
	gm.set_shader_parameter("color_a", END_CLIFF_A)
	gm.set_shader_parameter("color_b", END_CLIFF_B)
	gm.set_shader_parameter("blotch_scale", 0.35)
	gm.set_shader_parameter("tint_var", 0.3)
	var clump := _make_grass_clump()
	var near := _cliff_grass_tile(clump, 1100, 4.0, 501)     # 门口正下方：和崖顶的草一样密
	var far := _cliff_grass_tile(clump, 1800, 8.0, 502)      # 其余：16 米一块，稍稀一点
	var k := 0
	# 门口正下方：8 米一块（左右各 16 米、往下 16 米）
	var ty := top - 4.0
	while ty > top - 16.0:
		var tx := -12.0
		while tx <= 12.0:
			_add_cliff_grass_tile(near, gm, Vector3(cx + tx, ty, face_z), k)
			k += 1
			tx += 8.0
		ty -= 8.0
	# 其余整面崖壁：16 米一块（最后的远景里左右各看得到 110 米左右）
	ty = top - 8.0
	while ty > bottom - 8.0:            # 最下面一排也铺满（崖底被谷底地面挡住）
		var tx := -128.0 + 8.0
		while tx < 128.0:
			var in_near := ty > top - 16.0 and absf(tx) < 16.0
			if not in_near:
				_add_cliff_grass_tile(far, gm, Vector3(cx + tx, ty, face_z), k)
				k += 1
			tx += 16.0
		ty -= 16.0


func _cliff_grass_tile(clump: Mesh, n: int, half: float, seed_v: int) -> MultiMesh:
	# 一块竖着的草皮（贴在崖壁上，中心在原点）：草从墙里往外（+Z）长，稍微朝上翘
	# 崖壁是完整的一整面（梯子立在墙外 0.45 米，不嵌进墙里）
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = clump
	mm.instance_count = n
	for i in n:
		var p := Vector3(r.randf_range(-half, half), r.randf_range(-half, half), -0.02)
		var up := Vector3(r.randf_range(-0.35, 0.35), r.randf_range(0.05, 0.6), 1.0).normalized()
		var s := r.randf_range(0.28, 0.5)
		var bas := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(s * 1.3, s, s * 1.3))
		mm.set_instance_transform(i, Transform3D(bas, p))
	return mm


func _add_cliff_grass_tile(mm: MultiMesh, gm: ShaderMaterial, pos: Vector3, k: int) -> void:
	var t := MultiMeshInstance3D.new()
	t.name = "Grass_w%d_10e" % k
	t.multimesh = mm
	t.material_override = gm
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.visibility_range_end = 330.0           # 最后的远景离崖壁 140 米，两边远一点的也要画
	t.visibility_range_end_margin = 20.0
	add_child(t)
	t.global_position = pos
	t.visible = false


func _add_end_grass_tile(mm: MultiMesh, gm: ShaderMaterial, pos: Vector3, k: int) -> void:
	var t := MultiMeshInstance3D.new()
	t.name = "Grass_e%d_10e" % k
	t.multimesh = mm
	t.material_override = gm
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.visibility_range_end = 240.0
	t.visibility_range_end_margin = 20.0
	add_child(t)
	t.global_position = pos
	t.visible = false


func _grass_tile_n(clump: Mesh, n: int, seed_v: int, half := 4.0) -> MultiMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = clump
	mm.instance_count = n
	for i in n:
		var p := Vector3(r.randf_range(-half, half), -0.02, r.randf_range(-half, half))
		var sc := r.randf_range(0.32, 0.55)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(sc * 1.4, sc, sc * 1.4)), p))
	return mm

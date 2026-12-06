extends Control
## 迷宫小地图：开过的地方慢慢亮起来，箭头表示自己的位置和朝向

const MAP_PX := 240                 # 小地图图片的像素
const SIZE_M := 79.4               # 对应迷宫的实际大小（米）
const REVEAL_R := 17.0              # 开到一个地方时，周围多少米会亮起来
const FOG := Color(0.33, 0.40, 0.34)   # 没探索的地方的底色

var center := Vector3.ZERO          # 迷宫中心（世界坐标）
var player: Node3D
var fog: Image
var fog_tex: ImageTexture
var last_cell := Vector2i(-999, -999)
var map_rect: TextureRect
var fog_rect: TextureRect
var arrow: Control


func _ready() -> void:
	custom_minimum_size = Vector2(MAP_PX, MAP_PX)
	size = Vector2(MAP_PX, MAP_PX)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 方形地图：没有外框，边缘柔和地淡出
	var round_mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 q = abs(UV - vec2(0.5));
	float d = max(q.x, q.y);                 // 方形，边缘柔和淡出
	c.a *= smoothstep(0.5, 0.475, d);
	COLOR = c;
}"""
	round_mat.shader = sh
	map_rect = TextureRect.new()
	map_rect.texture = load("res://assets/minigame/maze_minimap.png")
	map_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	map_rect.size = Vector2(MAP_PX, MAP_PX)
	map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_rect.material = round_mat
	add_child(map_rect)
	# 迷雾：一开始全黑，只留中间的梯子
	fog = Image.create(MAP_PX, MAP_PX, false, Image.FORMAT_RGBA8)
	fog.fill(FOG)
	_reveal_px(Vector2(MAP_PX / 2.0, MAP_PX / 2.0), 7.0)
	fog_tex = ImageTexture.create_from_image(fog)
	fog_rect = TextureRect.new()
	fog_rect.texture = fog_tex
	fog_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fog_rect.size = Vector2(MAP_PX, MAP_PX)
	fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog_rect.material = round_mat
	add_child(fog_rect)
	arrow = Control.new()                       # 箭头画在最上层
	arrow.size = Vector2(MAP_PX, MAP_PX)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(_draw_arrow)
	add_child(arrow)


func _to_px(p: Vector3) -> Vector2:
	var l := p - center
	return Vector2((l.x / SIZE_M + 0.5) * MAP_PX, (l.z / SIZE_M + 0.5) * MAP_PX)


func _reveal_px(c: Vector2, r: float) -> void:
	for y in range(int(c.y - r), int(c.y + r) + 1):
		for x in range(int(c.x - r), int(c.x + r) + 1):
			if x < 0 or y < 0 or x >= MAP_PX or y >= MAP_PX:
				continue
			# 边缘柔和：中心完全透明，往外慢慢过渡回底色
			var k := Vector2(x, y).distance_to(c) / r
			if k > 1.0:
				continue
			var a := smoothstep(0.45, 1.0, k)
			var old := fog.get_pixel(x, y)
			if a < old.a:
				fog.set_pixel(x, y, Color(FOG.r, FOG.g, FOG.b, a))


func _process(_delta: float) -> void:
	if player == null or not visible:
		return
	var p := _to_px(player.global_position)
	var cell := Vector2i(int(p.x), int(p.y))
	if cell != last_cell:
		last_cell = cell
		_reveal_px(p, REVEAL_R / SIZE_M * MAP_PX)
		fog_tex.update(fog)
	arrow.queue_redraw()


func _draw_arrow() -> void:
	if player == null:
		return
	var p := _to_px(player.global_position)
	p = p.clamp(Vector2(8, 8), Vector2(MAP_PX - 8, MAP_PX - 8))     # 在迷宫外面时，小车贴在地图边上
	var f := -player.global_transform.basis.z
	var ang := atan2(f.x, -f.z)
	# 小碰碰车（俯视）：圆圆的车身、一圈黑色防撞圈、座位、车头的小灯
	var body := PackedVector2Array()
	var ring := PackedVector2Array()
	for i in 20:
		var t := TAU * i / 20.0
		var v := Vector2(cos(t) * 5.5, sin(t) * 7.0)
		body.append(p + v.rotated(ang))
		ring.append(p + (v * 1.25).rotated(ang))
	arrow.draw_colored_polygon(ring, Color(0.18, 0.14, 0.16))
	arrow.draw_colored_polygon(body, Color(1.0, 0.55, 0.72))
	arrow.draw_circle(p + Vector2(0, 2.0).rotated(ang), 2.6, Color(0.45, 0.20, 0.30))       # 座位
	arrow.draw_circle(p + Vector2(0, -5.2).rotated(ang), 1.4, Color(1.0, 0.95, 0.55))      # 车头的灯
	arrow.draw_line(p + Vector2(0, 0).rotated(ang), p + Vector2(0, -2.5).rotated(ang), Color(0.25, 0.25, 0.3), 1.2)   # 方向盘杆

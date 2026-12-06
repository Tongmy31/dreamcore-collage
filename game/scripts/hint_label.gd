extends Label
## 游戏里的提示字：和开场页 "game start" 同一套样式
##   Press Start 2P 像素字、黑字、白色柔光投影（3 层白色描边叠出来，对应 Figma：X0 Y0 模糊 5，白 55%）
##   字号 = 屏幕高度 × size_ratio（和 "game start" 一样是 0.022），窗口变了自动跟着变
## 用法：把 Label.new() 换成 HintLabel.new()，其他照常（text、位置、淡入淡出都不用改）

const TitleScreen := preload("res://scripts/title_screen.gd")

var size_ratio := 0.022
var _glow: Array[Label] = []
var _fs := -1


func _ready() -> void:
	var f: Font = load(TitleScreen.FONT_START)
	add_theme_font_override("font", f)
	add_theme_color_override("font_color", TitleScreen.TEXT_COLOR)
	remove_theme_color_override("font_shadow_color")          # 去掉以前的紫色阴影，换成白色柔光
	var layer_a := 1.0 - pow(1.0 - TitleScreen.START_SHADOW_OPACITY, 1.0 / 3.0)
	for k in 3:
		var g := Label.new()
		g.add_theme_font_override("font", f)
		g.add_theme_color_override("font_color", Color(0, 0, 0, 0))   # 只画描边，不画字
		var c: Color = TitleScreen.START_SHADOW_COLOR
		c.a = layer_a
		g.add_theme_color_override("font_outline_color", c)
		g.set_anchors_preset(Control.PRESET_FULL_RECT)
		g.show_behind_parent = true
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(g)
		_glow.append(g)
	_sync(true)


func _process(_delta: float) -> void:
	_sync(false)


func _sync(force: bool) -> void:
	# 投影层跟着字的内容、对齐方式和字号走
	var fs := maxi(8, int(round(get_viewport().get_visible_rect().size.y * size_ratio)))
	var size_changed := force or fs != _fs
	if size_changed:
		_fs = fs
		add_theme_font_size_override("font_size", fs)
	for k in _glow.size():
		var g := _glow[k]
		if g.text != text:
			g.text = text
		g.horizontal_alignment = horizontal_alignment
		g.vertical_alignment = vertical_alignment
		if size_changed:
			g.add_theme_font_size_override("font_size", fs)
			var o := float(k + 1) / float(_glow.size())
			g.add_theme_constant_override("outline_size", maxi(1, int(round(fs * TitleScreen.START_SHADOW_BLUR * o))))

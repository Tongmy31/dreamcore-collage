shader_type canvas_item;
// 开场页标题的"手写"显现：笔尖从左往右走，走过的地方字才出现
// reveal_x：笔尖现在的位置（Label 自己的坐标，像素）
// soft：笔尖边缘的柔和宽度；slant：笔尖边缘稍微斜一点，更像手在写

uniform float reveal_x = 100000.0;
uniform float soft = 30.0;
uniform float slant = 0.35;
uniform float mid_y = 0.0;

varying vec2 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float edge = lpos.x + (mid_y - lpos.y) * slant;
	c.a *= 1.0 - smoothstep(reveal_x - soft, reveal_x, edge);
	COLOR = c;
}

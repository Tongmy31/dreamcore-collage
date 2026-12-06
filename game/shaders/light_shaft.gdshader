shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// 从水面斜照下来的光柱：上面亮、下面渐渐消失，两边柔和，轻轻地闪动
uniform vec3 color : source_color = vec3(0.55, 0.85, 0.85);
uniform float strength = 0.18;
uniform float seed = 0.0;

void fragment() {
    float side = sin(UV.x * 3.14159);
    side = pow(side, 2.0);
    float fall = pow(1.0 - UV.y, 1.6);
    float flicker = 0.75 + 0.25 * sin(TIME * 0.7 + seed * 6.0 + UV.x * 4.0);
    float a = side * fall * flicker * strength;
    // 离镜头太近时变淡，免得糊在脸上
    float dist = length(VERTEX);
    a *= smoothstep(4.0, 18.0, dist);
    ALBEDO = color * a;
}

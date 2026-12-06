shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, cull_back;

// 透明肥皂泡：边缘有彩虹色，中间几乎透明，带一个高光点
void fragment() {
    float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
    float rim = pow(f, 2.2);
    vec3 irid = 0.62 + 0.38 * cos(6.2831 * (f * 1.4 + vec3(0.0, 0.33, 0.67)));
    vec3 L = normalize(vec3(-0.5, 0.6, 0.6));
    float hl = pow(max(dot(NORMAL, L), 0.0), 70.0);
    ALBEDO = mix(vec3(1.0), irid, 0.7) + vec3(hl);
    ALPHA = clamp(rim * 0.8 + hl + 0.03, 0.0, 1.0);
}

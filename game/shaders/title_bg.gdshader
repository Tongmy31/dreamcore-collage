shader_type canvas_item;

// 开场页背景：和游戏里一样的钴蓝→淡紫→粉色天空，慢慢飘的粉色云，中间一团柔光，颗粒和暗角
uniform vec3 top_color : source_color = vec3(0.17, 0.27, 0.74);
uniform vec3 mid_color : source_color = vec3(0.45, 0.55, 0.92);
uniform vec3 horizon_color : source_color = vec3(0.86, 0.72, 0.92);
uniform vec3 cloud_pink : source_color = vec3(0.98, 0.72, 0.86);
uniform vec3 cloud_shadow : source_color = vec3(0.66, 0.58, 0.90);
uniform float fade = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0; float a = 0.5;
    for (int i = 0; i < 6; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
    return v;
}

void fragment() {
    vec2 uv = UV;
    float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
    float h = 1.0 - uv.y;                         // 0 = 底部，1 = 顶部
    vec3 col = mix(horizon_color, mid_color, smoothstep(0.05, 0.55, h));
    col = mix(col, top_color, smoothstep(0.5, 1.05, h));

    // 两层云：远的慢、近的快，越往下（靠近地平线）越扁
    vec2 p = vec2(uv.x * aspect, uv.y) ;
    float t = TIME * 0.012;
    vec2 q = vec2(p.x * 1.6 + t, p.y * 3.4 / (0.35 + h));
    float c1 = fbm(q * 1.2);
    float c2 = fbm(q * 2.1 + vec2(t * 1.8, 3.0));
    float shape = smoothstep(0.52, 0.70, c1) * smoothstep(0.0, 0.25, h) * (1.0 - smoothstep(0.85, 1.0, h));
    float lit = clamp((c1 - fbm(q * 1.2 + vec2(0.05, 0.04))) * 6.0 + 0.55, 0.0, 1.0);
    vec3 cc = mix(cloud_shadow, cloud_pink, lit);
    cc = mix(cc, vec3(1.0, 0.94, 0.97), lit * 0.35);
    col = mix(col, cc, shape * 0.9);
    col = mix(col, cloud_pink, smoothstep(0.55, 0.75, c2) * 0.25 * smoothstep(0.1, 0.5, h));

    // 画面中间一团暖粉的柔光（标题后面）
    vec2 d = (uv - vec2(0.5, 0.46)) * vec2(aspect, 1.0);
    col += vec3(1.0, 0.82, 0.90) * exp(-dot(d, d) * 3.2) * 0.32;

    // 暗角 + 颗粒
    vec2 v = uv - 0.5;
    col *= mix(0.72, 1.0, smoothstep(0.85, 0.2, length(v * vec2(1.0, 0.85))));
    col += (hash(floor(FRAGCOORD.xy) + fract(TIME * 7.13) * 91.7) - 0.5) * 0.04;

    COLOR = vec4(col * fade, 1.0);
}

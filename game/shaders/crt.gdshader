shader_type canvas_item;
// 老式 CRT 显示器：屏幕向外鼓起的弧形、扫描线、轻微色差、四角变暗、微微闪烁
uniform float curve = 0.10;
uniform float scan = 0.18;
uniform float vignette = 0.35;

vec2 bend(vec2 uv) {
    vec2 c = uv * 2.0 - 1.0;
    c *= 1.0 + curve * dot(c, c) * vec2(0.7, 1.0);
    return c * 0.5 + 0.5;
}
void fragment() {
    vec2 uv = bend(UV);
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        COLOR = vec4(0.02, 0.02, 0.02, 1.0);
    } else {
        float px = 1.0 / 640.0;
        vec3 col;
        col.r = texture(TEXTURE, uv + vec2(px * 0.6, 0.0)).r;
        col.g = texture(TEXTURE, uv).g;
        col.b = texture(TEXTURE, uv - vec2(px * 0.6, 0.0)).b;
        float line = step(1.5, mod(FRAGCOORD.y, 3.0));      // 按屏幕像素画扫描线，不会出现波纹
        col *= 1.0 - scan * line;
        vec2 d = uv - 0.5;
        col *= 1.0 - vignette * dot(d, d) * 2.2;
        col *= 0.97 + 0.03 * sin(TIME * 60.0);
        col += vec3(0.03, 0.05, 0.05);           // 屏幕玻璃的微光
        COLOR = vec4(col, 1.0);
    }
}

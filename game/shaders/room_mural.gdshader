shader_type spatial;
// 墙上的贴画：蓝天白云 + 一条地平线 + 下面的绿草地，带一点旧照片的褪色和颗粒
uniform vec3 sky_top : source_color = vec3(0.24, 0.40, 0.72);
uniform vec3 sky_low : source_color = vec3(0.62, 0.74, 0.86);
uniform vec3 grass_far : source_color = vec3(0.48, 0.60, 0.22);
uniform vec3 grass_near : source_color = vec3(0.30, 0.45, 0.12);
uniform float horizon = 1.05;      // 地平线离地高度（米）
uniform float floor_y = 0.0;

varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; } return v; }
void fragment() {
    float u = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
    float v = wpos.y - floor_y;
    float hz = horizon + 0.12 * sin(u * 0.45 + 1.3) + 0.05 * sin(u * 1.3);
    vec3 col;
    if (v > hz) {
        float t = clamp((v - hz) / 1.9, 0.0, 1.0);
        col = mix(sky_low, sky_top, t);
        float c = fbm(vec2(u * 0.55, v * 1.1) + vec2(3.1, 0.0));
        float cloud = smoothstep(0.52, 0.72, c) * smoothstep(hz, hz + 0.4, v);
        col = mix(col, vec3(0.92, 0.93, 0.95), cloud * 0.85);
    } else {
        float t = clamp((hz - v) / hz, 0.0, 1.0);
        col = mix(grass_far, grass_near, t);
        col *= 0.88 + 0.24 * vnoise(vec2(u, v) * 18.0);
    }
    col = mix(col, vec3(dot(col, vec3(0.33))), 0.12);           // 褪色
    col *= 0.92 + 0.08 * hash(floor(vec2(u, v) * 220.0));        // 印刷颗粒
    ALBEDO = col;
    ROUGHNESS = 0.9;
    SPECULAR = 0.15;
}

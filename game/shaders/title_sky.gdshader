shader_type sky;

// 开场页天空：复古的薄荷青天空，地平线一条奶白色的云带
uniform vec3 top_color : source_color = vec3(0.40, 0.62, 0.64);
uniform vec3 mid_color : source_color = vec3(0.56, 0.74, 0.73);
uniform vec3 horizon_color : source_color = vec3(0.82, 0.86, 0.80);
uniform vec3 cloud_color : source_color = vec3(0.97, 0.95, 0.88);
uniform vec3 cloud_shade : source_color = vec3(0.80, 0.82, 0.78);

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

void sky() {
    vec3 d = EYEDIR;
    float h = d.y;
    vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.25, h));
    col = mix(col, top_color, smoothstep(0.2, 0.8, h));
    if (h > -0.05) {
        // 云带：贴着地平线的一长条，往上越来越稀
        float az = atan(d.x, -d.z);
        vec2 uv = vec2(az * 3.0 + TIME * 0.004, h * 14.0);
        float c = fbm(uv * vec2(1.0, 1.6));
        float band = smoothstep(0.24, 0.02, h);          // 越靠近地平线越多
        float shape = smoothstep(0.55 - band * 0.35, 0.75 - band * 0.25, c) * smoothstep(-0.05, 0.02, h);
        float lit = clamp((c - fbm(uv * vec2(1.0, 1.6) + vec2(0.0, 0.08))) * 5.0 + 0.6, 0.0, 1.0);
        col = mix(col, mix(cloud_shade, cloud_color, lit), shape * 0.95);
        // 零星的小云
        float s = smoothstep(0.62, 0.72, fbm(vec2(az * 5.0 - TIME * 0.003, h * 9.0) + 7.0)) * smoothstep(0.08, 0.2, h) * smoothstep(0.5, 0.3, h);
        col = mix(col, cloud_color, s * 0.8);
    }
    COLOR = col;
}

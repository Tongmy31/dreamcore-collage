shader_type spatial;

// 水底的地面：本身的颜色 + 一点点起伏 + 水面投下来的、慢慢游动的光纹（焦散）
uniform vec3 base_color : source_color = vec3(0.16, 0.42, 0.12);
uniform float variation = 0.12;
uniform float caustic_strength = 0.55;
uniform float caustic_scale = 0.18;
uniform vec3 caustic_color : source_color = vec3(0.80, 1.0, 0.95);

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// 两层 Voronoi 边缘叠起来，像水面折射下来的网状光
float caustic(vec2 p, float t) {
    float c = 0.0;
    for (int k = 0; k < 2; k++) {
        vec2 q = p * (1.0 + float(k) * 0.7) + vec2(t * (0.3 + float(k) * 0.2), t * 0.17 * (float(k) * 2.0 - 1.0));
        vec2 g = floor(q); vec2 f = fract(q);
        float d1 = 8.0; float d2 = 8.0;
        for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
            vec2 o = vec2(float(x), float(y));
            vec2 h = vec2(hash(g + o), hash(g + o + 17.3));
            h = 0.5 + 0.45 * sin(t * 0.8 + 6.2831 * h);
            float d = length(o + h - f);
            if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
        }
        c += pow(clamp(1.0 - (d2 - d1) * 2.6, 0.0, 1.0), 4.0);
    }
    return c * 0.6;
}

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
    float n = vnoise(wpos.xz * 0.08) * 0.6 + vnoise(wpos.xz * 0.6) * 0.4;
    vec3 c = base_color * (1.0 - variation + n * variation * 2.0);
    float cs = caustic(wpos.xz * caustic_scale, TIME * 0.6);
    ALBEDO = c;
    EMISSION = caustic_color * cs * caustic_strength * (0.4 + 0.6 * length(c));
    ROUGHNESS = 0.95;
}

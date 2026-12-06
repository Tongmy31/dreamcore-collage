shader_type sky;

// 从水下往上看：头顶是起伏的水面，太阳在水面上化成一团光晕，
// 往四周越来越暗，地平线以下是深深的海蓝
uniform vec3 deep : source_color = vec3(0.015, 0.05, 0.12);
uniform vec3 mid : source_color = vec3(0.03, 0.17, 0.30);
uniform vec3 surface : source_color = vec3(0.12, 0.40, 0.55);
uniform vec3 glow : source_color = vec3(0.80, 0.96, 1.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, -0.55);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0; float a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(3.1, 1.7); a *= 0.5; }
    return v;
}

void sky() {
    vec3 d = EYEDIR;
    float h = d.y;
    vec3 S = normalize(sun_dir);
    float sd = max(dot(d, S), 0.0);

    // 底色：下面深，往上渐渐变亮变青
    vec3 col = mix(deep, mid, smoothstep(-0.35, 0.15, h));
    col = mix(col, surface, smoothstep(0.1, 0.85, h));

    // 太阳附近的大光晕（越靠近越亮）
    float halo = pow(sd, 4.0) * 0.35 + pow(sd, 18.0) * 0.6 + pow(sd, 120.0) * 1.6;
    col += glow * halo * smoothstep(-0.1, 0.4, h);

    if (h > 0.02) {
        // 把视线投到头顶的水面上，做出起伏的波纹
        vec2 uv = d.xz / (h + 0.08) * 0.9;
        float t = TIME * 0.05;
        vec2 warp = vec2(fbm(uv * 0.8 + vec2(t, -t)), fbm(uv * 0.8 + vec2(-t * 1.3, t) + 5.2));
        float n = fbm(uv * 1.7 + warp * 1.8 + t * 2.0);
        float ridge = pow(1.0 - abs(n * 2.0 - 1.0), 7.0);          // 波峰亮线
        float fine = pow(1.0 - abs(fbm(uv * 5.0 + warp * 3.0 - t * 3.0) * 2.0 - 1.0), 10.0);
        float overhead = smoothstep(0.05, 0.6, h);                // 只有往上看才看得清水面
        // 波谷暗一点、波峰亮一点；离太阳越近，高光越强
        col *= mix(1.0, 0.70 + n * 0.55, overhead);
        col += glow * (ridge * 0.18 + fine * 0.10) * overhead * (0.35 + halo * 1.8);
        // 太阳正下方：一闪一闪的碎光
        float sparkle = step(0.86, vnoise(uv * 14.0 + t * 20.0)) * pow(sd, 10.0);
        col += glow * sparkle * 0.8 * overhead;
    }

    // 从太阳往下散开的光束（很淡）
    float rays = fbm(vec2(atan(d.x - S.x * 0.3, d.z - S.z * 0.3) * 6.0, TIME * 0.08));
    col += glow * pow(rays, 3.0) * 0.12 * pow(sd, 2.0) * smoothstep(-0.2, 0.5, h);

    COLOR = col;
}

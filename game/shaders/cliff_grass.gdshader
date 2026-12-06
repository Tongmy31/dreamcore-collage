shader_type spatial;
// 长满草的崖壁：细密的草叶纹理 + 竖向的明暗条纹，越往下越暗一点
uniform vec3 dark : source_color = vec3(0.12, 0.24, 0.08);
uniform vec3 mid : source_color = vec3(0.24, 0.40, 0.14);
uniform vec3 light : source_color = vec3(0.40, 0.56, 0.22);
uniform float top_y = 0.0;
uniform float depth = 120.0;
varying vec3 wpos;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
    vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec3 p = wpos;
    float fine = vnoise(p * vec3(9.0, 3.0, 9.0)) * 0.5 + vnoise(p * vec3(26.0, 7.0, 26.0)) * 0.5;
    float streak = vnoise(vec3(p.x * 0.35 + p.z * 0.35, p.y * 0.02, 0.0));
    float big = vnoise(p * 0.06);
    vec3 c = mix(dark, mid, 0.4 + 0.5 * fine);
    c = mix(c, light, smoothstep(0.6, 0.95, fine) * 0.35);
    c *= 0.85 + 0.3 * streak;
    c *= 0.9 + 0.2 * big;
    float h = clamp((p.y - (top_y - depth)) / depth, 0.0, 1.0);
    c *= mix(0.7, 1.0, h);
    ALBEDO = c;
    ROUGHNESS = 0.95;
    SPECULAR = 0.06;
    NORMAL = normalize(NORMAL + (vec3(fine, vnoise(p * 20.0 + 3.0), streak) - 0.5) * 0.3);
}

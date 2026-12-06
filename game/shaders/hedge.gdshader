shader_type spatial;
// 修剪整齐的树篱：细密的小叶子，明暗柔和；底部更暗，顶上受光
uniform vec3 dark : source_color = vec3(0.10, 0.20, 0.07);
uniform vec3 mid : source_color = vec3(0.19, 0.34, 0.12);
uniform vec3 light : source_color = vec3(0.32, 0.47, 0.18);
varying vec3 wpos;
varying vec3 wn;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
    vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void fragment() {
    float fine = vnoise(wpos * 38.0) * 0.5 + vnoise(wpos * 75.0) * 0.5;      // 一片片小叶子
    float soft = vnoise(wpos * 3.0);                                           // 大块的明暗起伏
    vec3 c = mix(dark, mid, 0.35 + 0.5 * fine);
    c = mix(c, light, smoothstep(0.55, 0.9, fine) * 0.45);
    c *= 0.9 + 0.2 * soft;
    c *= mix(0.55, 1.0, clamp(wpos.y / 2.2, 0.0, 1.0));
    c *= 1.0 + 0.12 * max(wn.y, 0.0);
    ALBEDO = c;
    ROUGHNESS = 0.95;
    SPECULAR = 0.08;
    // 让表面有一点凹凸感
    NORMAL = normalize(NORMAL + (vec3(fine, vnoise(wpos * 40.0 + 7.0), soft) - 0.5) * 0.35);
}

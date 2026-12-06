shader_type spatial;
// 白色碎石小路
uniform vec3 base : source_color = vec3(0.90, 0.88, 0.83);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
    float g = hash(floor(wpos.xz * 45.0));
    float pebble = smoothstep(0.82, 0.95, vnoise(wpos.xz * 9.0));
    float big = vnoise(wpos.xz * 0.35);
    vec3 c = base * (0.9 + 0.12 * g) * (0.94 + 0.08 * big);
    c = mix(c, vec3(0.72, 0.70, 0.66), pebble * 0.5);
    ALBEDO = c;
    ROUGHNESS = 0.9;
}

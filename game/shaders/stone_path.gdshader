shader_type spatial;
// 白色石板路：大小不一的长方形石板，石板之间有浅灰色的缝，每块颜色略有不同
uniform vec3 stone : source_color = vec3(0.90, 0.88, 0.83);
uniform vec3 grout : source_color = vec3(0.62, 0.60, 0.55);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
    vec2 p = wpos.xz;
    float row = floor(p.y / 0.62);
    float w = mix(0.7, 1.2, hash(vec2(row, 3.1)));           // 每一排石板宽度不同
    float x = p.x / w + hash(vec2(row, 9.7)) * 3.0;
    vec2 cell = vec2(floor(x), row);
    vec2 f = vec2(fract(x) * w, fract(p.y / 0.62) * 0.62);
    float edge = min(min(f.x, w - f.x), min(f.y, 0.62 - f.y));
    float line = 1.0 - smoothstep(0.012, 0.03, edge + (vnoise(p * 30.0) - 0.5) * 0.01);
    vec3 c = stone * (0.92 + 0.12 * hash(cell));                 // 每块石板颜色略不同
    c *= 0.93 + 0.1 * vnoise(p * 6.0) + 0.05 * hash(floor(p * 90.0));   // 石头表面的细小颗粒
    c = mix(c, grout, line);
    ALBEDO = c;
    ROUGHNESS = mix(0.75, 0.95, line);
}

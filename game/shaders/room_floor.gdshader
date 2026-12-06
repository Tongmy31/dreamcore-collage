shader_type spatial;
// 绿色短绒地毯
uniform vec3 base : source_color = vec3(0.30, 0.44, 0.13);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
    float n = hash(floor(wpos.xz * 160.0)) * 0.25 + hash(floor(wpos.xz * 9.0)) * 0.12;
    ALBEDO = base * (0.82 + n);
    ROUGHNESS = 1.0;
}

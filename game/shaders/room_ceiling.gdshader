shader_type spatial;
// 白色方格吊顶
uniform vec3 tile : source_color = vec3(0.86, 0.86, 0.82);
uniform vec3 grout : source_color = vec3(0.35, 0.36, 0.36);
uniform float size = 0.45;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec2 g = abs(fract(wpos.xz / size) - 0.5);
    float line = step(0.47, max(g.x, g.y));
    ALBEDO = mix(tile, grout, line);
    ROUGHNESS = 0.6;
}

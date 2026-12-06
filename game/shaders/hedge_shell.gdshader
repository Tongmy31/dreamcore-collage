shader_type spatial;
render_mode cull_disabled;
// 树篱表面一层很薄的细碎叶子，让轮廓柔和、不生硬
uniform float layer = 0.0;
uniform float thickness = 0.07;
uniform vec3 dark : source_color = vec3(0.12, 0.23, 0.08);
uniform vec3 light : source_color = vec3(0.34, 0.50, 0.20);
varying vec3 wpos;
void vertex() { VERTEX += NORMAL * layer * thickness; wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
    vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void fragment() {
    float n = vnoise(wpos * 55.0) * 0.7 + vnoise(wpos * 12.0) * 0.3;
    if (n < 0.35 + layer * 0.45) discard;
    vec3 c = mix(dark, light, layer * 0.6 + (n - 0.5) * 0.4);
    c *= mix(0.55, 1.0, clamp(wpos.y / 2.2, 0.0, 1.0));
    ALBEDO = c;
    ROUGHNESS = 0.95;
    SPECULAR = 0.08;
}

shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_disabled, shadows_disabled;

// 云外面的几层半透明"绒毛"：越往外越稀、越透明，轮廓就变得毛茸茸、软乎乎
uniform float layer = 0.5;          // 0 = 贴着表面，1 = 最外层
uniform float thickness = 0.5;     // 绒毛总厚度（米）
uniform vec3 base_color : source_color = vec3(0.82, 0.81, 0.81);
uniform vec3 shade_color : source_color = vec3(0.58, 0.57, 0.70);

varying vec3 wpos;

float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise3(vec3 p) {
    vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x), mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x), mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
    VERTEX += NORMAL * thickness * layer;
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    // 细密的绒毛：高频噪声，一根根短纤维的感觉
    float n = noise3(wpos * 5.0) * 0.45 + noise3(wpos * 14.0) * 0.35 + noise3(wpos * 30.0) * 0.2;
    float a = smoothstep(layer * 0.7, layer * 0.7 + 0.25, n) * (1.0 - layer * 0.85) * 0.8;
    // 侧面（轮廓）更透明一点，边缘自然地化开
    float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
    a *= mix(0.35, 1.0, facing);
    ALBEDO = base_color;
    ALPHA = a;
    ROUGHNESS = 1.0;
    EMISSION = base_color * 0.02;
}

void light() {
    float w = clamp((dot(NORMAL, LIGHT) + 0.9) / 1.9, 0.0, 1.0);
    DIFFUSE_LIGHT += mix(shade_color, vec3(1.0), w) * mix(0.3, 0.95, w) * ATTENUATION * LIGHT_COLOR / PI;
}

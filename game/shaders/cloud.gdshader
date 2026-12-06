shader_type spatial;
render_mode specular_disabled;

// 棉花糖一样的云：表面有细细的绒毛起伏，光线柔和地包过去；阴影带一点淡淡的粉紫
uniform vec3 base_color : source_color = vec3(0.80, 0.79, 0.79);
uniform vec3 shade_color : source_color = vec3(0.56, 0.55, 0.68);
uniform float wrap = 0.8;
uniform float fuzz = 0.35;          // 表面绒毛起伏的强度

varying vec3 wpos;

float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise3(vec3 p) {
    vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x), mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x), mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm3(vec3 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise3(p); p *= 2.1; a *= 0.5; } return v; }

void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    // 用噪声的梯度轻轻扰动法线，表面就像一团团纤维，不再光滑僵硬
    vec3 p = wpos * 2.2;
    float e = 0.15;
    float n0 = fbm3(p);
    vec3 g = vec3(fbm3(p + vec3(e, 0, 0)) - n0, fbm3(p + vec3(0, e, 0)) - n0, fbm3(p + vec3(0, 0, e)) - n0) / e;
    vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz - g * fuzz * 0.25);
    NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
    float soft = fbm3(wpos * 0.6);
    ALBEDO = base_color * (0.93 + soft * 0.1);
    ROUGHNESS = 1.0;
    float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
    EMISSION = base_color * (0.015 + rim * 0.06);
}

void light() {
    float ndl = dot(NORMAL, LIGHT);
    float w = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
    w = smoothstep(0.0, 1.0, w);
    vec3 tint = mix(shade_color, vec3(1.0), w);
    DIFFUSE_LIGHT += tint * mix(0.25, 0.95, w) * ATTENUATION * LIGHT_COLOR / PI;
}

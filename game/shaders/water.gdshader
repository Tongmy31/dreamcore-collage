shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 平静的青绿色水面：颜色更饱和，反光减弱，加上波光条纹，让水面在远处也看得清
uniform vec3 deep_color : source_color = vec3(0.16, 0.26, 0.62);
uniform vec3 shallow_color : source_color = vec3(0.32, 0.46, 0.80);
uniform vec3 sky_tint : source_color = vec3(0.82, 0.70, 0.92);
uniform float fresnel_amount = 0.38;
uniform float ripple_scale = 0.6;
uniform float ripple_strength = 0.16;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
    vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
    vec2 p = wpos.xz * ripple_scale;
    float t = TIME * 0.25;
    float n1 = vnoise(p + vec2(t, t * 0.6));
    float n2 = vnoise(p * 1.7 - vec2(t * 0.8, t));
    float n3 = vnoise(wpos.xz * 0.05 + vec2(t * 0.05, 0.0));
    vec3 nw = normalize(vec3((n1 - 0.5) * ripple_strength, 1.0, (n2 - 0.5) * ripple_strength));
    NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

    // 波光：细长的亮条纹
    float glint = smoothstep(0.78, 0.95, vnoise(vec2(p.x * 0.6, p.y * 2.2) + vec2(t * 1.5, 0.0)));

    float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
    vec3 base = mix(deep_color, shallow_color, n3);
    vec3 col = mix(base, sky_tint, fres * fresnel_amount);
    col += vec3(1.0, 0.92, 0.95) * glint * 0.18;
    ALBEDO = col;
    METALLIC = 0.0;
    ROUGHNESS = 0.18;
    SPECULAR = 0.35;
}

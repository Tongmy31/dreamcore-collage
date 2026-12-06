shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;

// 从水下往上看到的水面：亮亮的、一闪一闪的波纹
uniform vec3 deep : source_color = vec3(0.10, 0.42, 0.50);
uniform vec3 bright : source_color = vec3(0.70, 0.95, 0.95);

varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec2 p = wpos.xz * 0.06;
    float w = vnoise(p + TIME * 0.05) * 0.5 + vnoise(p * 2.3 - TIME * 0.08) * 0.35 + vnoise(p * 5.0 + TIME * 0.12) * 0.15;
    float sparkle = smoothstep(0.62, 0.8, w);
    ALBEDO = mix(deep, bright, sparkle * 0.9 + w * 0.25);
    ALPHA = 0.85;
}

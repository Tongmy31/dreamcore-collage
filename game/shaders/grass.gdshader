shader_type spatial;
render_mode cull_disabled, specular_disabled;

// 厚草坪：根部深、尖端亮，随风摆动
uniform vec3 base_color : source_color = vec3(0.16, 0.28, 0.06);
uniform vec3 tip_color : source_color = vec3(0.52, 0.70, 0.20);
uniform vec3 tip_color_2 : source_color = vec3(0.70, 0.76, 0.30);
uniform float wind_strength = 0.10;
uniform vec3 clear_center = vec3(0.0);   // 这个圆里不长草（比如摩天轮周围）
uniform float clear_radius = 0.0;
uniform vec3 keep_center = vec3(0.0);    // 只在这个圆里长草（圆形浮岛）
uniform float keep_radius = 0.0;
uniform float fade_far = 0.0;          // >0：离镜头越远草越矮，到这个距离完全贴地（远处不会有一块块的草边）

varying float blade_h;
varying vec3 world_pos;

void vertex() {
    blade_h = UV.y;
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    if (fade_far > 0.0) {
        float cd = distance(root, INV_VIEW_MATRIX[3].xyz);
        VERTEX.y *= 1.0 - smoothstep(fade_far * 0.55, fade_far, cd);
    }
    if (clear_radius > 0.0 && distance(root.xz, clear_center.xz) < clear_radius) {
        VERTEX = vec3(0.0);
    }
    if (keep_radius > 0.0 && distance(root.xz, keep_center.xz) > keep_radius) {
        VERTEX = vec3(0.0);
    }
    float w = sin(TIME * 1.6 + world_pos.x * 0.35 + world_pos.z * 0.25)
            + 0.5 * sin(TIME * 2.9 + world_pos.x * 0.9 - world_pos.z * 0.4);
    VERTEX.x += w * wind_strength * blade_h * blade_h;
    VERTEX.z += w * wind_strength * 0.5 * blade_h * blade_h;
    NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
    float patch = fract(sin(dot(floor(world_pos.xz * 0.6), vec2(12.9898, 78.233))) * 43758.5453);
    vec3 tip = mix(tip_color, tip_color_2, patch * 0.7);
    vec3 c = mix(base_color, tip, smoothstep(0.0, 1.0, blade_h));
    c *= mix(0.6, 1.05, blade_h);
    ALBEDO = c;
    ROUGHNESS = 0.85;
}

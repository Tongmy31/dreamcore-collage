shader_type spatial;
render_mode cull_disabled;

// 风格化草：和地面用同一张斑块颜色图（草和地连成一片），法线统一朝上，两级硬光 + 彩色阴影 + 草尖暖色亮边
uniform vec3 base_color : source_color = vec3(0.16, 0.28, 0.06);
uniform vec3 tip_color : source_color = vec3(0.52, 0.70, 0.20);
uniform vec3 tip_color_2 : source_color = vec3(0.70, 0.76, 0.30);
uniform float wind_strength = 0.10;
uniform vec3 color_a : source_color = vec3(0.30, 0.55, 0.22);
uniform vec3 color_b : source_color = vec3(0.46, 0.70, 0.30);
uniform sampler2D blotch : repeat_enable, filter_linear;
uniform float blotch_scale = 0.033;
uniform vec3 shadow_tint : source_color = vec3(0.40, 0.42, 0.80);
uniform float sun_k = 0.62;
uniform float band_soft = 0.05;
uniform vec3 rim_color : source_color = vec3(1.0, 0.66, 0.36);
uniform float rim_amount = 0.9;
uniform float root_dark = 0.22;              // 草根稍微暗一点，多一点层次
uniform vec3 clear_center = vec3(0.0);   // 这个圆里不长草（比如摩天轮周围）
uniform float clear_radius = 0.0;
uniform vec3 keep_center = vec3(0.0);    // 只在这个圆里长草（圆形浮岛）
uniform float keep_radius = 0.0;
uniform bool wall = false;             // 长在竖直崖壁上的草：颜色按崖壁平面（xy）取，不按地面（xz）
uniform float tint_var = 0.0;          // >0：每一簇草明暗随机不一样（远看是细细的草质感，而不是一整片同色）
uniform float fade_far = 0.0;          // >0：离镜头越远草越矮，到这个距离完全贴地（远处不会有一块块的草边）

varying float blade_h;
varying vec3 world_pos;
varying vec3 root_pos;

void vertex() {
    blade_h = UV.y;
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    root_pos = root;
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
    // 取草根所在位置的地面颜色：整簇草和它脚下的地面一个颜色
    float n = texture(blotch, (wall ? root_pos.xy : root_pos.xz) * blotch_scale).r;
    vec3 c = mix(color_a, color_b, n);
    if (tint_var > 0.0) {
        float h = fract(sin(dot(root_pos, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
        c *= 1.0 - tint_var * 0.5 + tint_var * h;
    }
    c *= mix(1.0 - root_dark, 1.0, smoothstep(0.0, 0.7, blade_h));
    ALBEDO = c;
    NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;   // 正反面都朝上，和地面一样受光
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}

void light() {
    float ndl = dot(NORMAL, LIGHT);
    float lit = smoothstep(0.0, band_soft, ndl) * smoothstep(0.30, 0.30 + band_soft * 6.0, ATTENUATION);
    vec3 lc = LIGHT_COLOR / PI * sun_k;
    DIFFUSE_LIGHT += lc * mix(shadow_tint, vec3(1.0), lit);
    // 草尖逆光时的暖色亮边（只在亮处）
    float back = clamp(dot(-VIEW, LIGHT), 0.0, 1.0);
    DIFFUSE_LIGHT += lc * rim_color * rim_amount * pow(blade_h, 3.0) * (0.35 + 0.65 * back) * lit;
}

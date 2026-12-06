shader_type spatial;
render_mode cull_disabled, specular_disabled;

// 五瓣小花，始终朝向镜头；颜色来自每个实例
uniform float petals = 5.0;
uniform vec3 center_color : source_color = vec3(1.0, 0.86, 0.45);

varying vec4 inst_col;

void vertex() {
    inst_col = COLOR;
    MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
    MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
        vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
        vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
        vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
        vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float r = length(p);
    float a = atan(p.y, p.x);
    float edge = 0.5 + 0.45 * abs(cos(a * petals * 0.5));
    if (r > edge) { discard; }
    vec3 c = mix(inst_col.rgb * 1.08, inst_col.rgb * 0.78, r / edge);
    if (r < 0.18) { c = center_color; }
    ALBEDO = c;
    NORMAL = vec3(0.0, 0.0, 1.0);
    ROUGHNESS = 0.9;
}

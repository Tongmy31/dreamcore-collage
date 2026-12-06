shader_type spatial;
render_mode cull_disabled;

// 座头鲸游动：身体像波浪一样上下起伏，越往尾巴摆得越大（模型没有骨骼，用顶点偏移做）
uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D normal_tex : hint_normal;
uniform bool has_normal = false;
uniform float roughness = 0.6;
uniform mat4 whale_inv;            // 世界坐标 → 鲸鱼自己的坐标（头朝 +Z，长 30）
uniform mat4 whale_xf;             // 鲸鱼自己的坐标 → 世界坐标
uniform float amp = 2.6;           // 尾巴上下摆动的幅度（鲸鱼自己的单位）
uniform float speed = 1.8;
uniform float wave_len = 0.16;

void vertex() {
    vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    vec3 lp = (whale_inv * vec4(wp, 1.0)).xyz;
    // s：0 = 头，1 = 尾巴尖。头先动（幅度小），动作沿着身体往后传，越往后越晚、越大，最后甩到尾巴
    float sp = clamp((15.0 - lp.z) / 30.0, 0.0, 1.0);
    float A = mix(0.16, 1.0, pow(sp, 2.2));
    float ph = TIME * speed - sp * 4.4;
    float dy = sin(ph) * amp * A;
    // 胸鳍：比身体稍微晚一点地上下扇动
    float side = clamp((abs(lp.x) - 2.5) / 4.0, 0.0, 1.0) * step(0.0, lp.z);
    dy += sin(TIME * speed - 1.4) * 1.2 * side;
    vec3 off_world = (whale_xf * vec4(0.0, dy, 0.0, 0.0)).xyz;
    VERTEX += (inverse(MODEL_MATRIX) * vec4(off_world, 0.0)).xyz;
}

void fragment() {
    vec4 t = texture(albedo_tex, UV);
    ALBEDO = albedo.rgb * t.rgb;
    if (has_normal) {
        NORMAL_MAP = texture(normal_tex, UV).rgb;
    }
    ROUGHNESS = roughness;
}

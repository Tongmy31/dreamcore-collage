shader_type spatial;

// 风格化（3渲2）材质：
//   颜色：两种颜色之间用一张大块斑驳的灰度图过渡（按世界坐标取，所以相邻物体颜色是连着的）
//   光照：只有"亮 / 暗"两级，硬边；暗部不是变黑，而是乘上一个偏蓝紫的阴影色
//   轮廓光：背光的边缘打一圈暖色亮边
uniform vec3 color_a : source_color = vec3(0.30, 0.55, 0.22);
uniform vec3 color_b : source_color = vec3(0.46, 0.70, 0.30);
uniform sampler2D blotch : repeat_enable, filter_linear;
uniform float blotch_scale = 0.033;          // 1 / 斑块贴图铺满多少米
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform vec3 shadow_tint : source_color = vec3(0.40, 0.42, 0.80);
uniform float sun_k = 0.62;                  // 亮面整体亮度
uniform float band_soft = 0.05;              // 明暗交界的软硬
uniform float mid_at = 0.45;                 // 受光角度小于这个就变成中间那一级
uniform float mid_level = 0.80;              // 中间那一级的亮度
uniform vec3 rim_color : source_color = vec3(1.0, 0.66, 0.36);
uniform float rim_amount = 0.35;
uniform float shadow_keep = 0.0;             // 0 = 阴影完全用阴影色；越大越保留物体自己的颜色（粉色的门不会被染成蓝色）
uniform float wood = 0.0;                    // 1 = 木门的质感：竖向木纹 + 一条条木板的缝
uniform float plank_width = 0.125;
uniform float moss_depth = 0.0;             // >0：岛边缘的草往下长到石头上（越往下越稀，一条条垂下来）
uniform float moss_top = 0.0;               // 石头最顶上的高度（世界坐标）
uniform vec3 moss_a : source_color = vec3(0.29, 0.46, 0.26);
uniform vec3 moss_b : source_color = vec3(0.42, 0.53, 0.28);
uniform float vcol_shade = 0.0;             // 1 = 用模型顶点色里画好的明暗（门的线脚、凹槽不管光从哪来都看得出）            // 木板宽度（米）

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 opos;
varying vec3 vcol;

float hsh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hsh(i), hsh(i + vec2(1.0, 0.0)), f.x), mix(hsh(i + vec2(0.0, 1.0)), hsh(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
    opos = VERTEX;
    vcol = COLOR.rgb;
}

void fragment() {
    // 地面看 xz，墙面看 xy / zy，按朝向混合
    vec3 an = abs(wnrm);
    float n = texture(blotch, wpos.xz * blotch_scale).r * an.y
            + texture(blotch, wpos.xy * blotch_scale + 0.37).r * an.z
            + texture(blotch, wpos.zy * blotch_scale + 0.71).r * an.x;
    n /= max(an.x + an.y + an.z, 0.001);
    vec3 base = mix(color_a, color_b, n);
    if (wood > 0.0) {
        // 旧木门：顶点色标出每块木料的方向（R=0 横档→横纹，G=0 嵌板→一条条木板缝）
        bool horiz = vcol.r < 0.5;
        float along = horiz ? opos.x : opos.y;
        float across = (horiz ? opos.y : opos.x) + opos.z * 0.5;
        // 木纹：沿木料方向拉长的噪声，压成三级色阶（卡通风格，不要写实的过渡）
        float g = vn(vec2(across * 26.0, along * 1.3)) * 0.6 + vn(vec2(across * 75.0, along * 3.5)) * 0.4;
        g = floor(g * 3.0) / 3.0;
        base *= 1.0 - wood * 0.15 * g;
        // 嵌板上一条条竖着的木板缝
        if (vcol.g < 0.5) {
            float k = abs(fract(opos.x / plank_width) - 0.5);
            base *= 1.0 - wood * 0.22 * step(0.46, k);
        }
        // 旧漆：大块的掉漆发白 + 门下半截脏一点
        float wear = texture(blotch, opos.xy * 0.9 + 0.3).r;
        base = mix(base, base * 1.08 + 0.03, wood * step(0.9, wear) * 0.8);
        base *= 1.0 - wood * 0.10 * (1.0 - smoothstep(0.15, 0.6, opos.y));
    }
    if (moss_depth > 0.0) {
        float below = moss_top - wpos.y;
        float n1 = vn(vec2((wpos.x + wpos.z) * 0.9, 0.5));
        float n2 = vn(vec2((wpos.x - wpos.z) * 2.6, 3.1));
        float reach = moss_depth * (0.2 + 0.8 * (n1 * 0.65 + n2 * 0.35));
        float m = 1.0 - step(reach, below);              // 草盖住的地方（边缘参差不齐，像一条条垂下来）
        float inner = 1.0 - step(reach * 0.5, below);    // 靠上的一半颜色亮一点，往下暗一点
        float bn = texture(blotch, wpos.xz * blotch_scale).r;
        vec3 gc = mix(moss_a, moss_b, bn);
        base = mix(base, gc, m);
    }
    base *= mix(1.0, vcol.g, vcol_shade);
    if (use_tex) {
        base *= texture(albedo_tex, UV).rgb;
    }
    ALBEDO = base;
    ROUGHNESS = 1.0;
    METALLIC = 0.0;
    SPECULAR = 0.0;
}

void light() {
    float ndl = dot(NORMAL, LIGHT);
    float lit = smoothstep(0.0, band_soft, ndl) * smoothstep(0.30, 0.30 + band_soft * 6.0, ATTENUATION);
    vec3 lc = LIGHT_COLOR / PI * sun_k;
    vec3 sh = mix(shadow_tint, vec3(0.62), shadow_keep);
    // 背光处也分一点层次：朝上的面亮一点、朝下的面暗一点（像天空从上面照下来的光）
    float up = wnrm.y;
    sh *= 0.9 + 0.12 * step(0.3, up) - 0.08 * step(0.3, -up);
    // 三级：正对光 = 最亮，斜着受光 = 稍暗一级，背光 / 影子里 = 阴影色（门上的线脚、斜面靠这一级显出来）
    float hi = smoothstep(mid_at, mid_at + band_soft, ndl);
    vec3 litc = mix(vec3(mid_level), vec3(1.0), hi);
    DIFFUSE_LIGHT += lc * mix(sh, litc, lit);
    float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
    DIFFUSE_LIGHT += lc * rim_color * rim * rim_amount * lit;
}

shader_type sky;

// 复古胶片感的天空：钴蓝色天顶 → 浅蓝 → 地平线淡紫粉；大朵粉色积云（暗面偏淡紫）
uniform vec3 top_color : source_color = vec3(0.17, 0.27, 0.74);
uniform vec3 mid_color : source_color = vec3(0.38, 0.50, 0.90);
uniform vec3 horizon_color : source_color = vec3(0.80, 0.68, 0.90);
uniform vec3 bottom_color : source_color = vec3(0.62, 0.60, 0.86);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.84, 0.90);
uniform vec3 cloud_pink : source_color = vec3(0.95, 0.58, 0.78);
uniform vec3 cloud_shadow : source_color = vec3(0.60, 0.54, 0.86);
uniform float cloud_cover = 0.50;
uniform float cloud_scale = 0.38;
uniform float cloud_amount = 1.0;      // 0 = 没有云，纯色渐变天空
// 白天的大月亮（风格化：明暗只有两级，月海是几块分了级的色块，背光的一半淡淡地融进蓝天）
uniform float moon_amount = 0.0;
uniform vec3 moon_dir = vec3(0.0, 0.5, -0.86);
uniform float moon_size = 0.11;                 // 月亮的角半径（弧度），越大越大
uniform vec3 moon_light : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 moon_mare : source_color = vec3(0.62, 0.72, 0.95);
uniform vec3 moon_sun = vec3(0.80, 0.20, 0.56);  // 照亮月亮的方向（月亮自己的坐标：右、上、朝向我们）

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 6; i++) { v += a * vnoise(p); p = p * 2.02 + vec2(1.7, 9.2); a *= 0.5; }
    return v;
}

void sky() {
    vec3 d = EYEDIR;
    float h = d.y;
    vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, h));
    col = mix(col, top_color, smoothstep(0.18, 0.75, h));
    col = mix(col, bottom_color, smoothstep(0.0, -0.25, h));

    if (h > 0.0) {
        vec2 uv = d.xz / (h + 0.18) * cloud_scale;
        float c = fbm(uv);
        // 积云：边缘清楚、成团
        float shape = smoothstep(cloud_cover, cloud_cover + 0.12, c) * smoothstep(0.02, 0.14, h);
        // 朝向太阳的一侧更亮，背光一侧偏淡紫
        vec2 sun_dir = normalize(LIGHT0_DIRECTION.xz + vec2(0.0001));
        float lit = clamp((c - fbm(uv + sun_dir * 0.06)) * 6.0 + 0.5, 0.0, 1.0);
        float dense = smoothstep(cloud_cover, cloud_cover + 0.35, c);
        vec3 cc = mix(cloud_shadow, cloud_pink, lit);
        cc = mix(cc, cloud_light, lit * (1.0 - dense) * 0.8);
        col = mix(col, cc, shape * 0.95 * cloud_amount);
    }
    if (moon_amount > 0.0) {
        vec3 md = normalize(moon_dir);
        vec3 right = normalize(cross(md, vec3(0.0, 1.0, 0.0)));
        vec3 upv = cross(right, md);
        vec2 p = vec2(dot(d, right), dot(d, upv)) / sin(moon_size);
        float r = length(p);
        if (dot(d, md) > 0.0 && r < 1.03) {
            float z = sqrt(max(1.0 - r * r, 0.0));
            float shade = dot(vec3(p.x, p.y, z), normalize(moon_sun));
            float lit = smoothstep(0.0, 0.06, shade);                       // 两级：亮面 / 暗面
            float m = fbm(p * 1.6 + vec2(3.1, 7.4));
            float mare = smoothstep(0.50, 0.53, m) * 0.6 + smoothstep(0.60, 0.63, m) * 0.4;   // 分了级的月海
            float crater = step(0.80, vnoise(p * 9.0 + 1.3)) * 0.35;        // 零星的环形山亮点
            vec3 mc = mix(moon_light, moon_mare, mare);
            mc = mix(mc, moon_light, crater * (1.0 - mare));
            float edge = 1.0 - smoothstep(0.97, 1.03, r);
            float a = edge * mix(0.18, 0.95, lit) * moon_amount;            // 暗面只剩一点点，融进蓝天
            col = mix(col, mc, a);
        }
    }
    COLOR = col;
}

shader_type canvas_item;

// 开场页的滤镜：和游戏里的 film_post 一样的参数（轻柔焦、边缘色差、偏紫的暗部、暖粉色调、暗角、颗粒）
uniform float fade = 1.0;
uniform float softness = 1.0;
uniform float soft_mix = 0.18;
uniform float aberration = 1.0;
uniform vec3 lift = vec3(0.02, 0.012, 0.03);
uniform vec3 tint = vec3(1.03, 0.98, 0.99);
uniform float saturation = 1.1;
uniform float contrast = 1.05;
uniform float vignette = 0.26;
uniform float grain_amount = 0.04;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
    vec2 uv = UV;
    vec2 px = TEXTURE_PIXEL_SIZE;
    vec2 dir = uv - 0.5;
    vec3 c;
    c.r = texture(TEXTURE, uv + dir * px * aberration * 6.0).r;
    c.g = texture(TEXTURE, uv).g;
    c.b = texture(TEXTURE, uv - dir * px * aberration * 6.0).b;
    vec3 blur = texture(TEXTURE, uv + vec2(px.x, 0.0) * softness).rgb
              + texture(TEXTURE, uv - vec2(px.x, 0.0) * softness).rgb
              + texture(TEXTURE, uv + vec2(0.0, px.y) * softness).rgb
              + texture(TEXTURE, uv - vec2(0.0, px.y) * softness).rgb;
    c = mix(c, blur * 0.25, soft_mix);
    float l = dot(c, vec3(0.299, 0.587, 0.114));
    c = mix(vec3(l), c, saturation);
    c = (c - 0.5) * contrast + 0.5;
    c *= tint;
    c = lift + c * (1.0 - lift);
    float v = smoothstep(0.9, 0.25, length(dir * vec2(1.0, 0.8)));
    c *= mix(1.0 - vignette, 1.0, v);
    c += (hash(floor(uv / px) + fract(TIME * 7.13) * 91.7) - 0.5) * grain_amount;
    COLOR = vec4(clamp(c, 0.0, 1.0) * fade, 1.0);
}

#version 440
// The "Liquid glass" demo's refraction, on the real wallpaper: inside a rounded box the backdrop
// is bent by a 36px bevel lens with chromatic offset, lifted slightly, and lit by a rim from
// the top-left (plus a weaker counter-reflection). Outside the box: transparent.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;   // this tile, px
    vec2 origin;     // tile's top-left in backdrop px
    vec2 backSize;   // backdrop size, px
    float radius;
    float bevel;
    float lift;      // 0..1 hover glow
};
layout(binding = 1) uniform sampler2D back;

float sdb(vec2 p, vec2 h, float r) { vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
vec3 bg(vec2 px) { return texture(back, clamp(px / backSize, vec2(0.001), vec2(0.999))).rgb; }

void main()
{
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 h = itemSize * 0.5;
    vec2 rel = p - h;
    float r = min(radius, min(h.x, h.y));
    float d = sdb(rel, h, r);
    if (d > 1.0) { fragColor = vec4(0.0); return; }
    float a = smoothstep(1.0, -1.0, d);
    vec2 e = vec2(1.0, 0.0);
    vec2 n = normalize(vec2(sdb(rel + e.xy, h, r) - sdb(rel - e.xy, h, r), sdb(rel + e.yx, h, r) - sdb(rel - e.yx, h, r)) + 1e-5);
    vec2 L = normalize(vec2(-0.6, -0.8));
    float bv = min(bevel, min(h.x, h.y));
    float k = 1.0 - clamp(-d / bv, 0.0, 1.0);
    float off = (1.0 - sqrt(1.0 - k * k)) * bv * 1.9;
    vec2 q = origin + p;
    vec3 g = vec3(bg(q - n * off).r, bg(q - n * off * 1.06).g, bg(q - n * off * 1.12).b);
    g = g * 0.96 + 0.035 + lift * 0.05;
    float edge = exp(min(d, 0.0) / 2.2);
    float sp = pow(max(dot(n, L), 0.0), 2.0);
    float sp2 = pow(max(dot(n, -L), 0.0), 2.0);
    g += edge * (0.3 + 0.9 * sp + 0.35 * sp2) * (0.8 + 0.4 * lift);
    g += pow(k, 4.0) * (0.05 + 0.16 * sp + 0.08 * sp2);
    fragColor = vec4(g, 1.0) * a * qt_Opacity;
}

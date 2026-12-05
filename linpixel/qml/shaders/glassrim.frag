#version 440
// Liquid-glass lighting over the island, after the "Liquid glass" WebGL demo: a thin rim lit
// from the top-left (plus a weaker counter-reflection on the opposite side), a soft bevel glow
// just inside the edge and a faint lens shade for depth. Only light and shade: the backdrop
// itself is refracted by KWin (blur/glass effect), which an app cannot sample.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float radius;
    float flatTop;   // 1: notch shape, the top edge runs into the screen edge (no rim there)
    float strength;  // overall intensity
    float bevel;     // bevel width in px
};

float sdb(vec2 p, vec2 h, float r)
{
    vec2 q = abs(p) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main()
{
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 h = itemSize * 0.5;
    vec2 c = h;
    if (flatTop > 0.5) {            // extend the box above the item: no top rim
        h.y += radius;
        c.y -= radius;
    }
    float r = min(radius, min(h.x, h.y));
    vec2 rel = p - c;
    float d = sdb(rel, h, r);       // < 0 inside
    if (d > 1.0) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 e = vec2(1.0, 0.0);
    vec2 n = normalize(vec2(sdb(rel + e.xy, h, r) - sdb(rel - e.xy, h, r),
                            sdb(rel + e.yx, h, r) - sdb(rel - e.yx, h, r)) + 1e-5);
    vec2 L = normalize(vec2(-0.6, -0.8));             // light from the top-left
    float sp = pow(max(dot(n, L), 0.0), 2.0);
    float sp2 = pow(max(dot(n, -L), 0.0), 2.0);

    float edge = exp(min(d, 0.0) / 1.5);              // thin bright rim
    float bev = min(bevel, min(h.x, h.y));
    float k = 1.0 - clamp(-d / bev, 0.0, 1.0);        // 1 at the rim, 0 past the bevel
    float light = edge * (0.20 + 0.90 * sp + 0.35 * sp2) + pow(k, 4.0) * (0.05 + 0.18 * sp + 0.08 * sp2);
    float shade = pow(k, 2.5) * 0.16 * (1.0 - sp);    // lens edge darkens away from the light

    float aa = smoothstep(0.75, -0.75, d);
    float la = clamp(light * strength, 0.0, 1.0) * aa;
    float sa = clamp(shade * strength, 0.0, 1.0) * aa;
    // premultiplied: white light over a black shade
    fragColor = vec4(vec3(la), la + sa * (1.0 - la)) * qt_Opacity;
}

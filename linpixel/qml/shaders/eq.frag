#version 440
// Full-player equalizer: mirrored capsule bars (bass in the centre) that grow up and down from a
// glowing midline, coloured from the album art, with a soft bloom and a bright cap on each bar.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float t;
    float energy;
    vec4 c1;
    vec4 c2;
    vec4 b0; vec4 b1; vec4 b2; vec4 b3; vec4 b4; vec4 b5; vec4 b6; vec4 b7;
};

float bandAt(float i)
{
    vec4 v = i < 3.5 ? b0 : i < 7.5 ? b1 : i < 11.5 ? b2 : i < 15.5 ? b3 : i < 19.5 ? b4 : i < 23.5 ? b5 : i < 27.5 ? b6 : b7;
    float k = i - floor(i / 4.0 + 0.001) * 4.0;
    return k < 0.5 ? v.x : k < 1.5 ? v.y : k < 2.5 ? v.z : v.w;
}

float sdCapsule(vec2 p, float hh, float r)     // vertical capsule centred at 0, half length hh
{
    p.y = abs(p.y) - hh;
    return (p.y > 0.0 ? length(p) : abs(p.x)) - r;
}

void main()
{
    vec2 px = qt_TexCoord0 * itemSize;
    float W = itemSize.x, H = itemSize.y, mid = H * 0.5;
    const float N = 47.0;                               // odd: one bar sits on the centre
    float cw = W / N;
    float ci = clamp(floor(px.x / cw), 0.0, N - 1.0);
    vec3 col = vec3(0.0);
    float a = 0.0;
    // the bar under the pixel and its neighbours (for the glow)
    for (int oi = 0; oi < 3; ++oi) {
        float o = float(oi) - 1.0;
        float i = ci + o;
        if (i < 0.0 || i > N - 1.0) continue;
        float c = (N - 1.0) * 0.5;
        float f = abs(i - c) / c;                       // 0 centre .. 1 edge
        float v = bandAt(floor(f * 31.0 + 0.5));
        float edge = smoothstep(1.0, 0.75, f);          // the outer bars stay a little calmer
        float r = cw * 0.30;
        float hh = max(0.0, (0.04 + 0.92 * v * (0.55 + 0.45 * edge)) * (mid - r) - r * 0.2);
        vec2 p = vec2(px.x - (i + 0.5) * cw, px.y - mid);
        float d = sdCapsule(p, hh, r);
        float body = smoothstep(0.8, -0.8, d);
        float glow = exp(-max(d, 0.0) / (3.0 + 5.0 * energy)) * 0.28;
        float tip = clamp(abs(p.y) / max(hh + r, 1.0), 0.0, 1.0);         // 0 at the midline, 1 at the cap
        vec3 cb = mix(c1.rgb, c2.rgb, pow(tip, 1.3));
        cb = mix(cb, vec3(1.0), smoothstep(0.82, 1.0, tip) * 0.55);         // bright cap
        float k = oi == 1 ? body : 0.0;
        col += cb * (k + glow);
        a += k + glow;
    }
    // midline glow
    float line = exp(-abs(px.y - mid) / 1.2) * (0.25 + 0.35 * energy);
    col += mix(c1.rgb, vec3(1.0), 0.4) * line;
    a += line;
    float fade = smoothstep(0.0, 0.05, qt_TexCoord0.x) * smoothstep(1.0, 0.95, qt_TexCoord0.x);
    a = clamp(a, 0.0, 1.0) * fade;
    col = min(col, vec3(1.3)) * fade;
    fragColor = vec4(col, a) * qt_Opacity;
}

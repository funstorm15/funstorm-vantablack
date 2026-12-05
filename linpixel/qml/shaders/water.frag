#version 440
// A tiny glass vial of water for the "now playing" indicator. The surface is a sum of travelling
// waves whose height follows `energy` (smoothed in QML); a lit meniscus line, a darker depth
// gradient, a few rising bubbles and a glass rim with a specular streak make it read as liquid.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float t;        // seconds
    float energy;   // 0..1, how agitated the water is
    float level;    // 0..1, resting water level
    vec4 tint;      // water colour
};

float sdb(vec2 p, vec2 h, float r)
{
    vec2 q = abs(p) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float hash(float n) { return fract(sin(n) * 43758.5453); }

void main()
{
    vec2 px = qt_TexCoord0 * itemSize;
    vec2 h = itemSize * 0.5;
    float r = min(h.x, h.y) * 0.9;
    float d = sdb(px - h, h - 0.5, r);              // vial outline, < 0 inside
    float inside = smoothstep(0.6, -0.6, d);
    if (inside <= 0.0) { fragColor = vec4(0.0); return; }

    float x = qt_TexCoord0.x;
    float y = qt_TexCoord0.y;                       // 0 top, 1 bottom
    float amp = 0.045 + 0.15 * energy;
    float surf = 1.0 - level
               + amp * (0.55 * sin(x * 7.0 + t * 3.1)
                      + 0.30 * sin(x * 13.0 - t * 4.7 + 1.3)
                      + 0.15 * sin(x * 23.0 + t * 7.9 + 0.7) * energy);
    float px1 = 1.0 / itemSize.y;
    float water = smoothstep(surf - px1, surf + px1, y);

    // depth: lighter just under the surface, deeper toward the bottom
    float depth = clamp((y - surf) / max(1.0 - surf, 0.05), 0.0, 1.0);
    vec3 col = mix(tint.rgb * 1.12 + 0.05, tint.rgb * 0.50, depth);
    // caustic shimmer
    col += 0.10 * energy * pow(max(sin(x * 18.0 + y * 9.0 + t * 5.0), 0.0), 6.0);
    // rising bubbles
    float bub = 0.0;
    for (int i = 0; i < 4; ++i) {
        float fi = float(i);
        float bx = 0.18 + 0.64 * hash(fi * 7.1);
        float sp = 0.25 + 0.35 * hash(fi * 3.7);
        float by = 1.0 - fract(t * sp * (0.4 + energy) + hash(fi * 1.9));
        vec2 bp = (vec2(x, y) - vec2(bx, by)) * itemSize;
        float br = 0.9 + 0.6 * hash(fi * 5.3);
        bub += smoothstep(br, br - 0.6, length(bp)) * step(surf + 0.06, by);
    }
    col = mix(col, vec3(1.0), 0.45 * bub);
    // meniscus: bright line where water meets air
    float men = exp(-abs(y - surf) * itemSize.y / 0.9);
    vec3 waterCol = col + men * 0.55;
    float waterA = max(water, men * 0.9) * tint.a;

    // empty part of the vial: faint glass
    vec3 glass = vec3(1.0);
    float glassA = 0.06;
    // glass rim + specular streak on the left
    float rim = exp(-abs(d) / 0.7) * 0.55;
    float streak = smoothstep(0.30, 0.0, abs(qt_TexCoord0.x - 0.22)) * smoothstep(0.15, 0.55, y) * smoothstep(0.95, 0.6, y) * 0.22;

    vec4 base = vec4(glass * glassA, glassA);                       // premultiplied
    base = vec4(waterCol * waterA, waterA) + base * (1.0 - waterA);
    float la = clamp(rim + streak, 0.0, 1.0);
    base = vec4(vec3(la), la) + base * (1.0 - la);
    fragColor = base * inside * qt_Opacity;
}

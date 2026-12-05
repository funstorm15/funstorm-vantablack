#version 440
// Soft shadow under the glass island, outside it only (the profile of the liquid-glass demo:
// a rounded box offset downward, fading out over `spread` pixels).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 box;        // island x, y, width, height in item pixels
    float radius;
    float offsetY;
    float spread;
    float strength;
};

float sdBox(vec2 p, vec2 h, float r)
{
    vec2 q = abs(p) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main()
{
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 h = box.zw * 0.5;
    vec2 c = box.xy + h;
    float r = min(radius, min(h.x, h.y));
    float d = max(sdBox(p - c - vec2(0.0, offsetY), h, r), 0.0);
    float a = (1.0 - smoothstep(0.0, spread, d)) * strength;
    a *= smoothstep(-0.5, 0.5, sdBox(p - c, h, r));   // nothing under the glass itself
    fragColor = vec4(0.0, 0.0, 0.0, a) * qt_Opacity;
}

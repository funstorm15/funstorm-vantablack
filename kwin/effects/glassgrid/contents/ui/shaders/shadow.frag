#version 440
// Soft drop shadow under a rounded box (the demo's: 16px down, 60px soft, 28%).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 box;        // x, y, w, h of the casting box inside this item
    float radius;
    float offsetY;
    float spread;
    float strength;
};
float sdb(vec2 p, vec2 h, float r) { vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main()
{
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 h = box.zw * 0.5;
    vec2 c = box.xy + h + vec2(0.0, offsetY);
    float d = sdb(p - c, h, min(radius, min(h.x, h.y)));
    float s = (1.0 - smoothstep(0.0, spread, max(d, 0.0))) * strength;
    fragColor = vec4(0.0, 0.0, 0.0, s) * qt_Opacity;
}

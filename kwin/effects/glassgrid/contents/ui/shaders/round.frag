#version 440
// Clips a layer to a rounded rectangle (antialiased).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float radius;
};
layout(binding = 1) uniform sampler2D source;
float sdb(vec2 p, vec2 h, float r) { vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main()
{
    vec2 p = qt_TexCoord0 * itemSize;
    vec2 h = itemSize * 0.5;
    float a = smoothstep(0.75, -0.75, sdb(p - h, h, min(radius, min(h.x, h.y))));
    fragColor = texture(source, qt_TexCoord0) * a * qt_Opacity;
}

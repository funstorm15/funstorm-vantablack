#version 440
// Fades a layer's edges to transparent: edges = (left, right, top, bottom) fade widths in
// normalized texture coordinates (0 = hard edge).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 edges;
};
layout(binding = 1) uniform sampler2D source;

void main()
{
    vec2 t = qt_TexCoord0;
    float a = 1.0;
    if (edges.x > 0.0) a *= smoothstep(0.0, edges.x, t.x);
    if (edges.y > 0.0) a *= smoothstep(0.0, edges.y, 1.0 - t.x);
    if (edges.z > 0.0) a *= smoothstep(0.0, edges.z, t.y);
    if (edges.w > 0.0) a *= smoothstep(0.0, edges.w, 1.0 - t.y);
    fragColor = texture(source, t) * a * qt_Opacity;
}

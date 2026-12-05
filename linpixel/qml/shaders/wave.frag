#version 440
// "Now playing" as a line of light: three thin strands that ripple with the live spectrum
// (bass in the middle, treble toward the ends), tapered so the line melts into the glass.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float t;
    float energy;
    vec4 c1;        // main colour (album)
    vec4 c2;        // second colour (accent)
    vec4 b0; vec4 b1; vec4 b2; vec4 b3; vec4 b4; vec4 b5; vec4 b6; vec4 b7;  // 32 bands
};

float bandAt(float i)
{
    vec4 v = i < 3.5 ? b0 : i < 7.5 ? b1 : i < 11.5 ? b2 : i < 15.5 ? b3 : i < 19.5 ? b4 : i < 23.5 ? b5 : i < 27.5 ? b6 : b7;
    float k = i - floor(i / 4.0 + 0.001) * 4.0;
    return k < 0.5 ? v.x : k < 1.5 ? v.y : k < 2.5 ? v.z : v.w;
}
float band(float f)            // f: 0 (bass) .. 1 (treble), smooth between bands
{
    float p = clamp(f, 0.0, 1.0) * 31.0;
    float i = floor(p);
    float a = bandAt(i), b = bandAt(min(i + 1.0, 31.0));
    return mix(a, b, smoothstep(0.0, 1.0, fract(p)));
}

void main()
{
    vec2 px = qt_TexCoord0 * itemSize;
    float x = qt_TexCoord0.x;
    float H = itemSize.y;
    float mid = H * 0.5;
    float env = pow(sin(3.14159265 * x), 1.6);                       // taper to nothing at the ends
    float f = abs(x - 0.5) * 2.0;
    float amp = (0.10 + 0.90 * band(f)) * env * H * 0.44;

    vec3 col = vec3(0.0);
    float alpha = 0.0;
    for (int k = 0; k < 3; ++k) {
        float fk = float(k);
        float freq = 2.2 + fk * 1.35;
        float speed = 2.4 + fk * 1.1;
        float y = mid + amp * (1.0 - 0.22 * fk) * sin(x * freq * 6.2831853 + t * speed * (fk > 0.5 && fk < 1.5 ? -1.0 : 1.0) + fk * 2.1);
        float d = abs(px.y - y);
        float w = 0.55 + 0.55 * energy;
        float core = smoothstep(w + 0.9, w - 0.3, d);
        float glow = exp(-d / (1.6 + 2.4 * energy)) * 0.55;
        vec3 ck = fk < 0.5 ? mix(c1.rgb, c2.rgb, x) : fk < 1.5 ? mix(c2.rgb, c1.rgb, x) : mix(vec3(1.0), c1.rgb, 0.35);
        float ik = (fk > 1.5 ? 0.55 : 0.9) * (core + glow);
        col += ck * ik;
        alpha += ik;
    }
    float fade = smoothstep(0.0, 0.06, x) * smoothstep(1.0, 0.94, x);
    alpha = clamp(alpha, 0.0, 1.0) * fade;
    col = min(col, vec3(1.4)) * fade;
    fragColor = vec4(col * (alpha > 0.0 ? 1.0 : 0.0), alpha) * qt_Opacity;
}

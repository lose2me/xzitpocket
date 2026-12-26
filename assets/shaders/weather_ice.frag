// NexioSchedule WeatherShader snow and frost masks. The operations on the
// original color are affine, so a premultiplied overlay needs no page texture.
#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform float time;
uniform float frost;
uniform float progress;
uniform float fade;
out vec4 fragColor;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noiseAt(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
               mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1)), f.x), f.y);
}

void main() {
    vec2 uv = FlutterFragCoord().xy / size;
    float v = 1.0 - uv.y;
    float weight = (1.0 - exp(-v * v)) * 0.5;
    if (frost > 0.5) {
        vec2 p = uv * 78.0 + vec2(0.006, 0.010) * time;
        float mask = noiseAt(p) * 0.60 + noiseAt(p * 2.6) * 0.40;
        float threshold = 0.6 * progress * progress * progress;
        weight *= 1.0 - smoothstep(0.0, threshold, mask);
    } else {
        vec2 p = uv * 40.0 - vec2(0.0, time * 0.02);
        float mask = 0.55 + 0.45 * (noiseAt(p * 2.0) * 0.55 + noiseAt(p * 6.0) * 0.45);
        weight *= 1.0 - smoothstep(0.0, progress, 1.0 - mask);
    }
    float alpha = step(0.01, weight) * weight * fade * mix(1.0, 0.7 * progress, frost);
    fragColor = vec4(vec3(weight * mix(0.4, 0.5, frost) * alpha), alpha);
}

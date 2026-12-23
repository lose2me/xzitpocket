// Flutter port of the NexioSchedule welcome backdrop and wordmark passes.
#include <flutter/runtime_effect.glsl>

uniform vec2 resolution;
uniform vec4 wave; // time, center Y, progress, opacity
uniform vec2 reveal;
uniform vec4 button; // center in field pixels, radius, opacity
uniform vec3 tint;
uniform sampler2D field;
out vec4 fragColor;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

float hash2D(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.13);
    p3 += dot(p3, p3.yzx + 3.333);
    return fract((p3.x + p3.y) * p3.z);
}

float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash2D(i), hash2D(i + vec2(1.0, 0.0)), f.x),
               mix(hash2D(i + vec2(0.0, 1.0)), hash2D(i + vec2(1.0)), f.x), f.y);
}

float maskAt(float d, float radius, float width) {
    float u = mix(-width * 0.5, radius, reveal.x);
    return (1.0 - smoothstep(u, u + width, d)) * reveal.y;
}

float shadow(vec2 p, float spread, float blur, float scatter) {
    float radius = button.z;
    float outside = smoothstep(-1.0, 1.0, length(p) - radius);
    vec2 shifted = p - vec2(radius * 0.6);
    float drift = clamp(dot(shifted, vec2(0.353553)) / radius + 0.5, 0.0, 1.0);
    float scale = mix(1.0, scatter, drift);
    float dist = length(shifted) - max(1.0, radius - 4.0 * blur) - spread;
    float falloff = exp(-max(dist, 0.0) / (scale * max(blur, 0.001)));
    return outside * falloff * button.w / (1.0 + drift);
}

void main() {
    vec2 xy = FlutterFragCoord().xy;
    vec2 uv = xy / resolution;
    vec2 center = vec2(0.5, wave.y) * resolution;
    vec2 ellipse = vec2(1.0, 0.95);
    float dist = length((xy - center) * ellipse);
    float radius = length(max(center, resolution - center) * ellipse);
    float mask = maskAt(dist, radius, radius);
    vec3 light = texture(field, uv).rgb;
    vec3 color = light * mask;
    float ring = (dist - wave.z * length(center * ellipse)) / 60.0;
    color = mix(color, vec3(1.0), exp(-ring * ring) * wave.w);

    vec2 nearest = min(xy, resolution - xy);
    float edge = min(nearest.x, nearest.y);
    float y = 1.0 - uv.y;
    vec2 p = vec2(uv.x, y) * 0.9 + wave.x * vec2(0.3, 0.21);
    float noiseScale = smoothstep(0.0, 1.0, (valueNoise(p) * 2.0 + valueNoise(p * 2.01)) / 3.0);
    float glow = mix(1.0, exp(-0.03 * edge) * noiseScale, smoothstep(0.0, 2.0, edge));
    glow = mix(1.0, glow, smoothstep(0.0, 0.8, y));
    color = mix(color, vec3(1.0), glow * smoothstep(0.2, 0.75, luma(color)) * smoothstep(0.6, 1.0, mask));

    if (button.w > 0.001 && button.z > 0.0) {
        vec2 delta = xy - button.xy;
        color = mix(color, tint, 0.5 * shadow(delta, button.z * 0.31, button.z * 0.114, 10.0));
        color = mix(color, vec3(1.0), shadow(delta, 0.0, button.z * 0.18, 4.0));
    }
    fragColor = vec4(color, 1.0);
}

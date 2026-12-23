// Draw the full-resolution, embossed NexioSchedule wordmark over the diffuse field.
#include <flutter/runtime_effect.glsl>

uniform vec2 size;
uniform vec2 reveal;
uniform float centerY;
uniform vec4 bounds; // wordmark in logical pixels
uniform vec2 texel;
uniform float opacity;
uniform sampler2D field;
uniform sampler2D wordmark;
uniform sampler2D distanceMap;
out vec4 fragColor;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }


float maskAt(float d, float radius, float width) {
    float u = mix(-width * 0.5, radius, reveal.x);
    return (1.0 - smoothstep(u, u + width, d)) * reveal.y;
}


vec3 logoTint(vec3 color) {
    vec3 neutral = clamp(color + vec3(64.0/255.0 - luma(color)), 0.0, 1.0);
    vec3 base = mix(color, neutral, 0.52);
    vec3 overlay = mix(1.6 * base, 1.0 - 0.4 * (1.0 - base), step(vec3(0.5), base));
    return min(vec3(1.0), mix(base, overlay, 0.30) + vec3(0.20 + 0.75 * 77.0/255.0));
}

vec4 embossed(vec3 light, vec2 st) {
    float a = texture(wordmark, st).a * opacity;
    vec2 dx = vec2(texel.x, 0.0);
    vec2 dy = vec2(0.0, texel.y);
    vec2 grad = vec2(texture(distanceMap, st + dx).r - texture(distanceMap, st - dx).r,
                     texture(distanceMap, st + dy).r - texture(distanceMap, st - dy).r);
    vec2 normal = grad / max(length(grad), 0.0001);
    float edge = a * (1.0 - smoothstep(0.0, 0.5, texture(distanceMap, st).r));
    float top = edge * max(0.0, -dot(normal, normalize(vec2(0.3, 0.6))));
    float bottom = edge * max(0.0, dot(normal, vec2(0.707107)));
    float rim = top + bottom * (1.0 - top);
    return mix(vec4(logoTint(light) * a, a), vec4(1.0), rim);
}


void main() {
    vec2 point = FlutterFragCoord().xy;
    vec2 center = vec2(0.5, centerY) * size;
    vec2 ellipse = vec2(1.0, 0.95);
    float d = length((point - center) * ellipse);
    float radius = length(max(center, size - center) * ellipse);
    vec3 light = texture(field, point / size).rgb;
    float mask = maskAt(d, radius, length(size) * 0.225);
    fragColor = embossed(light * mask, (point - bounds.xy) / bounds.zw);
}

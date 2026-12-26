// Adapted from NexioSchedule's WeatherShader. Each card supplies its own
// intermediate texture, clipping and scroll transform.
#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform sampler2D content;
uniform float time;
uniform float level;
uniform float fade;
out vec4 fragColor;

#include "weather_drops.glsl"
void main() {
    vec2 point = FlutterFragCoord().xy / size;
    vec4 base = texture(content, point);
    vec2 drop = bead(point);
    if (drop.x > 0.0) {
        vec2 bend = drop.y * vec2(1.0, -size.x / size.y);
        vec4 lens = texture(content, clamp(point + bend, 0.0, 1.0));
        base = mix(base, lens, fade * smoothstep(0.0, 2.0, time) * lens.a);
    }
    fragColor = base;
}

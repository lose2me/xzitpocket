// Skia has runtime effects but no implicit input texture for ImageFiltered.
#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform float time;
uniform float level;
uniform float fade;
out vec4 fragColor;
#include "weather_drops.glsl"
void main() {
    vec2 drop = bead(FlutterFragCoord().xy / size);
    float alpha = (min(0.33, abs(drop.y) * 4.0) + drop.x * 0.05)
                * fade * smoothstep(0.0, 2.0, time);
    vec3 color = drop.y < 0.0 ? vec3(0.2, 0.32, 0.49) : vec3(1.0);
    fragColor = vec4(color * alpha, alpha);
}

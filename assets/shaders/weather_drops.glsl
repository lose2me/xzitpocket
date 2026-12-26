// Shared field for NexioSchedule's static beads and running droplets.
vec3 seed(float p) {
    vec3 v = fract(vec3(p) * vec3(0.1031, 0.11369, 0.13787));
    v += dot(v, v.yzx + 19.19);
    return fract((v.xxy + v.yzz) * v.zyx);
}

float pulse(float peak, float t) {
    return smoothstep(0.0, peak, t) * (1.0 - smoothstep(peak, 1.0, t));
}

float drops(vec2 p, float t, vec2 amount, vec3 still, vec3 moving, float shift) {
    vec2 local = fract(p * 40.0) - 0.5;
    float d = length(local - (still.xy - 0.5) * 0.7);
    float bead = (1.0 - smoothstep(0.0, 0.3, d))
               * fract(still.z * 10.0) * pulse(0.025, fract(t * 1.2 + still.z));
    vec2 cell = fract((p + vec2(0.0, shift + t * 1.85 * 0.55)) * vec2(18, 3)) - vec2(0.5, 0.0);
    float x = (moving.x - 0.5) * 0.7;
    float y = 0.05 + 0.9 * pulse(0.9, fract(t * 1.85 + moving.z));
    vec2 rel = cell - vec2(x, y);
    float mainDrop = 1.0 - smoothstep(0.0, 0.4, length(rel * vec2(1, 6)));
    float r = sqrt(1.0 - smoothstep(y, 1.0, cell.y));
    float dist = length(vec2(rel.x, 0.5 - fract(p.y * 10.0)));
    float tail = (1.0 - smoothstep(0.0, 0.3, dist)) * r * smoothstep(-0.02, 0.02, rel.y);
    return smoothstep(0.3, 1.0, dot(amount, vec2(bead, mainDrop + tail)));
}

vec2 bead(vec2 point) {
    vec2 uv = point * vec2(1.0, size.y / size.x);
    float scale = 1.8 - 0.9 * level;
    vec2 p = vec2(uv.x - 0.5, 1.5 - uv.y) / scale;
    float t = mod(time * 0.46, 5.0) * (0.8 + 0.55 * level);
    float rain = sin(uv.x * uv.y) * 0.3 + 0.7;
    vec2 amount = vec2(2.0 * smoothstep(-0.5, 1.0, rain), rain) * (0.15 + 0.85 * level);
    float shift = fract(sin(floor(p.x * 18.0) * 12345.564) * 7658.76);
    vec2 id = floor(p * 40.0);
    vec3 still = seed(dot(id, vec2(107.45, 3543.65)));
    id = floor((p + vec2(0.0, shift + t * 0.55)) * vec2(18, 3));
    vec3 moving = seed(dot(id, vec2(35.2, 2376.1)));
    float a = drops(p, t, amount, still, moving, shift);
    if (a < 0.001) return vec2(0.0);
    float b = drops(p + vec2(0.0005 / scale, 0.0), t, amount, still, moving, shift);
    return vec2(a, a - b);
}

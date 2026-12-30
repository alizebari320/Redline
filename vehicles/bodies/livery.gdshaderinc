// Paint choices as uniforms, so a preview never rebuilds a mesh. rendering/car.gdshader
// includes this file. Colours are sRGB, like the swatches. All defaults leave a car exactly as it was modelled.
// UV.y marks a zone: 1 second colour, 2 interior, 3 rims, 4 calipers, 5 lamps.

uniform vec4 zone_tint[6]; // alpha is the strength of the change
uniform int vinyl = 0;
uniform vec4 vinyl_tint = vec4(0.05, 0.06, 0.08, 1.0);
uniform vec4 shape = vec4(1.0, 2.2, 0.8, 1.3); // half width, half length, waist, roof

float livery_hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

float livery_noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(livery_hash(i), livery_hash(i + vec2(1.0, 0.0)), f.x),
        mix(livery_hash(i + vec2(0.0, 1.0)), livery_hash(i + vec2(1.0)), f.x), f.y);
}

float livery_band(float value, float low, float high) {
    float soft = max(fwidth(value), 0.0015);
    return smoothstep(low - soft, low + soft, value) * (1.0 - smoothstep(high - soft, high + soft, value));
}

// Vertex tints of re-coloured zones keep their light and shade.
vec3 livery_zone(vec3 base, vec2 tag) {
    int zone = int(tag.y + 0.5);
    if (zone > 5 || zone_tint[zone].a <= 0.0) return base;
    if (zone == 1) return vec3(0.96); // livery_paint supplies the colour
    if (zone == 0 && tag.x > 0.5) return base; // slot 0 recolours the matt parts of a dashboard
    float light = dot(base, vec3(0.30, 0.59, 0.11));
    vec3 tinted = zone_tint[zone].rgb * (zone == 0 ? 0.12 + 2.4 * light : zone == 2 ? 0.55 + 2.2 * light : 0.25 + 0.95 * light);
    return mix(base, tinted, zone_tint[zone].a);
}

float livery_pattern(vec3 p) {
    float x = abs(p.x) / shape.x;
    float z = p.z / shape.y; // -1 nose, 1 tail
    float y = p.y / shape.z; // 1 at the waist
    float flank = step(0.55, x);
    if (vinyl == 1) return livery_band(x, 0.055, 0.25); // twin stripes
    if (vinyl == 2) return max(livery_band(p.x / shape.x, 0.10, 0.40), livery_band(p.x / shape.x, 0.44, 0.47)); // offset stripe
    if (vinyl == 3) return flank * max(livery_band(z + 0.55 * y, 0.02, 0.30), livery_band(z + 0.55 * y, 0.35, 0.40)); // sash
    if (vinyl == 4) return livery_band(p.y, -1.0, shape.z * 0.70 + 0.05 * p.z); // two-tone
    if (vinyl == 5) return flank * livery_band(y, 0.62 - 0.16 * (z + 1.0), 0.70 + 0.05 * z); // spear
    if (vinyl == 6) { // hexagon fade
        vec2 q = vec2(p.z, p.y + p.x * 0.9) * 9.0;
        vec2 r = vec2(1.0, 1.7320508);
        vec2 a = mod(q, r) - r * 0.5;
        vec2 b = mod(q - r * 0.5, r) - r * 0.5;
        vec2 g = dot(a, a) < dot(b, b) ? a : b;
        float d = max(abs(g.x), dot(abs(g), vec2(0.5, 0.8660254)));
        return 1.0 - smoothstep(-0.01, 0.01, d - 0.52 * smoothstep(-0.35, 0.85, z));
    }
    if (vinyl == 7) return step(0.53, livery_noise(p.zy * vec2(2.6, 4.4) + p.x * 2.1) * 0.7 + livery_noise(p.zy * 7.0 - p.x * 3.0) * 0.3); // camouflage
    if (vinyl == 8) { // slashes
        float t = p.z * 3.2 + p.y * 2.3 + 0.5 * livery_noise(p.zy * 5.0);
        return livery_band(fract(t), 0.0, 0.62 * smoothstep(-0.25, 1.0, z));
    }
    if (vinyl == 9) { // checkered tail
        vec2 c = floor(vec2(p.z * 7.0, (p.y + p.x) * 7.0));
        return mod(c.x + c.y, 2.0) * smoothstep(0.30, 0.34, z);
    }
    if (vinyl == 10) { // contour lines
        float n = livery_noise(p.zy * vec2(1.7, 2.6) + p.x * 1.3) * 7.0;
        return 1.0 - smoothstep(0.05, 0.05 + 1.5 * fwidth(n), abs(fract(n) - 0.5) * 0.9);
    }
    if (vinyl == 11) return smoothstep(-0.55, 0.75, z + (p.y - shape.z) * 0.25); // fade
    return 0.0;
}

// Colour of a painted panel at a point of the car, before its finish.
vec3 livery_paint(vec3 body, float tag, vec3 p) {
    if (tag > 0.5 && tag < 1.5) return zone_tint[1].a > 0.0 ? zone_tint[1].rgb : vec3(1.0);
    return vinyl > 0 ? mix(body, vinyl_tint.rgb, livery_pattern(p) * vinyl_tint.a) : body;
}

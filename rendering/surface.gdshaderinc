// Shared by every world surface. The values come from climate.gd, through the
// global shader parameters declared in project.godot.
#include "res://rendering/output.gdshaderinc"
global uniform sampler2D detail_noise : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D detail_normal : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D lamp_map : filter_linear, repeat_disable;
global uniform vec4 lamp_rect;
global uniform float lamp_power;
global uniform float world_night;
global uniform float world_wet;
global uniform float world_puddles;
global uniform float world_rain;
global uniform float world_clock;
global uniform float world_detail; // 0 on the Low preset: fewer lookups, no interiors

const vec3 LAMP_TINT = vec3(1.0, .77, .50);

float hash21(vec2 p) {
    vec3 s = fract(p.xyx * vec3(.1031, .1030, .0973));
    s += dot(s, s.yzx + 33.33);
    return fract((s.x + s.y) * s.z);
}

// Vertex colours are written as sRGB in the mesh builders.
vec3 to_linear(vec3 c) { return c * (c * (c * .305306011 + .682171111) + .012522878); }

float luma(vec3 c) { return dot(c, vec3(.2126, .7152, .0722)); }

// Two unrelated scales and angles hide the repeat of a single 256 px texture.
vec4 detail(vec2 p) {
    if (world_detail < .5) { return mix(texture(detail_noise, p), vec4(.5), .25); }
    return mix(texture(detail_noise, p), texture(detail_noise, mat2(vec2(.8, .6), vec2(-.6, .8)) * p * .37 + .31), .45);
}

// Street lights reach every surface through one top-down map, see street_lamps.gd.
// Returns the light and the height of the ground under the nearest lamp.
vec2 lamp_at(vec2 xz) {
    vec2 uv = (xz - lamp_rect.xy) * lamp_rect.zw;
    vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
    vec2 found = texture(lamp_map, uv).rg;
    return vec2(found.r * inside.x * inside.y * lamp_power, found.g * 255.0 - 8.0);
}

float lamp_light(vec3 p) {
    vec2 lamp = lamp_at(p.xz);
    float above = p.y - lamp.y;
    return lamp.x * falloff(5.5, 8.6, above) * smoothstep(-7.0, -3.5, above);
}

// What a reflected ray sees of the lamps overhead. This is why wet roads and car
// roofs carry moving points of light on every quality level and both renderers.
float lamp_mirror(vec3 p, vec3 ray, float tightness) {
    if (lamp_power < .01) { return 0.0; }
    float rise = max(ray.y, .015);
    vec3 at = p + ray * clamp((8.4 + lamp_at(p.xz).y - p.y) / rise, 0.0, 140.0);
    return pow(lamp_at(at.xz).x / lamp_power * 1.28, tightness) * lamp_power * step(.0, ray.y);
}

// Expanding rings from rain drops, as a slope to add to an upward normal.
vec2 rain_rings(vec2 p, float time) {
    vec2 slope = vec2(0.0);
    int layers = world_detail < .5 ? 1 : 2;
    for (int layer = 0; layer < layers; layer++) {
        vec2 q = p * (layer == 0 ? 2.6 : 4.1) + float(layer) * 7.7;
        vec2 cell = floor(q);
        float seed = hash21(cell);
        float age = fract(time * (1.1 + seed * .5) + seed * 9.0);
        vec2 centre = vec2(.3) + .4 * vec2(hash21(cell + 3.1), hash21(cell + 8.4 + floor(time * (1.1 + seed * .5) + seed * 9.0)));
        vec2 offset = fract(q) - centre;
        float radius = length(offset);
        float ring = sin((radius - age * .32) * 58.0) * falloff(.0, .055, abs(radius - age * .32));
        slope += offset / max(radius, .01) * ring * (1.0 - age);
    }
    return slope;
}

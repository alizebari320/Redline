shader_type spatial;
// The cabin around the driver. It can cover more than half of the picture, so it gets by
// without the lookups, the mirror and the clear coat of car.gdshader. Same meshes and tags.
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://rendering/surface.gdshaderinc"
#include "res://rendering/sky_globals.gdshaderinc"
#include "res://vehicles/bodies/livery.gdshaderinc"

uniform vec4 paint = vec4(1.0);
uniform vec4 pearl = vec4(1.0);
uniform int finish = 1;
varying vec3 local;

void vertex() { local = VERTEX; }

void fragment() {
    float part = UV.x;
    vec3 base = to_linear(livery_zone(COLOR.rgb, UV));
    vec3 n = normalize(NORMAL);
    vec3 up = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
    vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
    float edge = 1.0 - abs(dot(n, VIEW));
    // Daylight comes in through the glass all around: brighter from above and ahead.
    vec3 room = sky_light * .10 + sky_horizon * .07;
    float shape = .46 + .30 * up.y - .24 * up.z;
    vec3 albedo = base;
    vec3 emit = vec3(0.0);
    if (part < .5) {
        float carbon = step(distance(COLOR.rgb, vec3(.106, .125, .165)), .02) * step(.5, world_detail);
        vec2 tow = (abs(up.y) > .6 ? local.xz : local.zy + local.x * vec2(.37, .71)) * 140.0;
        float weave = step(.5, fract((floor(tow.x) + floor(tow.y)) * .25));
        albedo = mix(albedo, vec3(.012 + .016 * weave), carbon * falloff(.3, 1.2, fwidth(tow.x) + fwidth(tow.y)));
        emit = room * (albedo * shape * 1.5 + .05 * edge * edge * edge); // the sheen of plastic and leather
    } else if (part < 1.5) {
        albedo = to_linear(paint.rgb) * base;
        emit = room * (albedo * shape + .25 * pow(edge, 4.0) + .04);
    } else if (part < 2.5) {
        albedo = base * .10;
        emit = room * .12;
    } else if (part < 3.5) {
        albedo = base * .35;
        emit = base * mix(room * .5, sky_horizon * .55 + sky_light * .08, smoothstep(-.15, .55, ray.y));
    } else {
        emit = base * (.9 + .5 * world_night);
        albedo = base * .1;
    }
    ALBEDO = to_output(albedo);
    ROUGHNESS = 1.0;
    EMISSION = to_output(emit);
}

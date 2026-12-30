shader_type spatial;
// The bay. Wave slopes come from the shared normal map at three scales; colour is
// a mirror of the analytic sky over deep teal water.
render_mode unshaded;
#include "res://rendering/surface.gdshaderinc"
#include "res://rendering/sky_globals.gdshaderinc"
global uniform vec3 sky_moon;
global uniform float world_wind;
varying vec3 pos;

void vertex() { pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
    vec3 view = pos - CAMERA_POSITION_WORLD;
    float distance_m = length(view);
    view /= max(distance_m, .001);
    vec2 p = pos.xz;
    float t = world_clock * (.55 + .5 * world_wind);
    vec2 a = texture(detail_normal, p / 47.0 + vec2(.011, .017) * t).xy;
    vec2 b = texture(detail_normal, p / 19.0 + vec2(-.031, .023) * t).xy;
    vec2 c = texture(detail_normal, p / 5.3 + vec2(.071, -.083) * t).xy;
    float swell = sin(p.x * .11 + p.y * .05 + t * 1.3) * .5 + sin(p.y * .17 - p.x * .07 + t) * .5;
    vec2 slope = ((a - .5) * .9 + (b - .5) * .8 + (c - .5) * .55) * (.30 + .45 * world_wind);
    slope += vec2(.02, .012) * swell;
    // Distant waves average out, so flatten instead of sparkling.
    slope *= mix(1.0, .22, smoothstep(60.0, 700.0, distance_m));
    vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
    float facing = clamp(dot(-view, n), 0.0, 1.0);
    float fresnel = .02 + .98 * pow(1.0 - facing, 5.0);
    vec3 mirror = reflect(view, n);
    mirror.y = abs(mirror.y);
    vec3 light = sky_light * (1.0 - .8 * sky_overcast);
    vec3 deep = (mix(sky_zenith, sky_horizon, .4) * vec3(.10, .34, .36) + light * vec3(.006, .040, .044)) * (.85 + .3 * swell);
    vec3 water = mix(deep, sky_color(mirror), fresnel);
    vec3 source = world_night > .5 ? sky_moon : sky_sun;
    float glint = pow(max(dot(mirror, source), 0.0), 240.0) * 6.0 + pow(max(dot(mirror, source), 0.0), 26.0) * .22;
    water += (sky_light + sky_glow * .6) * glint * (1.0 - sky_overcast * .9);
    float crest = smoothstep(.70, .86, texture(detail_noise, p / 9.0 + .02 * t).r + slope.x * .5) * world_wind * falloff(60.0, 500.0, distance_m);
    water += (sky_horizon + light * .3) * crest * .35;
    ALBEDO = to_output(water);
}

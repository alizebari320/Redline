shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
#include "res://rendering/surface.gdshaderinc"
#include "res://rendering/sky_globals.gdshaderinc"
global uniform vec3 sky_moon;
uniform float cover = .2;
uniform float density = .5;
uniform vec2 drift;
uniform float flash = 0.0;
varying vec3 ray;

void vertex() {
    ray = VERTEX;
    // Rotate with the camera, never move with it, and stay behind everything.
    vec4 clip = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
    clip.z = CLIP_SPACE_FAR * clip.w * .999999;
    POSITION = clip;
}

float cloud_mass(vec2 p) {
    float shape = textureLod(detail_noise, p * .041, 0.0).r * .62 + textureLod(detail_noise, p * .137 + .37, 0.0).r * .25;
    return shape + textureLod(detail_noise, p * .43 + drift * .05, 0.0).a * .13;
}

void fragment() {
    vec3 dir = normalize(ray);
    vec3 color = sky_color(dir);
    float up = max(dir.y, 0.0);
    float clear = 1.0 - sky_overcast * .95;

    float angle = length(dir - sky_sun);
    vec3 disk = max(sky_light, vec3(.0)) * (1.0 - smoothstep(.030, .034, angle)) * 5.0;
    color += disk * clear * smoothstep(-.02, .02, dir.y) * (1.0 - world_night);

    // Stars sit in cells of a cube map projection, so they do not stretch.
    vec3 side = abs(dir);
    float major = max(side.x, max(side.y, side.z));
    vec2 face = (major == side.y ? dir.xz : (major == side.x ? dir.yz : dir.xy)) / major * 95.0 + (major == side.y ? 300.0 : (major == side.x ? 700.0 : 0.0));
    vec2 cell = floor(face);
    float seed = hash21(cell);
    vec2 spot = fract(face) - .5 - .3 * vec2(hash21(cell + 11.0) - .5, hash21(cell + 29.0) - .5);
    float size = .05 + .10 * fract(seed * 91.7);
    float star = step(.962, seed) * falloff(0.0, size, length(spot)) * (.35 + 2.2 * fract(seed * 57.3));
    star *= .8 + .2 * sin(world_clock * (2.0 + seed * 3.0) + seed * 60.0);
    color += mix(vec3(1.0, .86, .7), vec3(.75, .86, 1.0), fract(seed * 13.1)) * star * world_night * world_night * smoothstep(.02, .3, up) * clear;

    // The moon is a lit sphere with a few maria.
    vec3 moon_x = normalize(cross(vec3(0.0, 1.0, 0.0), sky_moon));
    vec2 q = vec2(dot(dir, moon_x), dot(dir, cross(sky_moon, moon_x))) / .040;
    float r2 = dot(q, q);
    float front = step(0.0, dot(dir, sky_moon));
    if (r2 < 1.6 && front > .5) {
        vec3 n = vec3(q, sqrt(max(0.0, 1.0 - r2)));
        float lit = smoothstep(-.05, .35, dot(n, normalize(vec3(-.55, .25, .75))));
        float maria = .72 + .38 * textureLod(detail_noise, q * .16 + .2, 2.0).r;
        color = mix(color, vec3(1.0, .97, .88) * (.02 + 1.55 * lit * maria), (1.0 - smoothstep(.92, 1.02, r2)) * world_night * clear);
    }
    color += vec3(.10, .14, .22) * exp(-length(dir - sky_moon) * 7.0) * world_night * clear;

    // Clouds: one drifting layer, self-shadowed towards the light.
    float height = smoothstep(.015, .16, dir.y);
    if (height > 0.0) {
        vec2 plane = dir.xz / (dir.y + .09);
        float mass = cloud_mass(plane + drift);
        vec3 light_dir = world_night > .5 ? sky_moon : sky_sun;
        float ahead = cloud_mass(plane + drift + light_dir.xz * .22);
        float limit = mix(.86, .12, cover);
        float body = smoothstep(limit, limit + mix(.13, .30, density), mass);
        float thick = smoothstep(limit, limit + .42, mass);
        float relief = clamp(.62 + (mass - ahead) * 3.6, 0.0, 1.0);
        vec3 shade = sky_color(vec3(dir.x, .35, dir.z)) * .82;
        vec3 bright = shade * .55 + sky_light * (.30 + .42 * exp(-angle * 1.6)) + vec3(.035, .045, .07) * world_night;
        vec3 cloud = mix(shade * mix(.86, .55, thick), bright, relief * (1.0 - .62 * thick * density));
        cloud = mix(cloud, color * (.72 + .5 * relief), sky_overcast * .62);
        color = mix(color, cloud, body * height * mix(.93, .85, sky_overcast));
        color += vec3(.75, .82, 1.0) * flash * (.10 + body * relief) * (.4 + exp(-length(dir - vec3(.3, .4, -.86)) * 2.2) * 2.4);
    }
    ALBEDO = to_output(max(color, vec3(0.0)));
}

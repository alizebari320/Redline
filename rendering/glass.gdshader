shader_type spatial;
// Tinted car glass: dark enough to hide the cabin, a clean mirror at the edges.
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
#include "res://rendering/surface.gdshaderinc"
#include "res://rendering/sky_globals.gdshaderinc"
uniform vec4 film = vec4(1.0, 1.0, 1.0, 0.0); // window tint and its density
varying vec3 pos;

void vertex() { pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
    vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
    float fresnel = .05 + .95 * pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 4.0);
    vec3 street = mix(sky_horizon, vec3(luma(sky_horizon)), .5) * .20 + LAMP_TINT * lamp_power * .012;
    vec3 mirror = mix(street, sky_color(ray), smoothstep(.02, .30, ray.y));
    vec3 tint = to_linear(COLOR.rgb) * film.rgb * (1.0 - .6 * film.a) * (.05 * luma(sky_light) + .10 * luma(sky_horizon) + .01);
    vec3 glint = sky_light * pow(max(dot(ray, world_night > .5 ? vec3(0.0, 1.0, 0.0) : sky_sun), 0.0), 220.0) * 3.0;
    vec3 lamps = LAMP_TINT * lamp_mirror(pos, ray, 9.0) * .5;
    ALBEDO = to_output(tint + mirror * film.rgb * mix(fresnel, .35 + .65 * fresnel, step(1.0, film.r + film.b - 1.0) * film.a) * .85 + (glint + lamps) * (.2 + fresnel));
    ALPHA = clamp(mix(.70, 1.0, film.a) + .30 * fresnel + luma(glint + lamps), 0.0, 1.0);
}

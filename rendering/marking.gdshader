shader_type spatial;
// Thermoplastic lines, arrows and signs: chipped, dusty and faintly retroreflective.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://rendering/surface.gdshaderinc"
varying vec3 pos;

void vertex() { pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
    vec4 broad = detail(pos.xz / 23.0);
    vec4 fine = texture(detail_noise, pos.xz / 1.4);
    vec3 paint = to_linear(COLOR.rgb) * (.62 + .22 * broad.r);
    float worn = smoothstep(.56, .80, fine.r * .55 + broad.a * .55) * .75;
    float damp = clamp(world_wet, 0.0, 1.0);
    vec3 albedo = mix(paint, vec3(.055), worn) * (.9 + .2 * fine.g) * mix(1.0, .72, damp);
    ALBEDO = to_output(albedo);
    ROUGHNESS = mix(.62, .26, damp);
    SPECULAR = .5;
    // Glass beads throw some light straight back, which keeps lanes legible at night.
    EMISSION = to_output(albedo * (LAMP_TINT * lamp_light(pos) + vec3(.16, .17, .19) * world_night));
}

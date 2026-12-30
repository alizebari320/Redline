shader_type spatial;
// Rain, sparks and speed lines: a thin ribbon along local Y that always faces the
// camera and never gets thinner than a pixel, only fainter.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://rendering/surface.gdshaderinc"
#include "res://rendering/sky_globals.gdshaderinc"
uniform float width = .006;
uniform float glow = 0.0; // 0 catches the light around it, 1 shines by itself
uniform float gain = 1.0;
varying vec3 light;
varying float strength;

void vertex() {
    vec3 at = MODEL_MATRIX[3].xyz;
    vec3 axis = MODEL_MATRIX[1].xyz;
    vec3 to_eye = CAMERA_POSITION_WORLD - at;
    float far = length(to_eye);
    vec3 side = cross(axis, to_eye);
    side /= max(length(side), .0001);
    float pixel = far * 1.25 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
    float wide = max(width, pixel);
    strength = clamp(width / wide * 1.6, .42, 1.0) * smoothstep(1.0, 3.6, far);
    vec3 world = at + axis * VERTEX.y + side * VERTEX.x * wide;
    VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
    light = mix((sky_horizon + sky_zenith) * .9 + vec3(.05, .06, .08) + LAMP_TINT * lamp_light(at) * .30, vec3(1.0), glow);
}

void fragment() {
    float along = 1.0 - abs(UV.y - .5) * 2.0;
    float across = 1.0 - abs(UV.x - .5) * 2.0;
    float a = COLOR.a * strength * smoothstep(0.0, .5, along) * smoothstep(0.0, .6, across);
    vec3 tint = to_linear(COLOR.rgb) * light * gain;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    ALBEDO = to_output(tint) * a;
#else
    ALBEDO = tint * a;
#endif
    ALPHA = a * (1.0 - glow);
}

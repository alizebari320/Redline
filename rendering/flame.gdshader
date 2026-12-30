shader_type spatial;
// Nitro and backfire: a flickering tongue along local -Y... +Y, drawn additively.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://rendering/surface.gdshaderinc"
uniform vec4 core = vec4(.75, .92, 1.0, 1.0);
uniform vec4 rim = vec4(.05, .30, 1.0, 1.0);
uniform float power = 0.0; // 0..1 length and strength
varying float facing;

void vertex() {
    // Turn the ribbon about its own axis (local Z, out of the pipe) towards the eye.
    vec3 at = MODEL_MATRIX[3].xyz;
    vec3 axis = normalize(MODEL_MATRIX[2].xyz);
    vec3 to_eye = normalize(CAMERA_POSITION_WORLD - at);
    vec3 side = cross(axis, to_eye);
    float across = length(side);
    side /= max(across, .001);
    vec3 up = normalize(cross(side, axis));
    // Seen from straight behind, the ribbon collapses; a round glow takes over there.
    facing = across;
    vec3 ribbon = axis * (.5 - VERTEX.y) * (.35 + 1.05 * power) + side * VERTEX.x * .34;
    vec3 disc = INV_VIEW_MATRIX[0].xyz * VERTEX.x * .42 + INV_VIEW_MATRIX[1].xyz * VERTEX.y * .42 + axis * .12;
    vec3 world = at + mix(disc, ribbon, smoothstep(.25, .6, across));
    VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
    float flicker = texture(detail_noise, vec2(UV.x * .22, UV.y * .20 - world_clock * 2.3)).r;
    float t = UV.y; // 0 at the pipe
    float x = abs(UV.x - .5) * 2.0;
    float reach = .55 + .45 * flicker;
    float body = max(0.0, 1.0 - x / max(.05, (1.0 - t / reach) * (.5 + .5 * sqrt(t + .02)) * 1.5)) * step(t, reach);
    // Shock diamonds in the blue core.
    float knots = .75 + .45 * cos(t * 34.0) * (1.0 - t);
    float disc = pow(max(0.0, 1.0 - length(UV - .5) * 2.0), 1.6) * (.7 + .6 * flicker);
    float shape = mix(disc, body * knots, smoothstep(.25, .6, facing));
    vec3 tint = mix(rim.rgb, core.rgb, smoothstep(.35, .95, shape * (1.15 - .6 * t)));
    ALBEDO = to_output(tint * shape * shape * 2.6 * smoothstep(0.0, .15, power));
}

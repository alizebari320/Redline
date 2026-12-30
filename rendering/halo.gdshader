shader_type spatial;
// The glare around a street lamp. It keeps a minimum size on screen, so a lit road
// can be followed into the distance, and swells in rain and mist.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://rendering/surface.gdshaderinc"
global uniform float sky_overcast;
varying float far;

void vertex() {
    vec3 at = MODEL_MATRIX[3].xyz;
    vec3 to_eye = CAMERA_POSITION_WORLD - at;
    far = length(to_eye);
    float size = max(1.7 + 1.5 * world_rain + .8 * sky_overcast, far * .011);
    // Pulled forward so the lamp itself does not cut the glare in half.
    vec3 centre = at + to_eye / far * min(.9, far * .3);
    VERTEX = (inverse(MODEL_MATRIX) * vec4(centre + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size, 1.0)).xyz;
}

void fragment() {
    float r = length(UV - .5) * 2.0;
    float soft = max(1.0 - r, 0.0);
    float shine = pow(soft, 5.0) * 1.5 + soft * soft * .10 * (1.0 + world_rain);
    ALBEDO = to_output(LAMP_TINT * shine * lamp_power * .22 * exp(-far * .0016));
}

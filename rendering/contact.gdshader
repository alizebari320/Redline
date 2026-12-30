shader_type spatial;
// The soft shadow a car always has, whatever the shadow quality.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

void fragment() {
    vec2 d = abs(UV - .5) * 2.0;
    float fade = length(max(d - vec2(.56, .68), vec2(0.0)) * vec2(2.28, 3.13));
    ALBEDO = vec3(.004, .005, .008);
    ALPHA = .72 * (1.0 - smoothstep(0.0, 1.0, fade));
}

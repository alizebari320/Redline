shader_type spatial;
// Screen-space reflections for wet roads only, drawn as a second pass over the
// asphalt. It works the same in both renderers and costs nothing when it is dry.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
#include "res://rendering/surface.gdshaderinc"
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_buffer : hint_depth_texture, repeat_disable, filter_nearest;
uniform int steps = 20;
varying vec3 pos;

void vertex() { pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float view_depth(vec2 uv, mat4 unproject) {
    float raw = textureLod(depth_buffer, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    vec4 at = unproject * vec4(vec3(uv, raw) * 2.0 - 1.0, 1.0);
#else
    vec4 at = unproject * vec4(uv * 2.0 - 1.0, raw, 1.0);
#endif
    return at.z / at.w;
}

void fragment() {
    vec2 p = pos.xz;
    float away = length(VERTEX);
    if (world_wet < .04 || away > 220.0) { discard; }
    vec4 broad = detail(p / 88.0);
    float height = broad.r * .62 + detail(p / 17.0 + broad.r * .08).a * .38;
    float pool = smoothstep(.0, .055, world_puddles * .52 - height + .01) * step(.02, world_puddles);
    float damp = clamp(world_wet * 1.5 - height * .4, 0.0, 1.0);
    vec2 slope = (texture(detail_normal, p / 1.9).xy * 2.0 - 1.0) * .05 * (1.0 - pool) * falloff(20.0, 60.0, away);
    if (world_rain > .01 && away < 26.0) { slope += rain_rings(p, world_clock) * .10 * world_rain * pool; }
    vec3 up = normalize((VIEW_MATRIX * vec4(slope.x, 1.0, slope.y, 0.0)).xyz);
    vec3 look = normalize(VERTEX);
    vec3 ray = reflect(look, up);
    float fresnel = .03 + .97 * pow(1.0 - clamp(dot(-look, up), 0.0, 1.0), 4.2);
    // The dither hides the gaps between steps; wet film is blurry anyway.
    float shake = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(.06711056, .00583715))));
    float stride = .35 + away * .018;
    vec3 at = VERTEX + ray * stride * (.5 + shake);
    vec2 found = vec2(-1.0);
    float travelled = 0.0;
    for (int i = 0; i < steps; i++) {
        vec4 clip = PROJECTION_MATRIX * vec4(at, 1.0);
        vec2 uv = clip.xy / clip.w * .5 + .5;
        if (clip.w <= 0.0 || uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { break; }
        float behind = view_depth(uv, INV_PROJECTION_MATRIX) - at.z;
        if (behind > 0.0 && behind < stride * 2.2 + .4) {
            // One bisection lands close enough to the surface.
            vec3 mid = at - ray * stride * .5;
            vec4 half_clip = PROJECTION_MATRIX * vec4(mid, 1.0);
            vec2 half_uv = half_clip.xy / half_clip.w * .5 + .5;
            found = view_depth(half_uv, INV_PROJECTION_MATRIX) > mid.z ? half_uv : uv;
            break;
        }
        stride *= 1.24;
        travelled += stride;
        at += ray * stride;
    }
    if (found.x < 0.0) { discard; }
    vec2 border = smoothstep(vec2(0.0), vec2(.10, .06), found) * smoothstep(vec2(0.0), vec2(.10, .06), 1.0 - found);
    // Film reflections stretch vertically, like brushed paint. Puddles stay sharp.
    float blur = mix(3.2, .4, pool);
    vec3 seen = textureLod(screen, found, blur).rgb;
    if (pool < .9) {
        float smear = .018 * (1.0 - pool);
        seen = seen * .4 + .3 * (textureLod(screen, clamp(found + vec2(0.0, smear), 0.0, 1.0), blur).rgb
            + textureLod(screen, clamp(found - vec2(0.0, smear), 0.0, 1.0), blur).rgb);
    }
    ALBEDO = seen;
    ALPHA = clamp(fresnel * mix(.62 * damp, 1.0, pool) * border.x * border.y * falloff(120.0, 220.0, away), 0.0, 1.0);
}

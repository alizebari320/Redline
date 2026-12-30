shader_type spatial;
// Kerbs, pavements, barriers, bridge steel and the ridge. COLOR is the finish.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://rendering/surface.gdshaderinc"
varying vec3 pos;
varying vec3 face;

void vertex() {
    pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    face = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
    vec3 n = normalize(face);
    vec3 side = abs(n);
    vec2 p = side.y > .6 ? pos.xz : (side.x > side.z ? pos.zy : pos.xy);
    float width = max(fwidth(p.x), fwidth(p.y)) + .0005;
    vec3 base = to_linear(COLOR.rgb);
    float leafy = smoothstep(1.28, 1.52, COLOR.g / max(COLOR.r, .01));
    vec4 broad = detail(p / 43.0);
    vec4 mid = detail(p / 7.3);
    vec4 fine = texture(detail_noise, p / 1.7);
    vec3 albedo = base * (.78 + .20 * broad.r + .18 * mid.r) * (.86 + .28 * fine.g);
    float shine = .90 - .10 * fine.g;
    // Undergrowth and conifers read green in daylight, rock keeps its slate tone.
    vec3 growth = mix(vec3(.052, .080, .030), vec3(.125, .135, .052), mid.r) * (.45 + 7.0 * luma(base)) * (.7 + .6 * fine.g);
    albedo = mix(albedo, growth, leafy * .86);
    // Paving slabs on level footways inside the city.
    float level = step(.9, n.y) * step(.1, pos.y) * step(pos.y, .3) * step(-497.0, pos.z);
    if (level > .5) {
        vec2 slab = pos.xz / 1.0;
        vec2 edge = min(fract(slab), 1.0 - fract(slab));
        float joint = 1.0 - smoothstep(.012, .012 + width * 1.2, min(edge.x, edge.y));
        albedo *= (.88 + .24 * hash21(floor(slab))) * (1.0 - .5 * joint * min(1.0, .06 / width));
        albedo = mix(albedo, vec3(luma(albedo)) * vec3(1.06, 1.0, .92), .7) * .86;
    }
    float open = smoothstep(-.1, .5, n.y);
    float damp = clamp(world_wet * 1.3 - .3 * mid.r, 0.0, 1.0) * mix(.45, 1.0, open);
    albedo *= mix(1.0, .55, damp);
    vec3 grain = texture(detail_normal, p / 1.7).xyz * 2.0 - 1.0;
    vec3 bump = side.y > .6 ? vec3(grain.x, 0.0, grain.y) : (side.x > side.z ? vec3(0.0, grain.y, grain.x) : vec3(grain.x, grain.y, 0.0));
    vec3 turned = normalize(n + bump * mix(.30, .55, leafy) * (1.0 - .6 * damp));
    NORMAL = normalize((VIEW_MATRIX * vec4(turned, 0.0)).xyz);
    if (!FRONT_FACING) { NORMAL = -NORMAL; }
    ALBEDO = to_output(albedo);
    ROUGHNESS = mix(shine, .34 + .2 * mid.a, damp);
    SPECULAR = .4;
    EMISSION = to_output(albedo * LAMP_TINT * lamp_light(pos + n * .8) * (.45 + .55 * max(n.y, 0.0)));
}

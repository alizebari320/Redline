shader_type spatial;
// Open country: COLOR says how much is grass, crop, sand, rock or snow.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://rendering/surface.gdshaderinc"
varying vec3 pos;

void vertex() { pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
    vec2 p = pos.xz;
    float width = max(fwidth(p.x), fwidth(p.y)) + .0005;
    vec3 base = to_linear(COLOR.rgb);
    float tone = luma(base);
    float grass = smoothstep(.02, .11, COLOR.g - max(COLOR.r, COLOR.b));
    float bright = smoothstep(.55, .80, tone); // snow
    vec4 broad = detail(p / 71.0);
    vec4 mid = detail(p / 11.0 + broad.rg * .12);
    vec4 fine = texture(detail_noise, p / 1.35);
    // Meadow: dry stalks, clover and bare earth in patches of several sizes.
    vec3 turf = mix(vec3(.034, .062, .018), vec3(.082, .108, .034), mid.r);
    turf = mix(turf, vec3(.150, .128, .058), smoothstep(.52, .95, broad.a) * .55);
    turf *= (.45 + 2.6 * tone) * (.62 + .76 * fine.g);
    turf = mix(turf, vec3(.085, .066, .044), smoothstep(.80, .97, mid.a) * .7);
    vec3 dry = base * .60 * (.74 + .26 * broad.r + .20 * mid.r) * (.84 + .32 * fine.g);
    vec3 albedo = mix(dry, turf, grass);
    albedo = mix(albedo, base * (.86 + .14 * fine.g), bright);
    vec3 n = normalize(cross(dFdy(pos), dFdx(pos)));
    n *= sign(n.y + .0001);
    float damp = clamp(world_wet * 1.3 - .3 * mid.r, 0.0, 1.0);
    albedo *= mix(1.0, .60, damp * (1.0 - bright));
    vec3 grain = texture(detail_normal, p / 1.35).xyz * 2.0 - 1.0;
    vec3 roll = texture(detail_normal, p / 23.0).xyz * 2.0 - 1.0;
    float near = falloff(.02, .25, width);
    vec3 turned = normalize(n + vec3(grain.x, 0.0, grain.y) * mix(.35, .75, grass) * near + vec3(roll.x, 0.0, roll.y) * .45);
    NORMAL = normalize((VIEW_MATRIX * vec4(turned, 0.0)).xyz);
    ALBEDO = to_output(albedo);
    ROUGHNESS = mix(.96, .62, damp);
    SPECULAR = mix(.25, .35, damp);
    EMISSION = to_output(albedo * LAMP_TINT * lamp_light(pos) * max(n.y, 0.0));
}

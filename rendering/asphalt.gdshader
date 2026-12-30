shader_type spatial;
// Road surface. COLOR separates fresh tarmac, polished wheel tracks and gutters.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://rendering/surface.gdshaderinc"
uniform float roughness = .88;
varying vec3 pos;

void vertex() { pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
    vec2 p = pos.xz;
    vec2 fw = fwidth(p) + .0005;
    float width = max(fw.x, fw.y);
    vec3 tint = to_linear(COLOR.rgb);
    float tone = luma(tint);
    float track = falloff(.088, .108, tone) * smoothstep(.055, .075, tone);
    float gutter = falloff(.062, .080, tone);
    vec4 broad = detail(p / 88.0);
    vec4 mid = detail(p / 17.0 + broad.r * .08);
    vec4 fine = texture(detail_noise, p / 1.9);
    float height = broad.r * .62 + mid.a * .38;

    // Sunlit tarmac is about 7 percent grey; keep a trace of the mesh colour.
    vec3 albedo = mix(vec3(tone), tint, .30) * vec3(.60, .580, .56);
    albedo *= .80 + .18 * broad.r + .16 * mid.r;
    // Utility cuts and resurfaced panels, with a sealed joint around each.
    vec2 cell = floor(p / vec2(9.0, 13.0));
    float pick = hash21(cell + 4.0);
    vec2 local = (fract(p / vec2(9.0, 13.0)) - .5) * vec2(9.0, 13.0);
    vec2 half_size = vec2(1.0 + 2.6 * hash21(cell + 17.0), 1.2 + 4.2 * hash21(cell + 31.0));
    vec2 inset = half_size - abs(local);
    float rim = min(inset.x, inset.y);
    float patch_on = step(pick, .15) * smoothstep(-width, width, rim);
    albedo *= mix(1.0, .70 + .5 * fract(pick * 41.0), patch_on);
    float seam = step(pick, .15) * falloff(0.0, .05 + width, abs(rim)) * min(1.0, .05 / width);
    // Hairline cracks in the tired stretches only. They fade before they alias.
    float vein = texture(detail_noise, p / 6.3 + mid.rg * .03).b;
    float crack = falloff(.0, .115, vein) * smoothstep(.50, .66, broad.a) * falloff(.02, .12, width) * (1.0 - patch_on);
    albedo *= 1.0 - .5 * crack - .45 * seam;
    float speckle = fine.g - .5;
    albedo *= 1.0 + speckle * .55;
    albedo *= mix(1.0, .80, track) * mix(1.0, .86, gutter);
    // Dust gathers where tyres never pass.
    albedo = mix(albedo, vec3(.115, .10, .082), (1.0 - track) * smoothstep(.45, 1.0, mid.r) * .16 + gutter * .22 * mid.a);

    // Farm and forest tracks: packed earth with gravel, darker in the ruts.
    float earth = smoothstep(.07, .15, COLOR.r - COLOR.b);
    if (earth > 0.0) {
        float stones = smoothstep(.62, .80, texture(detail_noise, p / .55).r) * falloff(.03, .16, width);
        vec3 soil = mix(vec3(.128, .086, .050), vec3(.215, .158, .100), mid.r * .6 + broad.r * .4) * (.72 + .56 * fine.g);
        soil *= mix(.70, 1.0, smoothstep(.12, .16, tone));
        soil = mix(soil, vec3(.24, .22, .19) * (.7 + .5 * fine.g), stones * .38);
        albedo = mix(albedo, soil, earth);
        crack *= 1.0 - earth;
    }

    float shine = roughness + speckle * .10 - .07 * track + .05 * crack;
    vec3 grain = texture(detail_normal, p / 1.9).xyz * 2.0 - 1.0;
    vec2 slope = grain.xy * .42;
    float damp = clamp(world_wet * 1.5 - (1.0 - track) * height * .5, 0.0, 1.0);
    float pool = smoothstep(.0, .055, world_puddles * .52 + .12 * gutter * world_puddles - height + .02 * speckle) * step(.02, world_puddles);
    albedo *= mix(1.0, .46, damp);
    shine = mix(shine, clamp(shine - .42, .22, 1.0), damp);
    shine = mix(shine, .055, pool);
    slope *= mix(1.0, .45, damp) * (1.0 - pool);
    if (world_rain > .01 && width < .05) {
        slope += rain_rings(p, world_clock) * world_rain * falloff(.012, .05, width) * mix(.10 * damp, .30, pool);
    }
    vec3 up = normalize(cross(dFdy(pos), dFdx(pos)));
    up *= sign(up.y + .0001);
    vec3 facing = normalize(up + vec3(slope.x, 0.0, slope.y));
    NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
    vec3 view = normalize(pos - CAMERA_POSITION_WORLD);
    float fresnel = .02 + .98 * pow(1.0 - clamp(-view.y, 0.0, 1.0), 5.0);
    // A film of water smears each lamp towards the viewer; a puddle shows it whole.
    vec3 ray = reflect(view, normalize(up + vec3(slope.x, 0.0, slope.y) * .35));
    float lamps = lamp_mirror(pos, ray, mix(5.0, 11.0, pool)) * fresnel * mix(.9 * damp * damp, 3.2, pool);
    ALBEDO = to_output(albedo);
    ROUGHNESS = clamp(shine, .05, 1.0);
    SPECULAR = mix(.32, .5, damp);
    EMISSION = to_output(LAMP_TINT * (albedo * lamp_light(pos) * (1.0 + .9 * damp) + lamps));
}

shader_type spatial;
// Every opaque part of a car. UV.x names the part (car_mesh.gd): 0 trim and rubber,
// 1 painted panels, 2 dark glazing, 3 bright metal, 4+ lenses and flame. Painted panels
// with UV.y 9 carry a badge: the picture lies on the paint wherever it is not black.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://rendering/surface.gdshaderinc"
#include "res://rendering/sky_globals.gdshaderinc"
#include "res://vehicles/bodies/livery.gdshaderinc"

uniform vec4 paint = vec4(1.0); // sRGB, like the swatches
uniform vec4 pearl = vec4(.35, .55, 1.0, 1.0); // second colour of finish 2, seen at the edges
uniform int finish = 1; // see rendering/paint.gd
uniform sampler2D skin : filter_linear_mipmap, repeat_disable, hint_default_white; // sRGB, looked up at UV2
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform vec4 vehicle_state = vec4(0.0); // brake, headlights, siren side, nitro
varying vec3 local;
varying vec3 pos;

void vertex() {
    if (UV.x > 9.5) {
        if (vehicle_state.w < .5) {
            VERTEX = vec3(0.0, .25, 0.0);
        } else {
            VERTEX.z += max(0.0, VERTEX.z - 2.4) * .14 * sin(world_clock * 58.0);
        }
    }
    local = VERTEX;
    pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The sky above, a dark band of street around the horizon and tarmac below.
vec3 surroundings(vec3 r) {
    vec3 street = mix(sky_horizon, vec3(luma(sky_horizon)), .5) * .20 + sky_light * .025 + LAMP_TINT * lamp_power * .012;
    vec3 floor_tone = sky_light * .030 + sky_horizon * .035 + LAMP_TINT * lamp_light(pos) * .02;
    vec3 seen = mix(street, sky_color(r), smoothstep(.05, .22, r.y));
    return mix(floor_tone, seen, smoothstep(-.05, .02, r.y));
}

void fragment() {
    float part = UV.x;
    // The picture of the car's surfaces. Parts without a place in it (UV2 zero) stay plain.
    vec3 print = mix(vec3(1.0), texture(skin, UV2).rgb, step(.0004, UV2.x + UV2.y));
    vec3 base = to_linear(livery_zone(COLOR.rgb * print, UV));
    vec3 albedo = base;
    vec3 emit = vec3(0.0);
    vec3 n = normalize(NORMAL);
    vec3 world_n = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
    vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
    float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
    float fresnel = pow(edge, 5.0);
    float shine = .78;
    float metal = 0.0;
    float spec = .35;
    float coat = 0.0;
    vec2 weft = local.zy * vec2(1.0, 1.0) + local.x * vec2(.37, .71);
    if (abs(world_n.y) > .6) { weft = local.xz; }
    float seen = falloff(.004, .02, max(fwidth(weft.x), fwidth(weft.y)));
    if (part < .5) {
        // Exposed carbon fibre: a 2x2 twill, everything else is rubber or plastic.
        float carbon = step(distance(COLOR.rgb, vec3(.106, .125, .165)), .02) * step(.3, local.y);
        vec2 tow = weft * 140.0;
        float weave = step(.5, fract((floor(tow.x) + floor(tow.y)) * .25));
        albedo = mix(albedo, vec3(.012 + .016 * weave * seen), carbon);
        shine = mix(shine, .34 + .16 * weave * seen, carbon);
        coat = carbon * .7;
    } else if (part < 1.5) {
        vec3 colour = to_linear(livery_paint(paint.rgb, UV.y, local));
        if (UV.y > 8.5) {
            float ink = smoothstep(.02, .10, max(print.r, max(print.g, print.b)));
            colour = mix(to_linear(paint.rgb) * to_linear(COLOR.rgb), base, ink);
            albedo = colour;
        } else {
            albedo = colour * base;
        }
        float flake = world_detail > .5 ? texture(detail_noise, weft * 21.0).g : 0.0; // too fine for a small picture
        float glitter = smoothstep(.70, .95, flake) * seen;
        shine = .42;
        coat = 1.0;
        if (finish == 1 || finish == 2) {
            // Metallic flake lies flat, so the colour deepens away from the highlight.
            albedo *= mix(1.12, .62, smoothstep(.15, .95, edge));
            metal = .55;
            shine = .38 - .10 * glitter;
            if (finish == 2) { albedo = mix(albedo, to_linear(pearl.rgb), smoothstep(.25, .9, edge) * .75); }
            if (world_detail > .5) { n = normalize(n + (texture(detail_normal, weft * 21.0).xyz - .5) * .22 * seen); }
        } else if (finish == 3) {
            shine = .40;
            metal = .35;
            coat = 0.0;
        } else if (finish == 4) {
            shine = .72;
            coat = 0.0;
        } else if (finish == 5) {
            albedo = mix(vec3(.90, .92, .94), colour, .55);
            metal = 1.0;
            shine = .07;
        } else if (finish == 6) {
            vec2 tow = weft * 95.0;
            float weave = step(.5, fract((floor(tow.x) + floor(tow.y)) * .25));
            albedo = mix(vec3(.010), colour * .10 + .006, .5 + .5 * weave * seen);
            shine = .36 + .14 * weave * seen;
        }
    } else if (part < 2.5) {
        albedo = base * .10;
        shine = .08;
        spec = .6;
        coat = .6;
    } else if (part < 3.5) {
        albedo = base;
        metal = .92;
        shine = .24;
    } else {
        float power = 1.0;
        float unlit = .10;
        if (part < 4.5) { power = .10 + 2.6 * vehicle_state.x + .75 * vehicle_state.y; }
        else if (part < 5.5) { power = .06 + 3.4 * vehicle_state.x; }
        else if (part < 6.5) { power = .25 + 3.0 * vehicle_state.y; }
        else if (part < 8.5) { power = .06 + 5.0 * max((part < 7.5 ? 1.0 : -1.0) * vehicle_state.z, 0.0); }
        else if (part > 9.5) { power = 3.6; }
        else { power = .9 + .5 * world_night; }
        // A hot core inside the coloured lens.
        emit = (base * power + vec3(.05) * base * power * power);
        albedo = base * unlit;
        shine = .12;
        coat = .5;
    }
    // Road film: brown when dry, washed towards the sills, never on glass or lights.
    if (dirt > .001 && part < 3.5 && (part < 1.5 || part > 2.5)) {
        float low = falloff(.15, 1.0, local.y);
        float film = clamp(dirt * (low * 1.3 + .45) - .55 * texture(detail_noise, weft * .8).r + .1 * dirt, 0.0, 1.0);
        albedo = mix(albedo, vec3(.13, .105, .075), film * .82);
        shine = mix(shine, .92, film);
        metal *= 1.0 - film;
        coat *= 1.0 - film;
    }
    if (world_wet > .05 && world_detail > .5 && seen > .0 && world_n.y > -.2) {
        // Standing beads break up the mirror a little.
        vec3 bead = texture(detail_normal, weft * 5.0).xyz - .5;
        n = normalize(n + bead * .20 * seen * world_wet);
        shine = mix(shine, min(shine, .25), world_wet * .6);
    }
    vec3 mirror = surroundings(ray);
    float lamps = lamp_mirror(pos, ray, 9.0);
    float gloss = max(coat, metal * .6);
    emit += (mirror * (.04 + .80 * fresnel) + LAMP_TINT * lamps * (.10 + .9 * fresnel)) * gloss * (part > 3.5 ? .3 : 1.0);
    emit += mirror * albedo * metal * .55;
    NORMAL = n;
    ALBEDO = to_output(albedo);
    METALLIC = metal;
    ROUGHNESS = clamp(shine, .05, 1.0);
    SPECULAR = spec;
    CLEARCOAT = coat * .75;
    CLEARCOAT_ROUGHNESS = .06;
    float lit = .35 + .65 * clamp(world_n.y, 0.0, 1.0);
    EMISSION = to_output(emit + albedo * LAMP_TINT * lamp_light(pos) * lit * .32);
}

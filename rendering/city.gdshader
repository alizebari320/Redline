shader_type spatial;
// UV2.x: negative = luminous paint, 0 = opaque, 1..5 = curtain wall, balconies,
// masonry, street-level glazing, corrugated steel. UV2.y seeds the window bays.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://rendering/surface.gdshaderinc"
#include "res://rendering/sky_globals.gdshaderinc"
global uniform float world_wind;
varying vec3 pos;
varying vec3 outward;
varying float leafy;

void vertex() {
    pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    outward = mat3(MODEL_MATRIX) * NORMAL;
    float opaque = step(abs(UV2.x), .05);
    leafy = opaque * step(COLOR.r * 1.12, COLOR.g) * step(COLOR.b * 1.02, COLOR.g);
    // Only the scattered palms and trees sway; hedges and hills are not instanced.
    if (leafy > .5 && dot(MODEL_MATRIX[3].xz, MODEL_MATRIX[3].xz) > 1.0) {
        float reach = min(length(VERTEX.xz), 3.5) * smoothstep(2.0, 6.0, VERTEX.y);
        float phase = world_clock * (1.3 + world_wind * 1.6) + dot(MODEL_MATRIX[3].xz, vec2(.31, .17));
        vec3 push = vec3(sin(phase), .55 * sin(phase * 1.7 + VERTEX.x * 1.3), cos(phase * .83 + VERTEX.z));
        VERTEX += push * reach * (.012 + .055 * world_wind);
    }
}

// A furnished box behind the pane, traced analytically: no geometry, no texture.
vec3 room(vec2 p, vec3 ray, float seed, vec3 lamp) {
    vec3 speed = max(abs(ray), vec3(.001));
    vec3 reach = vec3(ray.x > 0.0 ? 1.0 - p.x : p.x, ray.y > 0.0 ? 1.0 - p.y : p.y, 1.25) / speed;
    float hit = min(reach.x, min(reach.y, reach.z));
    vec3 at = vec3(p, 0.0) + ray * hit;
    float depth = at.z / 1.25;
    vec3 wall = mix(vec3(.62, .52, .42), vec3(.50, .54, .60), fract(seed * 7.3));
    if (hit == reach.z) {
        float piece = step(at.x, .25 + .5 * fract(seed * 31.0)) * step(at.y, .22 + .35 * fract(seed * 17.0));
        wall *= mix(.82, .34, piece);
        wall *= 1.0 - .5 * step(.62, at.x) * step(at.x, .84) * step(.45, at.y) * step(at.y, .75) * step(.5, fract(seed * 5.0));
    } else if (hit == reach.y) {
        wall = ray.y > 0.0 ? vec3(.80) + 1.6 * step(abs(at.x - .5), .16) * step(abs(depth - .45), .2) : vec3(.20, .15, .12);
    } else {
        wall *= .72;
    }
    return wall * lamp * (1.12 - .45 * depth);
}

void fragment() {
    vec3 n = normalize(outward);
    vec3 view = normalize(pos - CAMERA_POSITION_WORLD);
    vec3 tint = to_linear(COLOR.rgb);
    vec3 side = abs(n);
    vec2 flat_uv = side.y > .7 ? pos.xz : vec2(dot(pos, vec3(n.z, 0.0, -n.x)), pos.y);
    float metre = max(fwidth(flat_uv.x), fwidth(flat_uv.y)) + .0005;
    float kind = UV2.x;
    vec4 broad = detail(flat_uv / 31.0);
    vec4 fine = texture(detail_noise, flat_uv / 1.9);
    vec3 grain = texture(detail_normal, flat_uv / 1.9).xyz * 2.0 - 1.0;
    float bump = .22;
    vec3 base = tint * (.80 + .20 * broad.r + .12 * fine.g);
    vec3 emit = vec3(0.0);
    float shine = .86;
    float metal = 0.0;
    float spec = .4;
    float glass = 0.0;
    float occupancy = .08 + .26 * smoothstep(.04, .65, world_night);
    float grime = side.y > .7 ? 1.0 : mix(.72, 1.0, smoothstep(0.0, 5.0, pos.y));

    if (kind < -.1) {
        // Tubes, strips and lettering. By day they are only coloured plastic.
        float peak = max(tint.r, max(tint.g, tint.b));
        emit = tint * mix(vec3(1.0), tint / max(peak, .01), .8) * -kind * mix(.5, 1.75, smoothstep(.0, .40, world_night));
        base = tint * .30;
        shine = .35;
        bump = 0.0;
    } else if (kind > 4.5) {
        float rib = abs(fract(UV.x) - .5) * 2.0;
        float seen = falloff(.15, .55, fwidth(UV.x));
        base *= mix(.85, .62 + .46 * smoothstep(.12, .75, rib), seen);
        float rust = smoothstep(.60, .82, broad.a * .7 + fine.r * .35);
        base = mix(base, vec3(.16, .065, .025) * (.6 + fine.g), rust * .7);
        shine = mix(.48, .9, rust);
        metal = .35 * (1.0 - rust);
    } else if (kind > .5) {
        vec2 cell = floor(UV);
        vec2 p = fract(UV);
        float seed = UV2.y;
        float bay = hash21(cell + seed);
        float floor_id = hash21(vec2(seed, cell.y));
        vec2 fw = clamp(fwidth(UV), vec2(.001), vec2(.47));
        vec2 edge = min(p, 1.0 - p);
        bool shop = kind > 3.5;
        bool masonry = kind > 2.5 && !shop;
        bool balcony = kind > 1.5 && kind < 2.5;
        vec2 trim = masonry ? vec2(.17, .20) : (balcony ? vec2(.075, .16) : (shop ? vec2(.035, .10) : vec2(.026, .068)));
        vec2 inner = smoothstep(trim - fw * .5, trim + fw * .5, edge);
        glass = inner.x * inner.y;
        // Reveals: the frame shades the edge of the pane, which reads as depth.
        vec2 lip = smoothstep(trim, trim + (masonry ? .055 : .018), edge);
        float inset = mix(1.0, .55 + .45 * lip.x * lip.y, falloff(.02, .12, max(fw.x, fw.y)));
        vec3 wall = base;
        if (masonry) {
            if (fract(seed * 3.71) > .52) {
                // Stretcher-bond brick, averaged to its mean colour far away.
                vec2 b = flat_uv / vec2(.225, .075);
                b.x += .5 * step(1.0, mod(b.y, 2.0));
                vec2 bw = fwidth(b) + .001;
                vec2 be = min(fract(b), 1.0 - fract(b)) * vec2(3.0, 1.0);
                float mortar = 1.0 - smoothstep(.07, .13 + bw.y, min(be.x, be.y));
                float near = falloff(.18, .55, bw.y);
                vec3 clay = mix(tint, vec3(.30, .105, .062), .62) * (.80 + .45 * hash21(floor(b)) * near + .2 * (1.0 - near));
                wall = mix(clay, vec3(.36, .33, .30), mortar * near + (1.0 - near) * .16) * (.72 + .4 * broad.r);
            } else {
                wall = base * .92;
            }
            // Sill and lintel course around each opening.
            float course = smoothstep(.0, fw.y, p.y - .135) * smoothstep(.0, fw.y, .20 - p.y) * step(.12, p.x) * step(p.x, .88);
            wall = mix(wall, vec3(.46, .44, .41), course * .8);
        } else if (balcony) {
            wall = base * mix(.52, .95, step(.10, p.y));
        } else {
            wall = mix(base * .30, vec3(.055, .062, .074), .5);
            shine = .42;
            metal = .5;
        }
        // Mirror of the sky, cut off by the opposite side of the street.
        vec3 mirror = reflect(view, n);
        float street = smoothstep(-.05, .55, mirror.y + pos.y / 160.0 - .10);
        vec3 far_side = mix(sky_horizon, sky_zenith, .5) * (1.0 - .9 * sky_overcast) * .22 + vec3(.012, .016, .025);
        float fresnel = .055 + .94 * pow(1.0 - clamp(dot(-view, n), 0.0, 1.0), 5.0);
        if (kind < 1.5) { fresnel = max(fresnel, .30); }
        // Panes are never perfectly coplanar; each one catches the sky differently.
        vec3 tilt = mirror + (vec3(bay, floor_id, fract(bay * 13.0)) - .5) * .045;
        vec3 reflected = mix(far_side, sky_color(normalize(tilt)) * (kind < 1.5 ? mix(vec3(1.0), tint * 3.2, .55) : vec3(1.0)), street);

        float dark_bay = bay * .72 + floor_id * .28;
        float lit = smoothstep(.0, .02, occupancy - dark_bay + .16);
        vec3 lamp = mix(vec3(1.0, .52, .20), vec3(1.0, .74, .42), fract(floor_id * 9.0));
        if (floor_id < .22 || bay < .10) { lamp = vec3(.30, .66, 1.0); }
        if (shop) {
            lit = .35 + .65 * step(.18, bay);
            lamp = mix(vec3(1.0, .64, .31), vec3(.55, .80, 1.0), step(.66, floor_id + bay * .3));
        }
        float power = lit * mix(.10, .78, smoothstep(.0, .45, world_night)) * (shop ? 1.0 : .30 + .95 * fract(bay * 23.0));
        vec3 inside = lamp * vec3(.50) * (.75 + .4 * p.y);
        float close = falloff(.05, .16, max(fw.x, fw.y));
        if (close > 0.0 && world_detail > .5) {
            vec3 along = vec3(n.z, 0.0, -n.x);
            vec3 ray = vec3(dot(view, along), view.y, max(-dot(view, n), .02));
            inside = mix(inside, room(p, ray, bay + floor_id, lamp), close);
        }
        float blind = shop ? 0.0 : step(.45, fract(bay * 7.7)) * step(1.0 - .75 * fract(bay * 19.0), p.y);
        inside = mix(inside, lamp * (.42 + .10 * sin(p.y * 90.0) * close), blind);
        vec3 pane = vec3(.010, .013, .018) + tint * .02;
        vec3 seen = inside * power * (1.0 - fresnel * .6) + reflected * fresnel;
        emit = seen * glass * inset;
        if (balcony) {
            float rail = step(.18, p.y) * (1.0 - step(.25, p.y));
            glass *= 1.0 - rail;
            emit *= 1.0 - rail;
            wall = mix(wall, vec3(.20, .21, .23), rail);
        }
        base = mix(wall, pane, glass);
        shine = mix(shine, .10, glass);
        metal *= 1.0 - glass;
        spec = mix(spec, .5, glass);
        bump *= 1.0 - glass;
    } else if (leafy > .5) {
        float clump = texture(detail_noise, pos.xz / 3.1 + pos.y * .21).r;
        base = mix(tint, vec3(luma(tint)) * vec3(.95, 1.12, .38), .55) * (.45 + .95 * clump) * (.75 + .5 * fine.g);
        shine = .72;
        bump = .75;
        BACKLIGHT = base * .55;
    } else {
        if (n.y > .9 && pos.y < .3 && abs(pos.x) < 482.0 && abs(pos.z) < 482.0) {
            // Paved forecourts: large slabs, warm grey rather than white.
            vec2 slab = pos.xz / 2.0;
            vec2 rim = min(fract(slab), 1.0 - fract(slab));
            float joint = (1.0 - smoothstep(.008, .008 + metre * .6, min(rim.x, rim.y))) * min(1.0, .05 / metre);
            base = mix(vec3(luma(base)) * vec3(1.05, 1.0, .93), base, .35) * .46;
            base *= (.86 + .24 * hash21(floor(slab))) * (1.0 - .45 * joint);
        } else {
            base *= .82;
            // Rain runs down walls and leaves faint vertical streaks.
            if (side.y < .5) { base *= .88 + .22 * texture(detail_noise, vec2(flat_uv.x / 3.0, flat_uv.y / 41.0)).r; }
        }
    }
    float open = smoothstep(-.1, .6, n.y) * (1.0 - glass);
    float damp = clamp(world_wet * 1.3 - .35 * broad.a, 0.0, 1.0) * mix(.35, 1.0, open);
    base *= mix(1.0, .58, damp * (1.0 - glass)) * grime;
    shine = mix(shine, min(shine, .30 + .15 * broad.a), damp);
    vec3 relief = side.y > .7 ? vec3(grain.x, 0.0, grain.y) : vec3(n.z, 0.0, -n.x) * grain.x + vec3(0.0, grain.y, 0.0);
    NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + relief * bump), 0.0)).xyz);
    ALBEDO = to_output(base);
    ROUGHNESS = shine;
    METALLIC = metal;
    SPECULAR = spec;
    float glow = lamp_light(pos + n * 2.0) * (kind < -.1 ? 0.0 : 1.0);
    EMISSION = to_output(emit + base * LAMP_TINT * glow * (side.y > .7 ? step(0.0, n.y) : .55));
}

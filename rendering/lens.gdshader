shader_type canvas_item;
// Everything that happens on the lens or the windscreen: speed blur, rain drops
// with a wiped arc, and the smear of a heavy impact.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur = 0.0;
uniform float rain = 0.0; // 0 dry .. 1 downpour on the glass
uniform float speed = 0.0; // 0 standing .. 1 flat out, drives the drops upwards
uniform float wiped = 0.0; // 1 right behind the blade, fading to 0
uniform float clock = 0.0;
uniform float aspect = 1.78;
uniform vec2 centre = vec2(.5, .47);

vec2 hash22(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}

// Offset towards the drop's inverted image, and its coverage in z.
vec3 drops(vec2 uv, float cells, float time, float amount) {
    vec2 q = uv * vec2(aspect, 1.0) * cells;
    vec2 id = floor(q);
    vec2 seed = hash22(id);
    float life = fract(time * (.10 + .16 * seed.x) + seed.y * 7.0);
    vec2 middle = .5 + (hash22(id + 5.3) - .5) * .55;
    middle.y += (life - .5) * .30 * (seed.x > .6 ? 1.0 : .15) * (1.0 - 2.0 * speed);
    vec2 d = (fract(q) - middle) * vec2(1.0, .82);
    float radius = (.06 + .17 * seed.x * seed.x) * smoothstep(0.0, .08, life) * (1.0 - smoothstep(.75, 1.0, life));
    float on = step(seed.y, amount);
    float r = length(d);
    float cover = on * (1.0 - smoothstep(radius * .72, radius + .012, r));
    return vec3(-d * 1.9 / cells * vec2(1.0 / aspect, 1.0), cover);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 push = vec2(0.0);
    float wet = 0.0;
    if (rain > .002) {
        float amount = rain * (1.0 - wiped);
        vec3 a = drops(uv, 7.0, clock, amount * .62);
        vec3 b = drops(uv + .37, 15.0, clock * 1.3, amount * .55);
        vec3 c = drops(uv + .71, 31.0, clock * .7, amount * .45);
        push = a.xy * a.z + b.xy * b.z * (1.0 - a.z) + c.xy * c.z * (1.0 - a.z) * (1.0 - b.z);
        wet = max(a.z, max(b.z, c.z));
    }
    vec2 at = clamp(uv + push, vec2(.001), vec2(.999));
    // The film of water between drops softens the view a little.
    vec3 colour = textureLod(screen, at, wet > 0.0 ? .6 : rain * 1.1 * (1.0 - .8 * wiped)).rgb;
    if (blur > .001) {
        vec2 away = uv - centre;
        float strength = blur * smoothstep(.16, .85, length(away * vec2(1.1, 1.25)));
        float shake = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(.06711056, .00583715))));
        vec3 sum = colour;
        for (int i = 1; i < 8; i++) {
            sum += textureLod(screen, clamp(at - away * strength * (float(i) + shake - .5) / 8.0, .001, .999), 0.0).rgb;
        }
        colour = sum / 8.0;
    }
    colour *= 1.0 + wet * clamp(push.y * 14.0, -.16, .22);
    COLOR = vec4(colour, 1.0);
}

shader_type spatial;
// One person of the crowd. UV.x names the part, UV.y how far it swings and UV2.x the
// height it swings from. INSTANCE_CUSTOM: step phase, stride, fright, and a seed
// that picks clothes, hair and skin.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://rendering/surface.gdshaderinc"
varying vec3 pos;
varying vec3 dye;

const vec3 SKIN[5] = vec3[](vec3(.93, .74, .60), vec3(.80, .58, .43), vec3(.62, .42, .30), vec3(.44, .29, .21), vec3(.30, .20, .15));
const vec3 HAIR[5] = vec3[](vec3(.12, .10, .09), vec3(.26, .17, .11), vec3(.52, .36, .19), vec3(.62, .60, .58), vec3(.45, .19, .11));
const vec3 TOP[8] = vec3[](vec3(.90, .89, .85), vec3(.80, .27, .22), vec3(.20, .38, .60), vec3(.93, .69, .24), vec3(.24, .50, .44), vec3(.28, .30, .36), vec3(.72, .52, .70), vec3(.87, .50, .30));
const vec3 LEGS[5] = vec3[](vec3(.18, .23, .34), vec3(.14, .15, .17), vec3(.56, .49, .37), vec3(.33, .36, .38), vec3(.40, .28, .22));

float pick(float seed, float salt) { return fract(sin(seed * 91.7 + salt) * 4371.3); }

void vertex() {
    float seed = INSTANCE_CUSTOM.w;
    float swing = sin(INSTANCE_CUSTOM.x) * UV.y * INSTANCE_CUSTOM.y * .62;
    // A frightened person throws up both arms.
    if (UV.x == 1.0 && abs(UV.y) > .1) { swing = mix(swing, -2.5, INSTANCE_CUSTOM.z); }
    vec3 arm = VERTEX - vec3(0.0, UV2.x, 0.0);
    float c = cos(swing);
    float s = sin(swing);
    if (UV.y != 0.0) {
        VERTEX = vec3(arm.x, arm.y * c - arm.z * s, arm.y * s + arm.z * c) + vec3(0.0, UV2.x, 0.0);
        NORMAL = vec3(NORMAL.x, NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
    }
    VERTEX.y += abs(cos(INSTANCE_CUSTOM.x)) * .035 * INSTANCE_CUSTOM.y;
    VERTEX.y *= .92 + .14 * pick(seed, 1.0);
    pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    int part = int(UV.x + .5);
    vec3 top = TOP[int(pick(seed, 2.0) * 7.99)];
    // Short sleeves show the lower arm; UV2.y marks it.
    dye = part == 0 ? SKIN[int(pick(seed, 3.0) * 4.99)] : part == 1 ? top : part == 2 ? LEGS[int(pick(seed, 4.0) * 4.99)] : part == 3 ? HAIR[int(pick(seed, 5.0) * 4.99)] : vec3(.12, .12, .14);
    if (UV2.y > .5 && pick(seed, 6.0) > .45) { dye = SKIN[int(pick(seed, 3.0) * 4.99)]; }
}

void fragment() {
    vec3 albedo = to_linear(dye);
    ALBEDO = to_output(albedo);
    ROUGHNESS = .86;
    SPECULAR = .25;
    EMISSION = to_output(albedo * LAMP_TINT * lamp_light(pos) * .8);
}

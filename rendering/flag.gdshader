shader_type spatial;
render_mode cull_disabled;
// A flag on its pole: the wave grows towards the free edge and with the wind.
global uniform float world_wind;
global uniform float world_clock;
varying vec3 dye;

void vertex() {
    float out_there = VERTEX.x / 3.0;
    float phase = VERTEX.x * 2.6 - world_clock * (4.0 + 5.0 * world_wind) + MODEL_MATRIX[3].x;
    float swing = out_there * (.16 + .20 * world_wind);
    VERTEX.z += sin(phase) * swing;
    VERTEX.y -= out_there * out_there * .5 * (1.0 - clamp(world_wind, 0.0, 1.0));
    NORMAL = normalize(vec3(-cos(phase) * swing * 2.6, 0.0, 1.0));
    // A white band across the middle.
    dye = COLOR.rgb;
}

void fragment() {
    float band = step(abs(UV.y - .5), .13);
    ALBEDO = mix(dye, vec3(.9), band);
    ROUGHNESS = .85;
}

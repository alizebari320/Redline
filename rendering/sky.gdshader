shader_type sky;
// Only feeds ambient light and rough reflections; dome.gdshader draws the visible
// sky. Its uniforms change a few times a minute, because each change rebuilds the
// radiance map.
#include "res://rendering/output.gdshaderinc"
#include "res://rendering/sky.gdshaderinc"
uniform vec3 zenith;
uniform vec3 horizon;
uniform vec3 glow;
uniform vec3 sun_direction;
uniform vec3 ground;
uniform float overcast;

void sky() {
    vec3 dir = normalize(EYEDIR);
    vec3 color = sky_tone(dir, zenith, horizon, sun_direction, glow, overcast);
    COLOR = to_output(mix(ground, color, smoothstep(-.10, .03, dir.y)));
}

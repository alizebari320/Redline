#include "res://rendering/sky.gdshaderinc"
global uniform vec3 sky_zenith;
global uniform vec3 sky_horizon;
global uniform vec3 sky_glow;
global uniform vec3 sky_sun;
global uniform vec3 sky_light;
global uniform float sky_overcast;

vec3 sky_color(vec3 dir) {
    return sky_tone(dir, sky_zenith, sky_horizon, sky_sun, sky_glow, sky_overcast);
}

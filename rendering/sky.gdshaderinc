// One analytic sky for the dome, the radiance map, the sea, windows and cars.
vec3 sky_tone(vec3 dir, vec3 zenith, vec3 horizon, vec3 sun, vec3 glow, float overcast) {
    float up = max(dir.y, 0.0);
    vec3 color = mix(horizon, zenith, 1.0 - exp(-up * 3.4));
    vec2 flat_dir = dir.xz / max(length(dir.xz), .001);
    vec2 flat_sun = sun.xz / max(length(sun.xz), .001);
    float facing = max(0.0, dot(flat_dir, flat_sun) * .5 + .5);
    float angle = length(dir - sun);
    float clear = 1.0 - overcast * .93;
    color += glow * clear * (facing * facing * facing * exp(-up * 5.5) * .75 + exp(-angle * 4.0) * .9);
    // Cloud cover flattens the gradient into one soft grey sheet.
    vec3 sheet = mix(horizon, zenith, .35);
    sheet = mix(sheet, vec3(dot(sheet, vec3(.25, .6, .15))), .72) * (.62 + .30 * up);
    return mix(color, sheet, overcast * .92);
}

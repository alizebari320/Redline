// The Compatibility renderer expects fragment colours encoded as sRGB, Forward+ and
// Mobile expect linear ones. Every shader here works in linear light and passes
// ALBEDO, EMISSION and sky COLOR through this on the way out.
vec3 to_output(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    c = max(c, vec3(0.0));
    return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - .055, c * 12.92, lessThan(c, vec3(.0031308)));
#else
    return c;
#endif
}

// smoothstep is undefined when its edges are reversed, so descending ramps say so.
float falloff(float low, float high, float x) { return 1.0 - smoothstep(low, high, x); }

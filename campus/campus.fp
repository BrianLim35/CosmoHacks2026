varying mediump vec4 var_color;
varying mediump float var_depth;
uniform lowp vec4 tint;
uniform lowp vec4 haze;
// Lighting is baked into vertex colours; `tint` shifts them with the time of
// day and distant scenery fades into the `haze` (sky) colour. Vertex alpha
// below 1 marks what glows after dark (windows, lamps, the ground under them)
// and tint.w is how dark it is, so evenings light up without a rebuild.
void main() {
    mediump float fog = clamp((var_depth - 70.0) / 90.0, 0.0, 0.8);
    mediump vec3 lit = var_color.rgb * tint.rgb;
    mediump float glow = (1.0 - var_color.a) * tint.w;
    lit = mix(lit, vec3(1.0, 0.80, 0.46), glow);
    gl_FragColor = vec4(mix(lit, haze.rgb, fog * (1.0 - glow)), 1.0);
}

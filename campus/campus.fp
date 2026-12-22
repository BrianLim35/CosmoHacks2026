varying mediump vec4 var_color;
varying mediump float var_depth;
uniform lowp vec4 tint;
uniform lowp vec4 haze;
// Lighting is baked into vertex colours; `tint` shifts them with the time of
// day and distant scenery fades into the `haze` (sky) colour.
void main() {
    mediump float fog = clamp((var_depth - 70.0) / 90.0, 0.0, 0.8);
    gl_FragColor = vec4(mix(var_color.rgb * tint.rgb, haze.rgb, fog), var_color.a);
}

varying mediump vec4 var_color;
varying mediump float var_depth;
// Lighting is baked into vertex colours; distant scenery fades into the sky.
void main() {
    mediump float fog = clamp((var_depth - 70.0) / 90.0, 0.0, 0.8);
    gl_FragColor = vec4(mix(var_color.rgb, vec3(0.67, 0.85, 0.95), fog), var_color.a);
}

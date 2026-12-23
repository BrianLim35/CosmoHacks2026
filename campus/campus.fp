varying mediump vec4 var_color;
varying mediump float var_depth;
varying highp vec3 var_pos;
uniform mediump vec4 tint;
uniform mediump vec4 haze;
uniform highp vec4 eye;
uniform highp vec4 student;

// Lighting is baked into vertex colours; `tint` shifts them with the time of
// day and distant scenery fades into the `haze` (sky) colour. Vertex alpha
// below 1 marks what glows after dark (windows, lamps, the ground under them)
// and tint.w is how dark it is, so evenings light up without a rebuild.
// Alpha of 2 or more names a surface (geometry.lua M.SURFACE): its pattern is
// drawn here from the position, so walls and lawns have texture without images
// or extra triangles. It fades with distance, before it could shimmer.

highp float hash(highp vec2 p) {
    p = fract(p * vec2(0.1031, 0.1130));
    p += dot(p, p.yx + 33.33);
    return fract((p.x + p.y) * p.x);
}

// Laid in rows, every other one shifted by half: x is the tone of each piece
// (-0.5..0.5), y is 1 on the joint between pieces. size: length, height, joint.
mediump vec2 courses(highp vec2 p, mediump vec3 size) {
    highp vec2 q = p / size.xy;
    highp float row = floor(q.y);
    q.x += 0.5 * mod(row, 2.0);
    highp vec2 f = fract(q);
    mediump vec2 e = min(f, 1.0 - f) * size.xy;
    return vec2(hash(vec2(floor(q.x), row)) - 0.5, 1.0 - smoothstep(size.z * 0.4, size.z, min(e.x, e.y)));
}

mediump float surface(mediump float kind) {
    mediump vec2 c;
    if (kind < 2.5) { // brick, light mortar
        c = courses(vec2(var_pos.x + var_pos.z, var_pos.y), vec3(0.62, 0.27, 0.05));
        return mix(1.0 + c.x * 0.20, 1.16, c.y);
    }
    if (kind < 3.5) { // dressed stone blocks
        c = courses(vec2(var_pos.x + var_pos.z, var_pos.y), vec3(1.45, 0.62, 0.05));
        return mix(1.0 + c.x * 0.07, 0.86, c.y);
    }
    if (kind < 4.5) { // paving
        c = courses(var_pos.xz, vec3(0.95, 0.80, 0.05));
        return mix(1.0 + c.x * 0.12, 0.87, c.y);
    }
    if (kind < 5.5) { // mown grass: broad stripes and a fine grain
        highp vec2 g = var_pos.xz;
        mediump float stripe = smoothstep(-0.25, 0.25, sin((g.x + g.y) * 0.95)) - 0.5;
        return 1.0 + stripe * 0.055 + (hash(floor(vec2(g.x * 9.0 + sin(g.y * 5.0) * 0.4, g.y * 4.5))) - 0.5) * 0.065;
    }
    if (kind < 7.5) { // roof tiles, ridge along x or z
        c = courses(vec2(kind < 6.5 ? var_pos.x : var_pos.z, var_pos.y), vec3(0.55, 0.24, 0.05));
        return mix(1.0 + c.x * 0.16, 0.82, c.y);
    }
    if (kind < 8.5) { // upright boards
        highp float u = (var_pos.x + var_pos.z) / 0.34;
        mediump float f = fract(u);
        return mix(1.0 + (hash(vec2(floor(u), 3.0)) - 0.5) * 0.14, 0.78, 1.0 - smoothstep(0.03, 0.10, min(f, 1.0 - f)));
    }
    // water: long low swells
    return 1.0 + 0.05 * sin(var_pos.z * 1.1 + sin(var_pos.x * 0.35) * 1.8) + 0.04 * sin(var_pos.x * 0.7 + var_pos.z * 0.45);
}

// What stands between the camera and the student is thinned out in a soft round
// opening, so no roof or tree can hide them. eye.w is 0 for everything but the
// scenery, and when the student is in plain sight.
void see_through() {
    highp vec3 line = student.xyz - eye.xyz;
    highp vec3 v = var_pos - eye.xyz;
    highp float t = dot(v, line) / dot(line, line);
    if (t < 0.0 || t > student.w) return;
    mediump float off = length(v - line * t);
    mediump vec2 cell = mod(gl_FragCoord.xy, 2.0);
    mediump float grain = (cell.x < 1.0 ? 0.2 : 0.7) + (cell.y < 1.0 ? 0.0 : (cell.x < 1.0 ? 0.6 : -0.3));
    if (smoothstep(1.9, 1.2, off) * eye.w > grain) discard;
}

void main() {
    if (eye.w > 0.0) see_through();
    mediump float fog = clamp((var_depth - 70.0) / 90.0, 0.0, 0.8);
    mediump vec3 lit = var_color.rgb * tint.rgb;
    mediump float glow = 0.0;
    if (var_color.a > 1.5) {
        lit *= mix(1.0, surface(var_color.a), clamp(1.5 - var_depth / 42.0, 0.0, 1.0));
    } else {
        // lamps and windows come on one after another; pools of light just grow
        mediump float a = var_color.a;
        if (a > 0.5 && a < 0.9985) lit *= mix(1.0, surface(5.0), clamp(1.5 - var_depth / 42.0, 0.0, 1.0));
        glow = (1.0 - a) * (a < 0.5 ? smoothstep(a * 1.6, a * 1.6 + 0.25, tint.w) : tint.w);
        lit = mix(lit, vec3(1.0, 0.80, 0.46), glow);
    }
    gl_FragColor = vec4(mix(lit, haze.rgb, fog * (1.0 - glow)), 1.0);
}

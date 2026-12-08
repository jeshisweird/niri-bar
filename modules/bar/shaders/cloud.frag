// Banner scenes: clouds and rain, switched by a uniform.
//
// Both scenes build a coverage field and a colour, then share one halftone
// dither in device pixels: dot radius from coverage (so the sky shows the card
// through, the body fills its cell), per-pixel grain, and a lattice that crawls
// so motion is legible. Scene 0 is the cloud deck, scene 1 is a storm sky with
// parallax rain streaks.
//
// Qt 6 cannot compile GLSL at runtime, so this is baked and QML loads the .qsb:
//
//   ./scripts/bake-cloud.sh        (bakes, then restarts the shell)
//
// The uniform block must keep qt_Matrix at offset 0 and qt_Opacity at 64: the
// built-in vertex shader shares this block. Custom uniforms follow.
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    vec2 res;
    vec4 skyColor;
    vec4 cloudColor;
    float cell;
    int scene;
};

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        s += a * vnoise(p);
        p = p * 2.03 + vec2(11.3, 7.7);
        a *= 0.5;
    }
    return s;
}

// One parcel of falling rain: a short streak at a random column, falling at its
// own speed, with soft ends so it dissolves instead of ending in a stub.
float rainStreak(float X, float h, float t, float cols, float speed, float seed) {
    float cx = X * cols;
    float id = floor(cx);
    float r = hash(vec2(id, seed));
    float x = fract(cx) - 0.5;
    float y = fract(h * 1.15 - t * speed * (0.65 + 0.90 * r));
    float len = 0.18 + 0.40 * r;
    float body = step(y, len)
               * smoothstep(0.0, 0.10, y)
               * (1.0 - smoothstep(len - 0.16, len, y));
    return body * smoothstep(0.34, 0.0, abs(x));
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = res.x / max(res.y, 1.0);
    float h = uv.y + 0.007 * sin(time * 0.37);   // 0 = top of banner, 1 = bottom;
                                                 // the whole scene breathes
    float t = time;
    float X = uv.x * aspect;           // x in banner-height units
    // Whole weather system slides sideways; the noise drifts on top of it, so
    // the shapes travel while their detail churns.
    float Xd = X - t * 0.30;

    vec3 col;
    float cov;

    if (scene == 0) {
        // --- clouds ---------------------------------------------------------
        float aSky = mix(0.11, 0.36, smoothstep(0.0, 1.0, h));

        // 1. hazy band of distant cloud: Gaussian in height, wandering, so it
        //    has no silhouette and can never read as a lump stuck in the sky.
        float bandY = 0.24 + 0.07 * sin(Xd * 1.10 + t * 0.55);
        float band = exp(-pow((h - bandY) / 0.13, 2.0));
        float bandN = fbm(vec2(Xd * 1.9 + t * 0.28, h * 1.9 - t * 0.16));
        float wHaze = clamp(band * (0.30 + 0.70 * bandN) * 0.50, 0.0, 1.0);

        // 2. far bank, low contrast.
        float farBillow = 0.10 * sin(Xd * 0.90 - t * 0.35 + 0.6)
                        + 0.06 * sin(Xd * 1.90 + t * 0.50 + 2.2);
        float farDetail = fbm(vec2(Xd * 2.2 + t * 0.35, h * 2.2));
        float farEdge = 0.42 + farBillow + (farDetail - 0.5) * 0.22;
        float farWarp = (fbm(vec2(Xd * 2.0 - t * 0.25, h * 2.0 + 5.3)) - 0.5) * 0.16;
        float farBase = smoothstep(farEdge - 0.10, farEdge + 0.14, h + farWarp);
        float wFar = clamp(farBase * (0.55 + 0.45 * farDetail), 0.0, 1.0) * 0.68;

        // 3. near bank, lit from above.
        float billow = 0.11 * sin(Xd * 0.55 + t * 0.30 + 4.2)     // broad swells
                     + 0.14 * sin(Xd * 1.15 + t * 0.65)
                     + 0.07 * sin(Xd * 2.40 - t * 0.50 + 1.7)
                     + 0.04 * sin(Xd * 4.30 + t * 1.10 + 3.1);
        float detail = fbm(vec2(Xd * 3.0 - t * 0.55, h * 3.0 + t * 0.28));
        float edge = 0.50 + billow + (detail - 0.5) * 0.20;

        // Dissolve: warp the contour so the edge frays, then erode coverage at
        // the fringe so the bank thins into wisps while its body stays solid.
        float warp = (fbm(vec2(Xd * 2.6 + t * 0.45, h * 2.6 - t * 0.15)) - 0.5) * 0.15;
        float hw = h + warp;
        float nearBase = smoothstep(edge - 0.08, edge + 0.14, hw);
        float fringe = 1.0 - smoothstep(edge + 0.06, edge + 0.42, hw);
        float clump = 0.55 + 0.70 * fbm(vec2(Xd * 1.7 - t * 0.30, hw * 1.7 + 3.1));
        float fine = 0.72 + 0.56 * fbm(vec2(Xd * 6.5 - t * 0.85, hw * 6.5));
        float wNear = clamp(nearBase * mix(1.0, clump * fine, fringe), 0.0, 1.0);

        // --- colour by weight, coverage by max ------------------------------
        vec3 skyC = mix(skyColor.rgb * 0.28, skyColor.rgb * 0.68, smoothstep(0.0, 0.95, h));
        vec3 hazeC = mix(skyColor.rgb * 0.62, cloudColor.rgb, 0.48);

        float depth = clamp((hw - edge) / 0.50, 0.0, 1.0);
        vec3 body = mix(cloudColor.rgb * 1.06, cloudColor.rgb * 0.60, depth);
        body *= 0.84 + 0.32 * fbm(vec2(Xd * 4.2 + t * 0.70, h * 4.2));
        float rim = smoothstep(edge, edge + 0.025, hw)
                  * (1.0 - smoothstep(edge + 0.025, edge + 0.22, hw));
        body = mix(body, mix(cloudColor.rgb * 1.08, skyColor.rgb * 1.20, 0.18), rim * 0.55);
        body *= 0.94 + 0.12 * fbm(vec2(Xd * 11.0 - t * 1.10, h * 11.0));

        float wFarC = wFar * (1.0 - wNear);
        float wHazeC = wHaze * (1.0 - wNear) * (1.0 - wFarC);
        float wSum = 1.0 + wHazeC + wFarC + wNear;

        col = (skyC + hazeC * wHazeC + cloudColor.rgb * wFarC + body * wNear) / wSum;
        cov = max(max(aSky, wHaze), max(wFar, wNear));
    } else {
        // --- rain -----------------------------------------------------------
        // Angled downpour with depth instead of a flat overlay: fog behind,
        // thin far rain, thick near rain, a slow downpour pulse, and a dark
        // foreground silhouette the rain falls behind.
        float slant = 0.20;                       // wind, in x per unit height
        float Xs = Xd + h * slant;

        vec3 skyC = mix(skyColor.rgb * 0.08, skyColor.rgb * 0.24, smoothstep(0.0, 1.0, h));
        float aSky = mix(0.06, 0.20, smoothstep(0.0, 1.0, h));

        // Fog: two drifting banks, no silhouettes, so it reads as air.
        float fogA = exp(-pow((h - (0.44 + 0.06 * sin(Xd * 0.70 + t * 0.20))) / 0.20, 2.0));
        float fogB = exp(-pow((h - (0.74 + 0.05 * sin(Xd * 1.10 - t * 0.25))) / 0.16, 2.0));
        float fog = clamp((fogA * 0.55 + fogB * 0.45)
                        * (0.50 + 0.65 * fbm(vec2(Xd * 1.4 + t * 0.20, h * 1.4 + 2.0))), 0.0, 1.0);

        // Three depths of rain: many thin slow streaks far away, few thick fast
        // ones close by. Fewer columns close = thicker streaks.
        float far = rainStreak(Xs * 1.00, h, t, 95.0, 0.40, 11.0) * 0.36;
        float mid = rainStreak(Xs * 1.03, h, t, 54.0, 0.70, 23.0) * 0.70;
        float near = rainStreak(Xs * 1.06, h, t, 22.0, 1.05, 37.0) * 1.00;

        // Downpour pulse: the storm builds and eases over ~25s.
        float pulse = 0.74 + 0.26 * sin(t * 0.25);
        float rain = clamp((far + mid + near) * pulse, 0.0, 1.0);

        // Foreground silhouette: a jagged ridge along the bottom that the rain
        // disappears behind, plus spray where the rain hits it.
        float ridge = 0.86 + 0.07 * fbm(vec2(Xd * 1.7 - t * 0.05, 3.1))
                           + 0.03 * sin(Xd * 0.9 + 1.7);
        float fg = smoothstep(ridge - 0.015, ridge + 0.015, h);
        float splash = exp(-pow((h - (ridge - 0.045)) / 0.035, 2.0))
                     * (0.30 + 0.55 * fbm(vec2(Xd * 3.0 + t * 0.9, 5.0)));

        vec3 fogC = mix(skyColor.rgb * 0.55, cloudColor.rgb, 0.30);
        vec3 rainC = mix(cloudColor.rgb * 0.80, skyColor.rgb * 1.10, 0.25);

        col = skyC;
        col = mix(col, fogC, fog * 0.55);
        col = mix(col, rainC, rain * 0.95);
        col = mix(col, cloudColor.rgb * 0.70, clamp(splash, 0.0, 1.0) * 0.55);
        col = mix(col, skyColor.rgb * 0.06, fg);

        cov = clamp(max(max(aSky, fog * 0.50), max(rain, fg)), 0.0, 1.0);
        cov = max(cov, clamp(splash, 0.0, 1.0) * 0.55);
    }

    // --- halftone dither of the coverage, in device pixels -------------------
    // gl_FragCoord keeps cells on the pixel grid; fractional logical-pixel cells
    // moiré on scaled outputs (1.25 here).
    float pitch = max(2.0, floor(cell + 0.5));
    // The lattice crawls too: with a fixed grid the moving art only changes dot
    // radii, which reads as almost nothing. A drifting lattice makes the motion
    // obvious without changing the shading.
    vec2 px = gl_FragCoord.xy + vec2(t * 11.0, t * 1.6);
    vec2 center = (floor(px / pitch) + 0.5) * pitch;
    float dist = length(px - center) / pitch;

    // Per-pixel grain, re-rolled 30x a second: jitters the dot edge so the grid
    // never looks printed, and doubles as the noise on the colour below.
    float grain = hash(px + vec2(floor(t * 30.0))) - 0.5;

    // Dot area tracks coverage, so radius follows sqrt: solid cloud fills its
    // cell, thin sky leaves the card showing through.
    float radius = 0.52 * sqrt(clamp(cov, 0.0, 1.0)) + grain * 0.06;
    float dotMask = 1.0 - smoothstep(radius - 0.10, radius + 0.10, dist);

    // The cloud scene thins out at the bottom edge; the rain scene keeps its
    // foreground ridge solid all the way down.
    dotMask *= scene == 0 ? (1.0 - smoothstep(0.93, 1.0, h)) : 1.0;

    col *= 0.90 + 0.20 * abs(grain * 2.0);

    // Light comes from the upper left, so the strip darkens gently to the right.
    col *= mix(1.06, 0.86, smoothstep(0.0, 1.0, uv.x));

    fragColor = vec4(col * dotMask, dotMask * qt_Opacity);
}

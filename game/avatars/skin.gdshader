shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform bool is_face = false;
uniform bool support = true;
uniform bool cutout = false;

void vertex() {
    // Keep the trailing edge of long gowns and hair above the level arena.
    // The controller disables support once the actor falls off the roof.
    if (support) {
        vec3 world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
        if (world.y < 0.035) {
            float delta = 0.035 - world.y;
            float above = 0.033 / (1.0 + delta / 0.033) + 0.002;
            VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(0.0,above-world.y,0.0);
        }
    }
}

void fragment() {
    vec4 raw = texture(albedo_tex, UV, is_face ? -0.87 : -0.35);
    if (cutout && raw.a < 0.45) {
        discard;
    }
    vec3 texel = raw.rgb;
    vec3 n = normalize(NORMAL);
    float sun = dot(n, normalize(vec3(-0.43, 0.71, 0.55)));
    float tone = smoothstep(-0.25, -0.10, sun);
    vec3 light = mix(vec3(0.72, 0.70, 0.84),vec3(0.98,0.965,0.975),tone);
    if (is_face) {
        light = mix(light, vec3(0.986), 0.8);
    }
    float rim = smoothstep(0.71, 0.92, 1.0 - abs(dot(n, VIEW)));
    ALBEDO = texel * light + vec3(0.036,0.032,0.057)*rim*max(0.0,n.y);
}

shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform bool is_face = false;
uniform float support_height = 0.0;
uniform vec4 bin_bounds = vec4(0.0);
uniform bool cutout = false;

void vertex() {
    // Ease trailing fabric and hair against this actor's current floor.
    vec3 world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    float height = world.y - support_height;
    if (height < 0.035) {
        float delta = 0.035 - height;
        float above = 0.033 / (1.0 + delta / 0.033) + 0.002;
        VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(0.0,above-height,0.0);
    }
    // Tuck wide skirts and long hair inside the bin, releasing them over its rim.
    if (bin_bounds.w > 0.0 && world.y < bin_bounds.y + 1.26) {
        vec2 radial = world.xz - bin_bounds.xz;
        float radius = length(radial);
        if (radius > bin_bounds.w) {
            float weight = 1.0 - smoothstep(1.0,1.26,world.y - bin_bounds.y);
            vec2 tuck = radial * (bin_bounds.w / radius - 1.0) * weight;
            VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(tuck.x,0.0,tuck.y);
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

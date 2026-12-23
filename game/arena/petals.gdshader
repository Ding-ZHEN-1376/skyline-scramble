shader_type spatial;
render_mode unshaded, cull_disabled;
varying float glow;

void vertex() {
	float t = TIME * UV2.y;
	float phase = UV2.x + t;
	VERTEX.x = mod(VERTEX.x + t * 1.17, 28.) - 14. + sin(phase);
	VERTEX.y = mod(VERTEX.y - t * .78, 13.) - 2. + .34 * sin(phase * 2.);
	VERTEX.z += 1.15 * cos(phase);
	float turn = phase * 2.55;
	vec3 u = vec3(cos(turn), sin(turn), cos(phase * 1.61));
	vec3 v = vec3(-sin(turn), cos(turn), sin(phase * 1.37));
	float clear_camera = smoothstep(1.24, 4.20, distance(CAMERA_POSITION_WORLD, (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz));
	VERTEX += (u * UV.x + v * UV.y * .62) * .065 * UV2.y * clear_camera;
	glow = .55 + .23 * UV.y + .21 * cos(turn);
}

void fragment() {
	vec3 tint = mix(vec3(.988, .462, .595), vec3(1., .948, .88), glow);
	ALBEDO = OUTPUT_IS_SRGB ? tint : pow(tint, vec3(2.2));
}

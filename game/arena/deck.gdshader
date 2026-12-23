shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// All court paint is evaluated in metres on the playing surface.
varying vec2 position_on_deck;

void vertex() {
	position_on_deck = VERTEX.xz;
}

float inside(float d, float feather) {
	return 1.0 - smoothstep(-feather, feather, d);
}

float rounded_rect(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - r;
}

float hash(vec2 q) {
	vec3 h = fract(q.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + vec3(33.33));
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	vec2 p = position_on_deck;
	vec2 q = abs(p);
	float aa = max(0.001, 0.54 * length(fwidth(p)));
	float radius = length(p);
	float angle = atan(p.x, p.y + 0.000001);
	float edge = min(16.-q.x,12.-q.y);
	vec3 cream = vec3(1., 0.976, 0.878);
	vec3 teal = vec3(0.202, 0.56, 0.617);
	vec3 coral = vec3(0.99, 0.522, 0.405);
	vec3 butter = vec3(1., 0.825, 0.469);
	// Faint roll seams, flecks and a broad shade on one end of the school roof.
	vec2 seams = abs(fract(p * 0.5 + 0.5) - 0.5) * 2.;
	float grit = hash(floor(p * 70.0)) - 0.5;
	float shade = smoothstep(5., 12., 0.72 * p.x + p.y);
	vec3 col = mix(vec3(0.434, 0.766, 0.797), vec3(0.286, 0.581, 0.700), shade);
	col += 0.017 * (hash(floor(p * 0.5)) - 0.5);
	col += 0.024 * grit * (1.0 - smoothstep(0.004, 0.040, aa));
	col -= 0.042 * inside(min(seams.x, seams.y) - 0.011, aa);
	float lane = rounded_rect(p, vec2(10., 7.86), 1.72);
	col = mix(col, vec3(.35,.564,.694), .83 * inside(-lane, aa));
	col = mix(col, cream, .64 * inside(abs(lane)-.051, aa));
	// End zones and arcs.
	float zone = length(vec2(q.x - 9.32, p.y)) - 3.48;
	col = mix(col, teal, 0.34 * inside(zone, aa));
	col = mix(col, cream, 0.85 * inside(abs(zone) - 0.048, aa));
	col = mix(col, cream, 0.75 * inside(max(abs(zone + 1.10) - 0.026, q.y - 2.35), aa));
	float key = rounded_rect(vec2(q.x - 8.88, p.y), vec2(1.5, 1.78), 0.36);
	col = mix(col, butter, 0.80 * inside(abs(key) - 0.042, aa));
	// Encircling lanes and broken center line.
	float boundary = rounded_rect(p, vec2(9.08, 7.08), 1.4);
	float line = min(abs(boundary) - 0.047, max(q.x - 0.034, 2.62 - radius));
	line = min(line, abs(radius - 2.62) - 0.05);
	line = min(line, abs(radius - 2.28) - 0.023);
	col = mix(col, teal, 0.40 * inside(radius - 2.62, aa));
	col = mix(col, cream, 0.94 * inside(line, aa));
	float ticks = max(abs(radius - 2.441) - 0.063, abs(fract(angle * 20.0 / PI + 0.5) - 0.5) - 0.084);
	col = mix(col, butter, 0.98 * inside(ticks, aa));
	// Five individually notched sakura petals with a star-shaped negative space.
	float sector = abs(mod(angle + PI / 5., TAU / 5.) - PI / 5.);
	vec2 local = vec2(sin(sector), cos(sector)) * radius;
	float petal = length((local - vec2(0., 1.14)) * vec2(1.32, 0.92)) - 0.708;
	petal = max(petal, local.y - local.x * 1.25 - 1.582);
	petal = max(petal, local.x - local.y * 0.638 + 0.056);
	vec3 pink = mix(vec3(1., 0.71, 0.679), cream, smoothstep(0.50, 1.72, radius));
	col = mix(col, pink, 0.90 * inside(petal, aa));
	col = mix(col, butter, inside(radius - 0.252, aa));
	// Painted stairwell exclusion bands and the two colour-coded landings.
	float hole = max(abs(q.x-12.5)-1.7, q.y-5.);
	float stripe = abs(fract((p.x+p.y)*1.35)-.5)-.237;
	col = mix(col, vec3(.148,.308,.402), inside(hole-.49, aa));
	col = mix(col, butter, inside(max(stripe,hole-.4), aa));
	float pad = rounded_rect(vec2(q.x - 12.5,p.y - 6.58),vec2(1.70,1.58),.28);
	col = mix(col,p.x<0.?teal:coral*.92,.93*inside(pad,aa));
	col = mix(col,cream,inside(abs(pad)-.049,aa));
	float arrow = max(abs(p.y-5.55-abs(q.x-12.5)*.51)-.11,abs(q.x-12.5)-.71);
	col = mix(col,cream,inside(arrow,aa));
	// Perimeter doubles as a ring-out warning when the camera is close.
	col = mix(col, teal, inside(edge - 0.715, aa));
	col = mix(col, cream, inside(abs(edge - 0.622) - 0.024, aa));
	col = mix(col, coral, inside(edge - 0.488, aa));
	float dash = abs(fract((p.x + p.y * 0.77) * 1.36) - 0.50) - 0.19;
	col = mix(col, butter, 0.90 * inside(max(dash, abs(edge - 0.27) - 0.130), aa));
	col = mix(col, cream, inside(edge - 0.092, aa));
	// Low, broad band of reflected light. Keep the paint below white so
	// action effects and bright costume details retain their contrast.
	float penumbra = .067 * (1.0 - smoothstep(-2.2, 1.4, p.x + p.y + 8.6));
	penumbra += .114 * smoothstep(14., 17., q.x + q.y);
	col *= 1.0 - penumbra;
	ALBEDO = OUTPUT_IS_SRGB ? col * .75 : pow(col, vec3(2.2)) * .88;
	ROUGHNESS = 0.94;
}

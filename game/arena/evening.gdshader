shader_type sky;

float random_value(float i) {
	return fract(sin(i * 76.093) * 2163.39);
}

float hills(float u) {
	float f = fract(u);
	return mix(random_value(floor(u)), random_value(floor(u) + 1.), smoothstep(0., 1., f));
}

// Hand-layered banks of cumulus with a peach-coloured underside.
vec3 clouds(vec3 background, float u, float v, float seed) {
	float x = u * 48. + seed;
	float lower = 0.062 + 0.020 * hills(x * .68) + .010 * hills(x * 1.4);
	float width = .125 * hills(x * .33) + .031 * hills(x * .78);
	float a = fract(x) - .5;
	float b = fract(x + .36) - .5;
	float c = fract(x - .32) - .5;
	width += max(max(.063 * sqrt(max(0., 1. - 5. * a*a)), .046 * sqrt(max(0., 1. - 8. * b*b))), .054 * sqrt(max(0., 1. - 6. * c*c)));
	width += 0.005 * hills(x * 5.) + 0.002 * hills(x * 10.4);
	float mask = 1. - smoothstep(width - .006, width + .001, v);
	mask *= smoothstep(lower - .005, lower + .001, v);
	vec3 cloud = mix(vec3(1., .796, .731), vec3(1., .982, .881), smoothstep(lower, max(lower + .008, width), v));
	cloud += .049 * smoothstep(width - .026, width - .015, v);
	return mix(background, cloud, mask * smoothstep(0., .045, width - lower));
}

void sky() {
	vec3 d = EYEDIR;
	float u = atan(d.z, d.x) / TAU + 0.50;
	float v = d.y;
	float sunlight = max(dot(d, normalize(vec3(-.51, .28, -.812))), 0.);
	vec3 sky_col = mix(vec3(1., .865, .776), vec3(.480, .790, .957), smoothstep(-.04, .236, v));
	sky_col = mix(sky_col, vec3(.136, .513, .88), smoothstep(.206, .862, v));
	sky_col += vec3(.265, .137, .062) * pow(sunlight, 9.);
	sky_col = clouds(sky_col, u * .62 + .4, (v - .29) * .91, 15.);
	sky_col = clouds(sky_col, u, v + .012, 47.);
	sky_col = mix(sky_col, vec3(1., .993, .841), smoothstep(.9978, .9981, sunlight));
	sky_col += pow(sunlight, 150.) * vec3(.22, .111, .04);
	float ridge = .086 * hills(u * 24.) + .046 * hills(u * 67.) + .014 * hills(u * 234.);
	sky_col = mix(sky_col, vec3(.823, .787, .873), 1. - smoothstep(ridge - .001, ridge + .001, v));
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	COLOR = sky_col;
	#else
	COLOR = pow(sky_col, vec3(2.2));
	#endif
}

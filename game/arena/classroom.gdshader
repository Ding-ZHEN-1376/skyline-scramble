shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
varying vec2 floor_xz;

void vertex() {
	floor_xz = VERTEX.xz;
}

float fleck(vec2 cell) {
	vec3 v = fract(vec3(cell.xyx) * vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}

float fill(float d, float feather) {
	return 1.0-smoothstep(-feather, feather, d);
}

void fragment() {
	vec2 p = floor_xz;
	vec2 q = abs(p);
	float aa = max(.001,.52*length(fwidth(p)));
	float room = min(min(q.x-2.4,9.4-q.x),q.y-2.4);
	float edge = min(16.-q.x,12.-q.y);
	vec3 white = vec3(1.,.977,.902);
	vec3 ink = vec3(.153,.327,.448);
	vec3 accent = p.y<0.? (p.x<0.?vec3(.092,.686,.615):vec3(.938,.552,.267)) :
		(p.x<0.?vec3(.876,.401,.582):vec3(.528,.420,.766));
	// The four classroom colours also mark their two door thresholds.
	vec3 tile = mix(vec3(.769,.863,.867),vec3(.944,.936,.833),.42);
	vec2 grout = abs(fract(p/1.2+.5)-.5)*1.2;
	tile += .048*(fleck(floor(p/1.2))-.5);
	tile -= .099*fill(min(grout.x,grout.y)-.014,aa);
	float guide = min(abs(q.x-1.91),abs(q.y-1.91));
	guide = max(guide,1.91-max(q.x,q.y));
	tile = mix(tile,ink,.80*fill(guide-.072,aa));
	tile = mix(tile,accent,fill(max(abs(room+.22)-.11,guide-.44),aa));
	// Staggered maple strips with a soft per-board hue and streaked grain.
	vec2 board = p*vec2(.49,2.86);
	board.x += .34*floor(board.y);
	vec2 seam = abs(fract(board+.5)-.5)*vec2(2.04,.35);
	float seed = fleck(floor(board));
	vec3 maple = mix(vec3(.921,.711,.515),vec3(.998,.856,.632),seed);
	maple += .014*sin(153.*p.y+sin(p.x*2.)+seed*22.)*(1.-smoothstep(.012,.05,aa));
	maple -= .124*fill(min(seam.x,seam.y)-.008,aa);
	maple = mix(maple,accent,.81*fill(abs(room-.13)-.083,aa));
	maple = mix(maple,white,.77*fill(abs(room-.28)-.020,aa));
	vec3 col = mix(tile,maple,fill(-room,aa));
	// Central compass medallion.
	float r = length(p);
	col = mix(col,ink,fill(r-1.34,aa));
	col = mix(col,white,fill(abs(r-1.23)-.025,aa));
	col = mix(col,accent,fill(r-1.125,aa));
	vec2 quadrant = r>.64? vec2(min(q.x,q.y),max(q.x,q.y)):vec2(1.);
	float arrow = abs(quadrant.y-.89+quadrant.x)-.064;
	col = mix(col,white,fill(max(arrow,quadrant.x-.24),aa));
	float sector = abs(mod(atan(p.x,p.y+.00001)+.628319,1.256637)-.628319);
	vec2 petal = vec2(sin(sector),cos(sector))*r;
	col = mix(col,white,fill(length((petal-vec2(0.,.31))*vec2(1.38,1.))-.229,aa));
	col = mix(col,ink,fill(r-.097,aa));
	col = mix(col,ink,.91*fill(edge-.228,aa));
	col = mix(col,vec3(1.,.60,.37),fill(abs(edge-.32)-.063,aa));
	// Daylight under the high window frames.
	float pane = abs(fract((p.x+.42*p.y)/4.)-.5)*4.;
	float sunlight = smoothstep(6.5,11.9,q.y)*smoothstep(.04,.23,2.-pane);
	col = mix(col,vec3(1.,.957,.811),.39*sunlight);
	col *= 1.-.096*(1.-smoothstep(0.,.75,abs(room)));
	ALBEDO = OUTPUT_IS_SRGB ? col*.78 : pow(col,vec3(2.2))*.88;
	ROUGHNESS = .91;
}

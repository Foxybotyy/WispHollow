// Wisp Hollow terrain: splat-mapped PBR layers with height blending, slope rock,
// triplanar cliffs, detiling, wet banks, underwater caustics and snow on the peaks.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D control_map : filter_linear, repeat_disable;
uniform sampler2D water_map : filter_linear, repeat_disable;       // R: water surface height (m)
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform float world_size = 1024.0;

// layer textures: *_ah = albedo rgb + height a, *_nr = normal rg + roughness b + ao a
uniform sampler2D grass_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebble_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pebble_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_nr : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 tile_a = vec4(3.2, 3.0, 2.6, 1.7);   // metres per repeat: grass, forest, path, pebble
uniform vec2 tile_b = vec2(7.0, 4.0);             // rock, mossy rock
uniform vec3 grass_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 forest_tint : source_color = vec3(0.6, 0.63, 0.48);
uniform vec3 rock_tint : source_color = vec3(0.72, 0.7, 0.66);
uniform vec3 pebble_tint : source_color = vec3(0.62, 0.64, 0.6);
uniform float wetness = 0.0;                      // rain
uniform float sun_light = 1.0;
uniform vec2 falls_xz = vec2(-19.0, -172.0);    // plunge pool gorge                    // caustic strength from the sun
uniform float snow_line = 245.0;
uniform vec3 path_tint : source_color = vec3(0.7, 0.66, 0.6);

varying vec3 v_world;
varying vec3 v_wn;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 rot(vec2 p, float a) { float c = cos(a), s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }

// two rotated/offset taps blended by a slow noise hide tiling
void detiled(sampler2D tah, sampler2D tnr, vec2 uv, float m, out vec4 ah, out vec4 nr) {
	vec4 a1 = texture(tah, uv), n1 = texture(tnr, uv);
	vec2 uv2 = rot(uv, 0.71) * 0.93 + vec2(0.37, 0.61);
	vec4 a2 = texture(tah, uv2), n2 = texture(tnr, uv2);
	vec2 nxy2 = rot(n2.xy * 2.0 - 1.0, -0.71) * 0.5 + 0.5;
	n2.xy = nxy2;
	float t = smoothstep(0.35, 0.65, m);
	ah = mix(a1, a2, t);
	nr = mix(n1, n2, t);
}

vec3 unpack_n(vec2 rg) {
	vec2 xy = rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

// triplanar sample (albedo/height + normal) with whiteout normal blending, world-space output
void triplanar_one(sampler2D tah, sampler2D tnr, vec3 p, vec3 n, float scale, out vec4 ah, out vec3 nw, out vec2 ra) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec2 ux = p.zy / scale, uy = p.xz / scale, uz = p.xy / scale;
	vec4 ax = texture(tah, ux), ay = texture(tah, uy), az = texture(tah, uz);
	vec4 nx = texture(tnr, ux), ny = texture(tnr, uy), nz = texture(tnr, uz);
	ah = ax * w.x + ay * w.y + az * w.z;
	ra = nx.ba * w.x + ny.ba * w.y + nz.ba * w.z;
	vec3 tx = unpack_n(nx.rg), ty = unpack_n(ny.rg), tz = unpack_n(nz.rg);
	vec3 sgn = sign(n);
	tx.x *= sgn.x; ty.x *= sgn.y; tz.x *= -sgn.z;
	vec3 wx = vec3(tx.xy + n.zy, abs(tx.z) * n.x).zyx;
	vec3 wy = vec3(ty.xy + n.xz, abs(ty.z) * n.y).xzy;
	vec3 wz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	nw = normalize(wx * w.x + wy * w.y + wz * w.z);
}

void triplanar(sampler2D tah, sampler2D tnr, vec3 p, vec3 n, float scale, float far, out vec4 ah, out vec3 nw, out vec2 ra) {
	vec4 ah1; vec3 nw1; vec2 ra1;
	triplanar_one(tah, tnr, p, n, scale, ah1, nw1, ra1);
	if (far > 0.01) {
		vec4 ah2; vec3 nw2; vec2 ra2;
		triplanar_one(tah, tnr, p, n, scale * 7.0, ah2, nw2, ra2);
		ah = mix(ah1, ah2, far); nw = normalize(mix(nw1, nw2, far)); ra = mix(ra1, ra2, far);
	} else { ah = ah1; nw = nw1; ra = ra1; }
}

float caustic(vec2 p, float t) {
	vec2 q = p * 1.35;
	float c = 0.0;
	for (int i = 0; i < 3; i++) {
		q = rot(q, 1.3) + vec2(t * 0.11, -t * 0.07);
		vec2 g = abs(fract(q + 0.5 * sin(q.yx * 1.7 + t * 0.6)) - 0.5);
		c += pow(1.0 - min(g.x, g.y) * 2.0, 6.0);
	}
	return c / 3.0;
}

void fragment() {
	vec3 p = v_world;
	vec3 n = normalize(v_wn);
	vec2 cuv = (p.xz + world_size * 0.5) / world_size;
	vec4 ctrl = texture(control_map, cuv);
	float macro = texture(macro_noise, p.xz * 0.0045).r;
	float macro2 = texture(macro_noise, p.xz * 0.021 + 0.3).r;
	float slope = 1.0 - n.y;

	// rock from slope; mossy where the forest is or low down, bare rock high up / on cliffs
	float rockw = smoothstep(0.30, 0.52, slope + (macro2 - 0.5) * 0.12);
	float mossf = clamp(ctrl.g * 1.2 + (1.0 - smoothstep(12.0, 45.0, p.y)) * 0.35 - smoothstep(0.62, 0.8, slope) * 0.6, 0.0, 1.0);
	// the falls gorge: damp, dark, mossy rock instead of bare sandstone
	float gorge = 1.0 - smoothstep(16.0, 42.0, length(p.xz - falls_xz));
	mossf = max(mossf, gorge * (0.55 + 0.35 * macro2));
	vec4 w4 = ctrl * (1.0 - rockw);
	float w_rock = rockw * (1.0 - mossf);
	float w_moss = rockw * mossf;

	vec4 ah[6]; vec4 nr[6];
	float w[6] = float[6](w4.r, w4.g, w4.b, w4.a, w_rock, w_moss);
	for (int i = 0; i < 6; i++) { ah[i] = vec4(0.5, 0.5, 0.5, 0.5); nr[i] = vec4(0.5, 0.5, 0.8, 1.0); }

	if (w[0] > 0.004) detiled(grass_ah, grass_nr, p.xz / tile_a.x, macro, ah[0], nr[0]);
	if (w[1] > 0.004) detiled(forest_ah, forest_nr, p.xz / tile_a.y, macro, ah[1], nr[1]);
	if (w[2] > 0.004) detiled(path_ah, path_nr, p.xz / tile_a.z, macro, ah[2], nr[2]);
	if (w[3] > 0.004) detiled(pebble_ah, pebble_nr, p.xz / tile_a.w, macro, ah[3], nr[3]);

	vec3 rock_nw = n; vec3 moss_nw = n; vec2 rock_ra = vec2(0.8, 1.0); vec2 moss_ra = vec2(0.8, 1.0);
	float far = smoothstep(60.0, 260.0, length(p - CAMERA_POSITION_WORLD));
	if (w[4] > 0.004) triplanar(rock_ah, rock_nr, p, n, tile_b.x, far, ah[4], rock_nw, rock_ra);
	if (w[5] > 0.004) triplanar(moss_ah, moss_nr, p, n, tile_b.y, far, ah[5], moss_nw, moss_ra);

	// height-aware blend weights
	float hmax = -10.0;
	for (int i = 0; i < 6; i++) { hmax = max(hmax, ah[i].a * 0.6 + w[i]); }
	float bw[6]; float tot = 0.0;
	for (int i = 0; i < 6; i++) { bw[i] = max(ah[i].a * 0.6 + w[i] - hmax + 0.22, 0.0) * step(0.004, w[i]); tot += bw[i]; }
	tot = max(tot, 1e-4);

	vec3 alb = vec3(0.0); float rough = 0.0; float ao = 0.0; vec3 nts = vec3(0.0);
	vec3 nworld_tri = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		float k = bw[i] / tot;
		alb += ah[i].rgb * k;
		rough += nr[i].b * k; ao += nr[i].a * k;
		nts += unpack_n(nr[i].rg) * k;
	}
	float k4 = bw[4] / tot, k5 = bw[5] / tot;
	vec3 rock_alb = mix(vec3(dot(ah[4].rgb, vec3(0.333))), ah[4].rgb, 0.55) * rock_tint * mix(1.0, 0.6, gorge);
	alb += rock_alb * k4 + ah[5].rgb * mix(1.0, 0.85, gorge) * k5;
	rough += rock_ra.x * k4 + moss_ra.x * k5;
	ao += rock_ra.y * k4 + moss_ra.y * k5;

	// planar (xz) tangent frame for the four top-down layers
	vec3 T = normalize(vec3(1.0, 0.0, 0.0) - n * n.x);
	vec3 B = cross(n, T);
	vec3 n_planar = normalize(T * nts.x + B * nts.y + n * max(nts.z, 0.05));
	float kp = k4 + k5;
	vec3 n_out = normalize(n_planar * (1.0 - kp) + rock_nw * k4 + moss_nw * k5 + n * 0.0001);

	// distant slopes: blend the rock toward a calm average so the tiling disappears
	float dfar = smoothstep(180.0, 420.0, length(p - CAMERA_POSITION_WORLD));
	vec3 far_rock = mix(vec3(0.36, 0.35, 0.33), vec3(0.47, 0.45, 0.41), macro2) * mix(0.85, 1.1, macro);
	alb = mix(alb, far_rock, dfar * kp * 0.75);
	n_out = normalize(mix(n_out, n, dfar * 0.6));
	// grass tint and large-scale colour variation
	alb *= mix(vec3(1.0), grass_tint, (bw[0] / tot) * 0.85);
	alb *= mix(vec3(1.0), forest_tint, bw[1] / tot);
	alb *= mix(vec3(1.0), pebble_tint, bw[3] / tot);
	alb *= mix(vec3(1.0), path_tint, bw[2] / tot);
	alb *= mix(0.86, 1.12, macro);
	// wet streaks running down the gorge walls
	float streak = texture(macro_noise, vec2((p.x + p.z) * 0.22, p.y * 0.015)).r;
	alb *= mix(1.0, 0.55, gorge * kp * smoothstep(0.42, 0.72, streak));

	// snow on the high peaks
	float snow = smoothstep(snow_line, snow_line + 45.0, p.y + (macro2 - 0.5) * 40.0) * (1.0 - smoothstep(0.55, 0.85, slope));
	alb = mix(alb, vec3(0.8, 0.83, 0.88), snow);
	rough = mix(rough, 0.55, snow);
	n_out = normalize(mix(n_out, n, snow * 0.7));

	// water: wet banks, darker damp bed, sun caustics under clear water
	float wh = texture(water_map, cuv).r;
	float under = wh - p.y;
	float wet_bank = smoothstep(0.55, -0.02, -under) * step(-50.0, wh);
	float wet = max(wet_bank, wetness * 0.7 * (1.0 - snow));
	alb *= mix(1.0, 0.62, wet);
	rough = mix(rough, 0.4, wet);
	if (under > 0.0 && wh > -50.0) {
		float c = caustic(p.xz, TIME);
		float fade = exp(-under * 1.3);
		alb = alb * mix(vec3(0.62, 0.66, 0.6), vec3(0.42, 0.52, 0.5), clamp(under * 0.8, 0.0, 1.0));
		alb += vec3(0.95, 1.0, 0.92) * c * fade * 0.22 * sun_light;
	}

	ALBEDO = clamp(alb, 0.0, 1.0);
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	AO = clamp(ao, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.35;
	SPECULAR = 0.42;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_out, 0.0)).xyz);
}

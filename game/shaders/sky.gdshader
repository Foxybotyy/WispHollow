// Wisp Hollow sky: atmospheric gradient, sun and moon discs, lit drifting clouds, stars.
shader_type sky;
render_mode use_debanding;

uniform vec3 sun_dir = vec3(0.0, 0.4, 0.9);     // direction toward the sun
uniform vec3 moon_dir = vec3(0.0, -0.4, -0.9);
uniform vec3 sun_color : source_color = vec3(1.0, 0.85, 0.65);
uniform float sun_energy = 1.0;
uniform float day = 1.0;                          // 0 night .. 1 full day
uniform float sunset = 0.0;                       // 0..1 warm horizon amount
uniform float overcast = 0.0;                     // rain / mist greying
uniform float cloud_cover = 0.42;
uniform float exposure = 1.0;
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D cloud_detail : filter_linear_mipmap, repeat_enable;

vec3 hash3(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.xxy + p.yzz) * p.zyx);
}

float stars(vec3 d) {
	vec3 p = d * 260.0;
	vec3 c = floor(p);
	vec3 h = hash3(c);
	vec3 f = fract(p) - 0.5 - (h - 0.5) * 0.6;
	float s = smoothstep(0.08, 0.0, length(f)) * step(0.985, h.x);
	return s * (0.4 + 0.6 * h.y) * (0.7 + 0.3 * sin(TIME * (1.0 + h.z * 3.0) + h.y * 40.0));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	float yu = max(y, 0.0);
	vec3 sd = normalize(sun_dir);
	float mu = dot(d, sd);

	// day gradient: deep blue zenith to pale horizon
	vec3 zen_day = vec3(0.10, 0.27, 0.68);
	vec3 hor_day = vec3(0.50, 0.66, 0.86);
	vec3 zen_night = vec3(0.006, 0.012, 0.035);
	vec3 hor_night = vec3(0.03, 0.05, 0.09);
	float hgrad = pow(1.0 - yu, 4.0);
	vec3 col_day = mix(zen_day, hor_day, hgrad);
	vec3 col_night = mix(zen_night, hor_night, hgrad);
	vec3 col = mix(col_night, col_day, day);

	// sunset glow concentrated toward the sun azimuth near the horizon
	float toward_sun = pow(max(dot(normalize(vec3(d.x, 0.0, d.z) + 1e-4), normalize(vec3(sd.x, 0.0, sd.z) + 1e-4)), 0.0), 2.0);
	vec3 warm = mix(vec3(1.0, 0.42, 0.16), vec3(1.0, 0.72, 0.42), yu * 2.0);
	col = mix(col, warm, sunset * hgrad * (0.35 + 0.65 * toward_sun) * 0.9);
	// purple belt opposite the sun at dusk
	col += vec3(0.08, 0.03, 0.10) * sunset * hgrad * (1.0 - toward_sun);

	// mie halo and sun disc
	float halo = pow(max(mu, 0.0), 8.0) * 0.25 + pow(max(mu, 0.0), 64.0) * 0.6;
	col += sun_color * halo * sun_energy * (1.0 - overcast * 0.85) * 0.6;
	float disc = smoothstep(0.99955, 0.99975, mu);
	if (!AT_CUBEMAP_PASS) col += sun_color * disc * 24.0 * sun_energy * (1.0 - overcast);

	// moon
	float mm = dot(d, normalize(moon_dir));
	float moon = smoothstep(0.99935, 0.9996, mm);
	col += vec3(0.85, 0.88, 0.95) * moon * 3.0 * (1.0 - day) * (1.0 - overcast);
	col += vec3(0.15, 0.18, 0.25) * pow(max(mm, 0.0), 40.0) * (1.0 - day) * 0.4;

	// stars
	if (!AT_CUBEMAP_PASS) col += vec3(stars(d)) * (1.0 - day) * (1.0 - overcast) * smoothstep(0.0, 0.25, y) * 1.4;

	// clouds on a curved layer
	if (y > 0.0) {
		vec2 uv = d.xz / (y + 0.12) * 0.55;
		vec2 wind = vec2(TIME * 0.0035, TIME * 0.0012);
		float n = texture(cloud_noise, uv * 0.35 + wind).r;
		n = n * 0.7 + texture(cloud_detail, uv * 1.4 + wind * 2.3).r * 0.3;
		float cover = mix(cloud_cover, 0.92, overcast);
		float lo = 1.0 - cover;
		float dens = smoothstep(lo - 0.05, lo + 0.3, n);
		dens *= dens * (3.0 - 2.0 * dens);
		float core = smoothstep(lo + 0.12, lo + 0.45, n);
		// lighting: brighter toward the sun, silver lining, darker bases
		float lit = 0.55 + 0.45 * pow(max(mu, 0.0), 3.0);
		vec3 cl_day = mix(vec3(0.62, 0.66, 0.72), vec3(1.0, 0.98, 0.95), lit);
		vec3 cl_warm = mix(vec3(0.45, 0.32, 0.38), vec3(1.0, 0.62, 0.38), lit);
		vec3 cl_night = vec3(0.025, 0.03, 0.045) + vec3(0.06, 0.07, 0.09) * pow(max(mm, 0.0), 6.0);
		vec3 ccol = mix(cl_night, mix(cl_day, cl_warm, sunset), day);
		ccol = mix(ccol, vec3(0.42, 0.45, 0.5) * mix(0.15, 1.0, day), overcast * 0.85);
		ccol *= mix(1.0, 0.78, core * (1.0 - 0.6 * pow(max(mu, 0.0), 4.0)));
		float edge = smoothstep(0.0, 0.25, dens) * (1.0 - smoothstep(0.25, 1.0, dens));
		ccol += sun_color * edge * pow(max(mu, 0.0), 6.0) * 0.8 * day;
		float fade = smoothstep(0.0, 0.18, y);
		col = mix(col, ccol, dens * fade * 0.95);
	}

	// overcast greys everything
	vec3 grey = mix(vec3(0.03, 0.035, 0.045), vec3(0.5, 0.53, 0.57), day);
	col = mix(col, grey * (0.8 + 0.2 * yu), overcast * 0.75);

	// below the horizon: dim ground haze
	if (y < 0.0) col = mix(col, mix(vec3(0.02, 0.025, 0.03), vec3(0.32, 0.36, 0.38), day), smoothstep(0.0, -0.25, y));

	COLOR = col * exposure;
}

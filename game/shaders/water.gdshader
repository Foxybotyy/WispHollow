// Wisp Hollow water: refraction through clear water, depth absorption, foam, flowing
// river ripples, rain rings. Reflections come from the sky and reflection probes.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform sampler2D wave_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;

uniform vec3 absorb = vec3(0.42, 0.11, 0.085);       // per metre extinction (red goes first)
uniform vec3 scatter_color : source_color = vec3(0.05, 0.16, 0.14);
uniform vec3 body_tint : source_color = vec3(0.7, 0.85, 0.82);      // colour of deeper water
uniform float turbidity = 0.0;                        // grey extinction from suspended silt (murky ponds)
uniform float is_river = 0.0;                         // 1: UV.y runs downstream (metres)
uniform float flow_speed = 0.6;
uniform float turbulence_base = 0.0;                  // rapids: more foam & chop (plus vertex colour R on rivers)
uniform float wave_scale = 1.0;
uniform float foam_glow = 0.0;                        // white water stays visible in shade (mill race)
uniform float refraction = 0.035;
uniform float rain = 0.0;
uniform float day = 1.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 unpack_nm(vec3 c) { return c * 2.0 - 1.0; }

vec2 rain_rings(vec2 p, float t) {
	vec2 acc = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 g = p * (2.2 + float(k) * 1.3) + float(k) * 7.31;
		vec2 cell = floor(g);
		vec2 f = fract(g) - 0.5;
		float rnd = fract(sin(dot(cell, vec2(127.1, 311.7)) + float(k)) * 43758.5453);
		float ph = fract(t * 1.3 + rnd * 9.0);
		vec2 o = vec2(fract(rnd * 17.3), fract(rnd * 29.1)) - 0.5;
		vec2 dv = f - o * 0.5;
		float d = length(dv);
		float ring = sin((d - ph * 0.45) * 60.0) * exp(-pow((d - ph * 0.45) * 14.0, 2.0)) * (1.0 - ph);
		acc += normalize(dv + 1e-4) * ring * step(0.25, rnd);
	}
	return acc;
}

void fragment() {
	float t = TIME;
	float turbulence = turbulence_base + COLOR.r * is_river;
	vec3 nA, nB;
	if (is_river > 0.5) {
		// UV.x across the river (0..1), UV.y metres downstream
		vec2 base = vec2(UV.x * 3.0, UV.y * 0.42);
		nA = unpack_nm(texture(wave_a, base * wave_scale + vec2(0.0, -t * flow_speed * 0.32)).rgb);
		nB = unpack_nm(texture(wave_b, base * vec2(1.7, 2.3) * wave_scale + vec2(0.13, -t * flow_speed * 0.55)).rgb);
		nA.xy *= 1.0 + turbulence; nB.xy *= 1.2 + turbulence * 1.5;
	} else {
		vec2 p = v_world.xz * 0.075 * wave_scale;
		nA = unpack_nm(texture(wave_a, p + vec2(t * 0.006, t * 0.004)).rgb);
		nB = unpack_nm(texture(wave_b, p * 2.7 + vec2(-t * 0.009, t * 0.011)).rgb);
		nA.xy *= 0.55; nB.xy *= 0.45;
	}
	vec3 n = normalize(vec3(nA.xy + nB.xy, nA.z * nB.z));
	if (rain > 0.01) n.xy += rain_rings(v_world.xz, t) * rain * 0.35;
	n = normalize(n);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;

	// scene depth behind the water (reverse-z aware via projection inverse)
	float zw = -VERTEX.z;
	float d0 = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d0, 1.0);
	float zs = -vp.z / vp.w;
	float thick0 = max(zs - zw, 0.0);

	vec2 ofs = n.xy * refraction * clamp(thick0 * 0.6, 0.0, 1.0);
	vec2 uv2 = SCREEN_UV + ofs;
	float d1 = texture(depth_tex, uv2).r;
	vec4 vp1 = INV_PROJECTION_MATRIX * vec4(uv2 * 2.0 - 1.0, d1, 1.0);
	float zs1 = -vp1.z / vp1.w;
	if (zs1 < zw) { uv2 = SCREEN_UV; zs1 = zs; }
	float thick = max(zs1 - zw, 0.0);

	// view ray length through water -> approximate vertical depth for the colour
	vec3 view_dir = normalize(-VERTEX);
	float cosv = clamp(dot(view_dir, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), 0.05, 1.0);
	float depth_v = thick * cosv;
	vec3 behind = textureLod(screen_tex, uv2, 0.0).rgb;
	vec3 trans = exp(-(absorb + turbidity) * (thick * 0.75 + depth_v * 0.5));
	vec3 water_body = behind * trans * mix(vec3(1.0), body_tint, clamp(depth_v * 1.5, 0.0, 0.6));

	// foam on shallow edges, rapids and rocks
	float fn = texture(foam_noise, (is_river > 0.5 ? vec2(UV.x * 3.0, UV.y * 0.5 - t * flow_speed * 0.5) : v_world.xz * 0.35 + t * 0.01)).r;
	float shore = 1.0 - smoothstep(0.0, 0.06 + turbulence * 0.25, depth_v);
	float foam = smoothstep(0.55, 0.85, fn * (shore * 0.9 + turbulence * 0.7)) * 0.75;
	foam = clamp(foam, 0.0, 1.0);

	// fresnel-weighted mix: specular reflection handled by the lighting (sky / probes)
	float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(view_dir, NORMAL), 0.0, 1.0), 5.0);
	ALBEDO = mix(scatter_color * (1.0 - trans.g) * 0.6, vec3(0.92), foam);
	EMISSION = water_body * (1.0 - fres) * (1.0 - foam) * (1.0 - rain * 0.4) + vec3(0.62, 0.68, 0.7) * foam * foam_glow * (0.25 + 0.75 * day);
	ROUGHNESS = mix(0.02 + rain * 0.04, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.2, foam);
	ALPHA = 1.0;
}

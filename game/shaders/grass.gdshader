// Photo-scanned grass clumps on crossed cards: atlas region per instance, wind, player push, distance fade.
// INSTANCE_CUSTOM: x = random, y = clump variant (0..4), z = dryness.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

global uniform float wind_strength;
global uniform vec2 wind_dir;
global uniform vec3 player_pos;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec4 regions[5];
uniform vec3 tint : source_color = vec3(0.78, 0.95, 0.62);
uniform vec3 dry_tint : source_color = vec3(1.05, 0.98, 0.78);
uniform float fade_start = 60.0;
uniform float fade_end = 82.0;
uniform float alpha_cut = 0.4;

varying float v_h;
varying float v_dry;
varying float v_rnd;

void vertex() {
	int var = clamp(int(INSTANCE_CUSTOM.y + 0.5), 0, 4);
	vec4 r = regions[var];
	float h = VERTEX.y;                       // unit card: 0 at the ground, 1 at the top
	UV = vec2(mix(r.x, r.z, UV.x), mix(r.y, r.w, UV.y));
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 org = MODEL_MATRIX[3].xyz;
	float t = TIME;
	float gust = 0.5 + 0.5 * sin(t * 0.55 + org.x * 0.045 + org.z * 0.038);
	vec2 bend = wind_dir * (0.3 + 0.7 * gust) * wind_strength * 0.32;
	bend += vec2(sin(t * 2.3 + org.x * 0.9 + INSTANCE_CUSTOM.x * 6.0), cos(t * 1.9 + org.z * 0.8)) * 0.045 * (0.3 + wind_strength);
	vec2 away = org.xz - player_pos.xz;
	float d = length(away);
	bend += normalize(away + vec2(1e-4)) * (1.0 - smoothstep(0.25, 1.3, d)) * 0.55 * step(abs(org.y - player_pos.y), 2.5);
	vec2 off = bend * h * h;
	mat3 inv = inverse(mat3(MODEL_MATRIX));
	vec3 local_off = inv * vec3(off.x, -dot(off, off) * 0.35, off.y);
	VERTEX += local_off * h;
	float dist = length(org - CAMERA_POSITION_WORLD);
	float k = 1.0 - smoothstep(fade_start, fade_end, dist);
	VERTEX.y *= k;
	NORMAL = normalize(mix(NORMAL, inv * vec3(0.0, 1.0, 0.0), 0.75));
	v_h = h;
	v_dry = INSTANCE_CUSTOM.z;
	v_rnd = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec3 c = a.rgb * mix(tint, tint * dry_tint, v_dry * 0.55);
	c *= mix(0.92, 1.08, v_rnd);
	ALBEDO = c;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.4;
	ROUGHNESS = 0.78;
	SPECULAR = 0.12;
	AO = mix(0.35, 1.0, v_h);
	AO_LIGHT_AFFECT = 0.6;
	BACKLIGHT = vec3(0.32, 0.42, 0.12) * v_h;
}

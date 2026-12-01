// Leaf / needle cards: alpha cut-out, translucency, crown AO from vertex colour, wind.
// Vertex colour: R = flex (0 trunk .. 1 tip), G = phase, B = crown AO. INSTANCE_CUSTOM.x = per-tree random.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

global uniform float wind_strength;
global uniform vec2 wind_dir;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);          // second colour for per-tree variety
uniform vec3 backlight_color : source_color = vec3(0.42, 0.55, 0.16);
uniform float alpha_cut = 0.42;
uniform float roughness_v = 0.72;
uniform float tree_height = 20.0;
uniform float bend = 1.0;
uniform float flutter = 1.0;

varying float v_ao;
varying float v_var;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	float rnd = INSTANCE_CUSTOM.x;
	float phase = COLOR.g * 6.2831 + rnd * 6.2831;
	float flex = COLOR.r;
	float t = TIME;
	float gust = 0.6 + 0.4 * sin(t * 0.31 + org.x * 0.017 + org.z * 0.013) * sin(t * 0.19 + 2.1);
	float w = wind_strength * gust;
	float h = clamp(VERTEX.y / tree_height, 0.0, 1.2);
	vec2 sway = wind_dir * (0.7 + 0.3 * sin(t * 0.9 + phase)) * w * h * h * 0.45 * bend;
	sway += vec2(sin(t * 1.3 + phase), cos(t * 1.1 + phase * 1.3)) * w * h * h * 0.08 * bend;
	mat3 inv = transpose(mat3(MODEL_MATRIX));
	float s2 = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 1e-4);
	VERTEX += inv * vec3(sway.x, 0.0, sway.y) / s2;
	float fl = sin(t * 3.7 + phase + VERTEX.x * 2.1 + VERTEX.z * 1.7) * 0.045 + sin(t * 6.1 + phase * 2.0 + VERTEX.y * 3.0) * 0.02;
	VERTEX += NORMAL * fl * flex * (0.35 + w) * flutter;
	v_ao = COLOR.b;
	v_var = rnd;
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec3 col = a.rgb * mix(tint, tint_b, v_var);
	col *= mix(0.88, 1.12, fract(v_var * 7.31));
	ALBEDO = col;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.55;
	ROUGHNESS = roughness_v;
	SPECULAR = 0.08;
	AO = clamp(v_ao, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.55;
	BACKLIGHT = backlight_color * (0.35 + 0.65 * v_ao);
}

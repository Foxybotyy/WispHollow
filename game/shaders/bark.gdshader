// Tree trunks and branches: PBR bark with the same wind sway as the foliage.
shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

global uniform float wind_strength;
global uniform vec2 wind_dir;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_orm = true;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tree_height = 20.0;
uniform float bend = 1.0;
uniform float alpha_cut = 0.0;
uniform float moss = 0.0;                 // greenish moss on the lower north side

varying float v_ao;
varying vec3 v_wn;

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	float rnd = INSTANCE_CUSTOM.x;
	float phase = COLOR.g * 6.2831 + rnd * 6.2831;
	float t = TIME;
	float gust = 0.6 + 0.4 * sin(t * 0.31 + org.x * 0.017 + org.z * 0.013) * sin(t * 0.19 + 2.1);
	float w = wind_strength * gust;
	float h = clamp(VERTEX.y / tree_height, 0.0, 1.2);
	vec2 sway = wind_dir * (0.7 + 0.3 * sin(t * 0.9 + phase)) * w * h * h * 0.45 * bend;
	sway += vec2(sin(t * 1.3 + phase), cos(t * 1.1 + phase * 1.3)) * w * h * h * 0.08 * bend;
	mat3 inv = transpose(mat3(MODEL_MATRIX));
	float s2 = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 1e-4);
	VERTEX += inv * vec3(sway.x, 0.0, sway.y) / s2;
	VERTEX += NORMAL * sin(t * 2.0 + phase + VERTEX.y) * 0.01 * COLOR.r * w;
	v_ao = COLOR.b;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	if (alpha_cut > 0.0) {
		ALPHA = a.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	}
	vec3 col = a.rgb * tint;
	float m = moss * smoothstep(0.1, 0.6, -v_wn.z * 0.6 + v_wn.y * 0.5) * (1.0 - smoothstep(1.0, 5.0, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y));
	col = mix(col, col * vec3(0.55, 0.75, 0.32), clamp(m, 0.0, 0.8));
	ALBEDO = col;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	vec3 orm = use_orm ? texture(orm_tex, UV).rgb : vec3(1.0, 0.85, 0.0);
	ROUGHNESS = orm.g;
	AO = orm.r * clamp(v_ao + 0.25, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.4;
	SPECULAR = 0.35;
}

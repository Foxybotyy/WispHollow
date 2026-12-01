// Falling water curtain: streaks scroll down, foam thickens toward the bottom.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 water_color : source_color = vec3(0.55, 0.72, 0.72);
uniform float speed = 1.4;

void fragment() {
	float t = TIME;
	vec2 uv = UV;
	float s1 = texture(foam_noise, vec2(uv.x * 2.5, uv.y * 1.2 - t * speed)).r;
	float s2 = texture(foam_noise, vec2(uv.x * 6.0 + 0.3, uv.y * 2.8 - t * speed * 1.6)).r;
	float streak = smoothstep(0.25, 0.85, s1 * 0.6 + s2 * 0.5);
	float edge = smoothstep(0.0, 0.2, uv.x) * smoothstep(1.0, 0.8, uv.x);
	float bottom_foam = smoothstep(0.55, 1.0, uv.y);
	float white = clamp(streak * 0.75 + bottom_foam * 0.6 + smoothstep(0.0, 0.08, uv.y) * 0.3, 0.0, 1.0);
	ALBEDO = mix(water_color * 0.55, vec3(0.86, 0.9, 0.92), white);
	ROUGHNESS = mix(0.08, 0.55, white);
	SPECULAR = 0.5;
	ALPHA = clamp((0.1 + white * 0.85) * edge, 0.0, 1.0);
	EMISSION = vec3(0.0);
}

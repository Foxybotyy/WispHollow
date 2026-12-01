// Soft additive light column under the crystal.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec3 color : source_color = vec3(0.4, 1.0, 0.9);
uniform float strength = 0.25;

void fragment() {
	float v = UV.y;
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	float motes = smoothstep(0.82, 0.98, fract(sin(floor(UV.x * 40.0) * 91.3 + floor(v * 30.0 - TIME * 1.5) * 47.1) * 4375.5));
	float a = (1.0 - edge) * smoothstep(0.0, 0.1, v) * smoothstep(1.0, 0.75, v) * strength;
	ALBEDO = color * (a + motes * strength * 0.8);
}

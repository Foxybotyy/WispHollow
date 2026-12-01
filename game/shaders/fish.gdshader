// Swimming fish: a travelling sideways wave along the body (+X is the head).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 color_a : source_color = vec3(0.95, 0.42, 0.12);
uniform vec3 color_b : source_color = vec3(0.98, 0.95, 0.9);
uniform float patches = 1.0;
uniform float speed = 1.0;
uniform float phase = 0.0;
uniform float length_m = 0.42;

varying vec3 v_obj;

void vertex() {
	float tail = clamp(0.5 - VERTEX.x / length_m, 0.0, 1.4);
	VERTEX.z += sin(TIME * 7.0 * speed + phase - VERTEX.x * 9.0) * 0.045 * tail * tail;
	v_obj = VERTEX;
}

void fragment() {
	float n = sin(v_obj.x * 31.0 + phase) * sin(v_obj.z * 47.0) * sin(v_obj.y * 23.0 + phase * 2.0);
	float m = smoothstep(0.05, 0.25, n) * patches;
	vec3 c = mix(color_a, color_b, m);
	c *= mix(1.05, 0.6, smoothstep(-0.01, 0.04, v_obj.y));   // darker back
	ALBEDO = c;
	ROUGHNESS = 0.32;
	METALLIC = 0.15;
	SPECULAR = 0.7;
}

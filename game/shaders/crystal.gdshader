// Floating rune crystal: glassy facets, inner glow, scrolling rune bands, fresnel rim.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.12, 0.42, 0.44);
uniform vec3 glow_color : source_color = vec3(0.45, 1.0, 0.92);
uniform float glow = 1.0;            // grows as wisps come home
uniform float pulse = 0.0;

varying vec3 v_obj;

void vertex() {
	v_obj = VERTEX;
}

float runes(vec3 p) {
	float band = smoothstep(0.42, 0.5, abs(fract(p.y * 1.6 - TIME * 0.05) - 0.5));
	float ang = atan(p.z, p.x) * 3.0;
	float glyph = step(0.6, fract(sin(floor(ang * 2.0) * 12.9898 + floor(p.y * 3.2) * 78.233) * 43758.5));
	float stroke = smoothstep(0.08, 0.0, abs(fract(ang * 2.0 + p.y * 0.7) - 0.5) - 0.02) * glyph;
	return clamp(stroke * (1.0 - band) + band * 0.0, 0.0, 1.0);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	float r = runes(v_obj);
	float core = 0.35 + 0.25 * sin(TIME * 1.3 + v_obj.y * 2.0);
	ALBEDO = base_color;
	METALLIC = 0.15;
	ROUGHNESS = 0.06;
	SPECULAR = 0.8;
	EMISSION = glow_color * (core * 0.6 + fres * 1.6 + r * 2.2 + pulse * 3.0) * glow;
}

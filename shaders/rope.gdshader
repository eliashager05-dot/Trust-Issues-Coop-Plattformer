shader_type spatial;
// Twisted two-colour rope that blushes red when it is pulled hard.

uniform vec3 color_a : source_color = vec3(0.98, 0.86, 0.55);
uniform vec3 color_b : source_color = vec3(0.80, 0.50, 0.24);
uniform vec3 strained_color : source_color = vec3(1.0, 0.16, 0.10);
uniform float strain : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float twist = step(0.5, fract(UV.x * 2.0 + UV.y * 5.0));
	vec3 color = mix(color_a, color_b, twist);
	ALBEDO = mix(color, strained_color * mix(0.7, 1.0, twist), strain * 0.85);
	EMISSION = strained_color * strain * 0.35;
	ROUGHNESS = 0.9;
}

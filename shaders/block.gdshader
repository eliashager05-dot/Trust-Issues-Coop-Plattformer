shader_type spatial;
// Toy-like platform: coloured top with checks, a wavy icing edge, striped sides.

uniform vec3 size = vec3(4.0, 1.0, 4.0);
uniform vec3 top_color : source_color = vec3(0.48, 0.83, 0.54);
uniform vec3 side_color : source_color = vec3(0.71, 0.47, 0.29);

varying vec3 local_position;
varying vec3 local_normal;

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	vec3 color;
	if (local_normal.y > 0.5) {
		vec2 cell = floor(local_position.xz + 0.001);
		float check = mod(cell.x + cell.y, 2.0);
		vec2 edge = size.xz * 0.5 - abs(local_position.xz);
		float rim = 1.0 - smoothstep(0.10, 0.13, min(edge.x, edge.y));
		color = top_color * mix(0.93, 1.0, check);
		color = mix(color, min(top_color * 1.25 + 0.06, vec3(1.0)), rim);
	} else {
		float along = abs(local_normal.x) > 0.5 ? local_position.z : local_position.x;
		float depth = size.y * 0.5 - local_position.y;
		float drip = 0.16 + 0.06 * sin(along * 5.0) + 0.04 * sin(along * 11.0 + 1.7);
		float stripe = step(0.5, fract((along + depth) * 0.6));
		color = side_color * mix(0.88, 1.0, stripe) * mix(1.0, 0.7, clamp(depth / 5.0, 0.0, 1.0));
		color = mix(color, top_color, 1.0 - smoothstep(drip, drip + 0.02, depth));
	}
	ALBEDO = color;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
}

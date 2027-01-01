// Rotates the normal, tangent and vertex of one asteroid of many around its axis.

mat3 spin(vec3 axis, float a) {
	float c = cos(a);
	float s = sin(a);
	vec3 t = axis * (1.0 - c);
	return mat3(t.x * axis + vec3(c, s * axis.z, -s * axis.y), t.y * axis + vec3(-s * axis.z, c, s * axis.x),
			t.z * axis + vec3(s * axis.y, -s * axis.x, c));
}

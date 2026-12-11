shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// Blender exports linear vertex paint. UV.x marks luminous paint.
void fragment() {
	vec3 paint = COLOR.rgb;
	if (OUTPUT_IS_SRGB) {
		paint = pow(paint, vec3(1.0 / 2.2));
	}
	ALBEDO = UV.x > 1.5 ? vec3(0.0) : paint;
	ROUGHNESS = 0.79;
	EMISSION = paint * (UV.x > 1.5 ? 1.0 : 0.035 + UV.x * 0.65);
}

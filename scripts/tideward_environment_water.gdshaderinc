uniform sampler2D sequence_guide : filter_nearest, repeat_disable;
uniform sampler2D sequence_tiles : source_color, filter_nearest, repeat_disable;
uniform sampler2D sequence_shore : source_color, filter_nearest, repeat_disable;
uniform int sequence_count = 8;
uniform float sequence_rate = 8.0;
uniform float sequence_opacity = 0.7;
uniform float sequence_time = -1.0;

vec4 sequence_cell(sampler2D sheet, int count, float rate, vec2 pixel) {
	vec2 sheet_size = vec2(textureSize(sheet, 0));
	vec2 cell = sheet_size / vec2(float(count), 1.0);
	float frame = mod(floor(sequence_time * rate + 0.0001), float(count));
	vec2 texel = vec2(frame * cell.x, 0.0) + mod(floor(pixel), cell) + 0.5;
	return texture(sheet, texel / sheet_size);
}

vec3 sequence_color(vec3 ground, vec4 guide, vec2 point) {
	vec2 local = floor(guide.rg * 255.0 + 0.5);
	vec4 ink = sequence_cell(sequence_tiles, sequence_count, sequence_rate, local);
	vec3 result = mix(ground, ink.rgb, guide.b * ink.a * sequence_opacity);
	float code = floor(guide.a * 255.0 + 0.5) - 16.0;
	if (code >= 0.0 && code < 128.0) {
		// The baked normal points inland. Foam advances along this normal.
		float angle = floor(code / 16.0) * 0.7853981634;
		vec2 tangent = vec2(-sin(angle), cos(angle));
		vec2 shore_uv = vec2(dot(point, tangent), mod(code, 16.0));
		vec4 foam = sequence_cell(sequence_shore, 12, 6.0, shore_uv);
		result = mix(result, foam.rgb, guide.b * foam.a * 0.88);
	}
	return result;
}

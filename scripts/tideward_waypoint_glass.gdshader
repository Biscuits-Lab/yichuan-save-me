shader_type canvas_item;
render_mode unshaded;

uniform sampler2D map_art : filter_linear, repeat_disable;
uniform bool ripples = true;
uniform bool icon = false;

void fragment() {
	vec2 point = (UV - 0.5) * 2.0;
	float radius = length(point);
	float alpha = 1.0 - smoothstep(0.989, 1.0, radius);
	vec2 ripple_point = point - vec2(0.16, 0.12);
	float ripple_radius = length(ripple_point);
	float time = ripples ? TIME : 0.0;
	float wave = sin(22.0 * ripple_radius - 2.4 * time);
	float cross_wave = sin(13.0 * point.y + 4.0 * point.x - 1.6 * time);
	vec2 shift = (0.012 * wave * ripple_point + vec2(0.007 * cross_wave, 0.004 * wave));
	shift *= (1.0 - smoothstep(0.70, 1.0, radius)) * (ripples ? 1.0 : 0.0);

	// The source is a complete 3:2 map. Keep its proportions inside the lens.
	vec2 uv = vec2(0.5) + (point * (1.0 - 0.055 * radius * radius) + shift) * vec2(0.333333, 0.5);
	vec3 art = texture(map_art, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
	vec3 water = vec3(0.035, 0.21, 0.19);
	vec3 glass = mix(art, art * vec3(0.79, 1.06, 1.10) + vec3(0.0, 0.02, 0.027), 0.63);
	float feather = smoothstep(0.71, 0.997, radius);
	glass = mix(glass, water, 0.09 + 0.81 * feather);

	if (!icon) {
		float shadow = smoothstep(0.41, 0.88, point.y);
		glass = mix(glass, water * 0.48, shadow * 0.69);
		float skim = smoothstep(0.84, 0.99, sin(29.0 * ripple_radius - 1.9 * time));
		glass += vec3(0.043, 0.075, 0.071) * skim * smoothstep(0.28, 0.91, radius) * (1.0 - feather);
		vec2 light = point - vec2(-0.45, -0.68);
		vec2 reflection = vec2(0.88 * light.x - 0.48 * light.y, 0.48 * light.x + 0.88 * light.y);
		vec2 highlight = reflection / vec2(0.21, 0.035);
		float glint = exp(-dot(highlight, highlight)) * (1.0 - feather);
		float arc = (1.0 - smoothstep(0.0, 0.016, abs(radius - 0.89))) * smoothstep(0.18, 0.91, -point.x - point.y);
		glass += vec3(0.78, 0.92, 0.83) * (0.60 * glint + 0.16 * arc);
	}
	COLOR = vec4(glass, alpha);
}

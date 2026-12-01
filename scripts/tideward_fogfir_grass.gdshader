shader_type canvas_item;
render_mode unshaded;
uniform float wind_time = 0.0;
uniform sampler2D depth_light_field : filter_nearest, repeat_disable;
varying vec4 patch;
varying vec2 patch_root;
void vertex() {
	patch = INSTANCE_CUSTOM;
	patch_root = MODEL_MATRIX[3].xy;
}
void fragment() {
	vec2 px = floor(vec2(UV.x,1.0-UV.y) * vec2(16.0, 12.0));
	// A gentle coherent, broad gust crossing NW -> SE with local asynchronous leaf heads.
	float front = dot(patch_root,vec2(0.014,0.008));
	float gust = 0.76*sin(1.52*wind_time - front) + 0.24*sin(0.71*wind_time - 0.39*front);
	float flutter = sin(2.35*wind_time + 6.2832*patch.g + front*0.57);
	// Bottom 3 source rows are exactly invariant, even under maximum wind.
	float leaf = smoothstep(3.1,10.5,11.0-px.y);
	float displacement = floor((gust*1.67 + flutter*0.57) * patch.a * leaf + 0.5);
	float x = px.x-displacement;
	if (x < 0.0 || x >= 16.0) {
		COLOR = vec4(0.0);
	} else {
		float family = floor(patch.r*8.0);
		vec2 ar = vec2(family*16.0+x+0.5,px.y+0.5) * vec2(1.0/128.0,1.0/12.0);
		vec4 blade = texture(TEXTURE, ar);
		vec3 legacy = blade.rgb * mix(vec3(0.70,0.79,0.79),vec3(1.07,1.09,0.98),patch.b);
		vec3 field = texture(depth_light_field,(patch_root + vec2(0.5,4.5))/vec2(768.0,512.0)).rgb;
		vec3 normal = normalize(vec3(-0.17,-0.06,1.0));
		float face = max(0.0,dot(normal,normalize(vec3(-0.53,-0.41,0.74))));
		vec3 irradiance = field.r * face * vec3(1.07,1.00,0.85) + field.g * vec3(0.88,1.01,1.09);
		vec3 blade_lin = mix(blade.rgb/12.92,pow((blade.rgb+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),blade.rgb));
		vec3 cal = blade_lin * irradiance;
		cal = mix(12.92*cal,1.055*pow(cal,vec3(1.0/2.4))-0.055,step(vec3(0.0031308),cal));
		blade.rgb = mix(legacy,cal,field.b);
		blade.a *= mix(0.71,0.92,patch.b);
		COLOR = blade;
	}
}

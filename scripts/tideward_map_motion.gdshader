shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/tideward_environment_water.gdshaderinc"

uniform bool forest_catchment = false;
uniform sampler2D forest_water_coverage : filter_nearest, repeat_disable;
uniform sampler2D forest_water_field : filter_nearest, repeat_disable;
uniform sampler2D forest_water_pigment : filter_nearest, repeat_disable;
uniform sampler2D forest_water_ripples : filter_nearest, repeat_disable;
uniform float motion_time = 0.0;
uniform vec2 water_flow = vec2(0.0);

float water_color(vec3 color) {
	return smoothstep(0.07, 0.19, color.b - color.r) * smoothstep(0.04, 0.10, color.g - color.r);
}

float shore_strokes(vec2 p,float t) {
	float pulse = 0.67+0.33*sin(p.x*0.29-p.y*0.145+t*2.7);
	float stripe = smoothstep(0.52,0.945,sin(p.y*0.68-p.x*0.34-t*3.1+sin(p.x*0.23)));
	return pulse*stripe;
}

void fragment() {
	vec4 guide = texture(sequence_guide, UV);
	bool playing_sequence = sequence_time >= 0.0 && guide.b > 0.0;
	float legacy_time = playing_sequence ? 0.0 : motion_time;
	vec4 color = texture(TEXTURE, UV);
	if (!forest_catchment && water_color(color.rgb) > 0.0) {
		vec2 point = UV / TEXTURE_PIXEL_SIZE;
		float wave = legacy_time * 1.62 + point.x * 0.034 - point.y * 0.10;
		vec2 offset = water_flow * vec2(sin(wave + 0.8), sin(wave));
		vec4 ripple = texture(TEXTURE, UV + offset * TEXTURE_PIXEL_SIZE);
		color = mix(color, ripple, water_color(color.rgb) * water_color(ripple.rgb));
	}
	
	// Forest only: true native coverage from the authored topological bank.
	// No generic pigment guess, ground repaint, or dry-land remap.
	if (forest_catchment) {
		vec2 p = UV/TEXTURE_PIXEL_SIZE;
		float wet = texture(forest_water_coverage, UV).r;
		if (wet > 0.0) {
			float side = 1.0 - min(texture(forest_water_coverage,UV-vec2(0.0,3.0)*TEXTURE_PIXEL_SIZE).r,
				texture(forest_water_coverage,UV+vec2(0.0,4.0)*TEXTURE_PIXEL_SIZE).r);
			float run = sin(p.x*0.125 + p.y*0.36 - legacy_time*2.35)*
				sin(p.x*0.067 - legacy_time*0.62 + 1.4*sin(p.y*0.17));
			float depth = dot(color.rgb,vec3(0.2126,0.7152,0.0722));
			// Depth field is derived from the existing wet boundary. Near light
			// reveals a mossy bed while the channel stays green-blue and clear.
			vec3 bed_sample = texture(forest_water_field,UV).rgb;
			float shore_taper = sin(p.x*0.058+p.y*0.105)*0.048;
			float shallow_alpha = 1.0-smoothstep(0.037+shore_taper,0.47+0.72*shore_taper,bed_sample.r);
			float bend = 0.52*sin(p.x*0.088+p.y*0.23) + 0.48*cos(p.x*0.041-p.y*0.16);
			float pigment = (depth-0.245)*0.42;
			vec3 water_clear = vec3(0.133,0.297,0.292) + pigment*vec3(0.58,1.05,0.97)
				+ vec3(0.017,0.037,0.030)*bend;
			vec3 floodbed = vec3(0.145,0.322,0.251) + pigment*vec3(0.66,1.30,0.70)
				+ vec3(0.083,0.126,0.075)*bed_sample.g;
			vec3 flowing = mix(water_clear,floodbed,shallow_alpha*0.91);
			flowing += vec3(0.065,0.091,0.044)*bed_sample.b*(0.39+0.61*shallow_alpha);
			float west_scatter = 1.0-smoothstep(61.0,173.0,p.x);
			float sun_through_basin = exp(-pow((p.y-341.0)/31.0,2.0));
			flowing += vec3(0.065,0.036,0.008)*west_scatter*sun_through_basin;
			vec2 offset_light = vec2(floor(sin(legacy_time*1.41+p.y*0.06)*1.30),
				floor(sin(p.x*0.076-legacy_time*0.92)*0.81)) * TEXTURE_PIXEL_SIZE;
			vec2 pigment_uv = UV + offset_light;
			if (texture(forest_water_coverage,pigment_uv).r <= 0.0) {
				pigment_uv = UV;
			}
			vec3 original_ripple = texture(forest_water_pigment,pigment_uv).rgb-vec3(0.50196);
			flowing += original_ripple*vec3(0.21,0.24,0.22) * (0.77+0.23*bed_sample.b);
			float close_rock_glints = smoothstep(0.52,0.91,run)*(0.46+0.54*side);
			flowing += vec3(0.041,0.073,0.060)*close_rock_glints;
			float twirl = sin(p.y*0.42+p.x*0.15 - legacy_time*2.18 + sin(p.x*0.032));
			float shine = smoothstep(0.74,0.985,twirl);
			float sparsity = smoothstep(0.54,0.92,sin(p.x*0.10+p.y*0.319+legacy_time*0.4));
			flowing += vec3(0.090,0.138,0.107)*shine*sparsity*max(0.26,bed_sample.b);
			// Tiny whitewater stays by the two actual stone lips (not all water).
			float springs = exp(-dot((p-vec2(46.0,329.0))/vec2(20.0,9.0),
					(p-vec2(46.0,329.0))/vec2(20.0,9.0)));
			float bend_fall = exp(-dot((p-vec2(373.0,408.0))/vec2(18.0,8.0),
					(p-vec2(373.0,408.0))/vec2(18.0,8.0)));
			flowing += vec3(0.22,0.27,0.23)*max(springs,bend_fall)*shore_strokes(p,legacy_time);
			// Two native-frequency reflection families, contained by the
			// original wet pigment; shore color/no collision changes.
			float long_chain = smoothstep(0.20,0.88,sin(p.x*0.178+p.y*0.227-1.36*legacy_time));
			float micro_breakup = smoothstep(0.17,0.78,sin(p.x*0.095-p.y*0.38+0.4*sin(p.x*0.07)+legacy_time*0.45));
			float quiet_midstream = 0.27+0.73*smoothstep(318.0,503.0,p.x);
			float longshade = 0.4*sin(p.x*0.048+p.y*0.108) + 0.6*sin(p.x*0.106-p.y*0.091);
			flowing -= vec3(0.012,0.022,0.017) * smoothstep(0.0,0.83,longshade);
			flowing += vec3(0.012,0.035,0.027) * long_chain * micro_breakup * quiet_midstream;
			// Shaped marks follow the real mapped bend at 1x. They brighten
			// asynchronously and travel a little, not an undulating outline.
			vec2 trace = UV + vec2(floor(1.2*sin(legacy_time*1.26 + p.y*0.045)),
				0.0)*TEXTURE_PIXEL_SIZE;
			if (texture(forest_water_coverage,trace).r <= 0.0) {
				trace = UV;
			}
			vec3 stroke = texture(forest_water_ripples,trace).rgb;
			float pulse = 0.61+0.39*sin(1.81*legacy_time + stroke.b*6.2832 + p.x*0.029);
			float cast_shimmer = max(0.50,0.45 + bed_sample.b*0.68)*pulse;
			flowing += (vec3(0.19,0.27,0.22)*stroke.r + vec3(0.050,0.085,0.070)*stroke.g) * cast_shimmer;
			float drain_shadow = smoothstep(666.0,704.0,p.x);
			flowing = mix(flowing,flowing*vec3(0.32,0.48,0.48),drain_shadow*0.66);
			// Visible approach to the dark low outlet. Short broken reflections
			// converge on the existing water under the lip.
			float outlet_wet = (1.0-smoothstep(0.18,1.0,
				length((p-vec2(663.5,372.0))/vec2(27.0,9.5))));
			float glint = smoothstep(0.13,0.90,sin(p.x*0.181-p.y*0.31-legacy_time*1.81));
			// Only the last native pixels: two shallow strands converge on
			// a small, unwalkable recess between the wet rock cheeks.
			float dx = p.x-617.0;
			float bend_a = 376.0 - 0.105*dx + sin(dx*0.061)*1.2;
			float bend_b = 389.0 - 0.335*dx + sin(dx*0.041)*1.0;
			float travel_band = smoothstep(617.0,637.0,p.x)*(1.0-smoothstep(657.5,663.8,p.x));
			float thread_a = 1.0-smoothstep(0.26,1.31,abs(p.y-bend_a));
			float thread_b = 1.0-smoothstep(0.22,1.29,abs(p.y-bend_b));
			float thread_motion = 0.53+0.47*smoothstep(0.05,0.73,sin(p.x*0.26-legacy_time*2.0));
			float nx = (p.x-669.0)/12.0;
			float ny = (p.y-373.0)/4.25;
			float edge_ink = abs(nx)*0.82 + max(0.0,-ny)*0.31 + max(0.0,ny)*0.59
				+ 0.105*sin(p.x*0.53+p.y*0.41);
			float pocket = (1.0-smoothstep(0.68,1.03,edge_ink))
				*smoothstep(368.5,370.8,p.y)*(1.0-smoothstep(376.7,378.8,p.y));
			vec3 hidden_water = vec3(0.019,0.063,0.066) + flowing*0.12;
			flowing = mix(flowing,hidden_water,pocket*0.95);
			flowing += vec3(0.072,0.135,0.112)*travel_band
				*thread_motion*max(thread_a,thread_b)*(1.0-pocket);
			flowing += vec3(0.016,0.042,0.036)*outlet_wet*glint*(1.0-pocket*0.84);
			// Tiny white inlet trace, *inside* the stone-edged existing spring.
			float spring = 1.0-smoothstep(0.22,1.0,length((p-vec2(36.0,310.0))/vec2(13.5,6.1)));
			float inflow = smoothstep(0.52,0.97,sin(p.x*0.51+p.y*0.21-legacy_time*2.0));
			flowing += vec3(0.071,0.158,0.134)*spring*inflow;


			color.rgb = mix(color.rgb,flowing,wet);
		}
	}

    if (playing_sequence) {
		color.rgb = sequence_color(color.rgb, guide, UV / TEXTURE_PIXEL_SIZE);
	}
	COLOR = color;
}


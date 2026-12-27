shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;

uniform bool finale=false;
uniform float strength=0.0;

void fragment(){
	float contour=1.-smoothstep(.14,.54,dot(normalize(NORMAL),VIEW));
	float stripe=smoothstep(.23,.31,fract((FRAGCOORD.y-.27*FRAGCOORD.x)*.21));
	vec3 base=finale?vec3(.99,.14,.037):vec3(.025,.47,.55);
	vec3 edge=finale?vec3(1.,.87,.25):vec3(.56,.98,.91);
	ALBEDO=mix(base,edge,contour);
	ALPHA=strength*(finale?.75:.48)*mix(.38*stripe,1.,contour);
}

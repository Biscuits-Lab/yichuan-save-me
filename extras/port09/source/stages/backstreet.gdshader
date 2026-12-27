shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
#include "res://stages/sightlines.gdshaderinc"
varying vec3 position_ws;

void vertex(){
	position_ws=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float paper(vec2 p){
	vec3 s=fract(p.xyx*vec3(.1031,.103,.0973));
	s+=dot(s,s.yxz+33.33);
	return fract((s.x+s.y)*s.z);
}

float blot(vec2 p){
	vec2 f=fract(p);
	vec2 a=floor(p);
	f=f*f*(3.-2.*f);
	return mix(mix(paper(a),paper(a+vec2(1.,0.)),f.x),
		mix(paper(a+vec2(0.,1.)),paper(a+1.),f.x),f.y);
}

void fragment(){
	if (clear_view && occludes_fight(position_ws, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) { discard; }
	vec3 ink=vec3(.119,.135,.167);
	vec3 paint=COLOR.rgb;
	vec2 coord=vec2(position_ws.x+.729*position_ws.z,position_ws.y+.14*position_ws.z);
	float scale=max(fwidth(coord.x),fwidth(coord.y));
	vec2 edge=min(UV,UV2-UV);
	float d=min(edge.x,edge.y);
	float pen=1.-smoothstep(.009,.018+.5*scale,d);
	if(UV2.x>.24 && UV2.y>.24){
		float chip=.54*blot(coord*4.6)+.26*blot(coord*15.5)+.2*blot(coord*32.);
		float crack=chip+max(0.,.21-d)*.85;
		float worn=smoothstep(.764,.783,crack);
		paint*=.96+.08*blot(coord*vec2(1.1,.28));
		paint=mix(paint,vec3(.85,.78,.65),worn*.75);
		paint=mix(paint,ink,.47*(smoothstep(.708,.731,crack)-worn));
		pen*=.42+.58*chip;
		paint+=.058*(1.-smoothstep(.012,.058,edge.y));
		paint=mix(paint,ink,.83*pen);
	}else if(UV2.x>.07 && UV2.y>.07){
		paint=mix(paint,ink,.60*pen);
	}
	float haze=smoothstep(12.,63.,distance(CAMERA_POSITION_WORLD,position_ws))*.53;
	paint=mix(paint,vec3(.79,.816,.787),haze);
	ALBEDO=OUTPUT_IS_SRGB ? paint : pow(max(paint,vec3(0.)),vec3(2.2));
}

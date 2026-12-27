shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D fighter : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D poster : source_color, filter_linear_mipmap, repeat_disable;
uniform float bell = 0.;

float grain(vec2 uv) {
	vec3 q=fract(vec3(uv.xyx)*vec3(.121,.119,.176));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.z)*q.y);
}

void fragment(){
	float aspect=SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x;
	vec2 p=UV;
	vec3 ink=vec3(.012,.031,.049);
	vec3 col=ink;
	if(aspect<1.12) {
		// In portrait keep the supplied cover as a single continuous artwork.
		vec2 z=vec2(p.x,p.y/(1.5*aspect));
		col=mix(texture(poster,z).rgb,ink,smoothstep(.455,.79,p.y)*.95);
	}else{
		float h=clamp(1.78/aspect,.84,1.16);
		float scale=.985/h;
		vec2 a=vec2(1.+(p.x-1.)*aspect/scale,.103+p.y/(1.50*scale));
		a=(a-vec2(.63,.36))*(1.-.031*bell)+vec2(.63,.36);
		vec3 dog=texture(fighter,a).rgb;
		// Let the ring lights spill behind the lettering on landscape displays.
		vec2 stands=vec2(.022+.241*p.x,.032+p.y*.456);
		vec3 blue=texture(fighter,stands).rgb;
		float l=dot(blue,vec3(.25,.67,.08));
		float haze=clamp(.035+l*.59,.02,.63);
		col=mix(ink,vec3(.097,.234,.306),haze);
		col+=.024*vec3(.21,.76,1.)*(1.-smoothstep(0.,.48,distance(p,vec2(.32,.42))));
		col*=.81+.17*smoothstep(.45,.9,p.y);
		float dust=grain(floor(p/SCREEN_PIXEL_SIZE));
		float edge=smoothstep(-.012,.215,a.x+.012*(dust-.5));
		edge*=smoothstep(.29,.52,p.x+.055*p.y);
		col=mix(col,dog,edge);
		col+=vec3((dust-.5)*.033)*(1.-edge);
		float dots=1.-smoothstep(.07,.33,length(fract(mat2(vec2(.86,-.50),vec2(.50,.86))*UV/SCREEN_PIXEL_SIZE/4.8)-.5));
		col*=1.-dots*.21*(1.-edge);
		// The original hand-painted lettering is sampled from the supplied poster.
		float logo_w=min(.535*aspect,.97);
		float lx=.041*aspect;
		vec2 mark=(p*vec2(aspect,1.)-vec2(lx,.155))/vec2(logo_w,1.5*logo_w);
		vec3 title=texture(poster,mark).rgb;
		float red=max(title.r-title.g,title.r-.32);
		float coverage=smoothstep(.032,.125,red);
		if(mark.x>=0. && mark.x<=1. && mark.y>=0. && mark.y<.132 && !(mark.x>.385 && mark.x<.65 && mark.y>.126)){
			col=mix(col,title,coverage);
		}
	}
	COLOR=vec4(col+vec3(.16,.085,.027)*bell,1.);
}

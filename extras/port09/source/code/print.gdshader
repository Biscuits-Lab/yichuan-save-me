shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float grade : hint_range(0.,1.) = 0.91;
uniform float punch : hint_range(0.,1.) = 0.;
uniform float pursuit : hint_range(0.,1.) = 0.;
uniform float heat : hint_range(0.,1.) = 0.;
uniform float final_ink = 0.;
uniform float surge=0.;
uniform float accent = 0.;
uniform vec2 epicenter=vec2(.5,.5);
float grey(vec3 v){return dot(v,vec3(.255,.675,.070));}
float hash1(float v){return fract(sin(v*31.957)*7216.571);}
void fragment(){
	vec2 uv=SCREEN_UV;
	vec2 px=SCREEN_PIXEL_SIZE;
	vec3 src=textureLod(scene,uv,0.).rgb;
	float y=grey(src);
	float horizon=smoothstep(.3,.84,y);
	vec3 dark=vec3(.028,.060,.102);
	vec3 light=vec3(1.,.955,.795);
	// Split the tones like a warm paper print with a cool second ink.
	float value=clamp((y-.045)*1.135,0.,1.);
	float band=floor(value*8.)+smoothstep(.25,.75,fract(value*8.));
	value=mix(value,band*.125,.32);
	vec3 color=mix(dark,light,value);
	color+=(src-y)*(1.17-.18*horizon);
	color+=vec3(-.065,.022,.050)*sin(3.14159*value);
	color+=vec3(.044,.024,.005)*smoothstep(.7,.93,y);
	float red=smoothstep(.08,.45,src.r-max(src.g,src.b));
	color=mix(color,src*vec3(1.16,1.07,.91)+vec3(.015,.006,.012),red);
	vec2 du=vec2(px.x,0.),dv=vec2(0.,px.y);
	float west=grey(textureLod(scene,uv-du,0.).rgb);
	float east=grey(textureLod(scene,uv+du,0.).rgb);
	float north=grey(textureLod(scene,uv-dv,0.).rgb);
	float south=grey(textureLod(scene,uv+dv,0.).rgb);
	float edge=smoothstep(.08,.32,max(max(west,east),max(north,south))-y);
	color=mix(color,dark*.65,.47*edge);
	// Fine screened shadows. Restrict the dots to midtones so the sky stays clean.
	vec2 p=(uv-.5)/px;
	vec2 grid=mat2(vec2(.866,-.5),vec2(.5,.866))*p/max(4.3,1./(px.y*238.));
	float r=length(fract(grid)-.5);
	float d=1.-smoothstep(.04,.325,r);
	float shade=smoothstep(.10,.34,y)*(1.-smoothstep(.39,.60,y));
	color*=1.-d*shade*.185;
	float rim=smoothstep(.32,.72,length(uv-.5));
	color=mix(color,color*vec3(.74,.80,.86)+dark*.38,rim*.74);
	// While the crowd is frozen, drain colour at the edges and keep the
	// performers legible. The final four counts bring the gold ink back.
	float freeze=heat*(1.-smoothstep(.58,.73,surge));
	vec3 frost=vec3(.035,.058,.106)+vec3(.62,.97,1.17)*grey(color);
	color=mix(color,frost,freeze*(.40+.52*rim));
	if(surge>.001){
		vec2 v=(uv-.5)*vec2(1.32,1.);
		float radius=length(v);
		float sector=(atan(v.y,v.x)+3.141593)*21.963;
		float seed=hash1(floor(sector));
		float line=abs(fract(sector)-.5);
		float taper=smoothstep(.33+seed*.22,.80,radius);
		float quill=1.-smoothstep(.008,.012+.128*taper,line);
		vec3 gold=mix(vec3(1.,.225,.054),vec3(1.,.895,.473),step(.45,seed));
		vec3 toned=mix(color,vec3(.095,.032,.10)+vec3(1.29,1.04,.66)*y,.32*rim+.17);
		color=mix(color,toned,surge);
		color=mix(color,vec3(.055,.017,.096),rim*surge*.52);
		vec3 ink=mix(gold,vec3(.55,.96,1.),freeze);
		color=mix(color,ink,taper*quill*surge*.95);
	}
	if(pursuit>.001){
		vec2 dir=uv-.5;
		float fringe=smoothstep(.18,.56,length(dir*vec2(1.1,1.)));
		vec3 blue=vec3(.72,.947,1.14)*grey(color);
		float keep_red=smoothstep(.045,.29,src.r-src.g);
		color=mix(color,blue,pursuit*(.24+.40*fringe)*(1.-keep_red));
		color*=1.-pursuit*fringe*.29;
		vec2 tap=dir*fringe*.010;
		vec3 pull=(textureLod(scene,uv-tap,0.).rgb+textureLod(scene,uv-2.*tap,0.).rgb)*.5;
		color=mix(color,pull,pursuit*.17*fringe);
	}
	if(punch>.001){
		vec2 delta=(uv-epicenter)*vec2(px.y/px.x,1.);
		float sector=(atan(delta.y,delta.x)+3.141593)*23.87324;
		float h=hash1(floor(sector));
		float t=smoothstep(.19+.27*h,.67,length(delta));
		float stripe=1.-smoothstep(.008,.016+.026*t,abs(fract(sector)-.5));
		color=mix(color,vec3(1.,.915,.745),punch*stripe*t*.9*step(.37,h));
		color=mix(color,vec3(grey(color)),punch*.21);
		color+=punch*.045*smoothstep(.32,.66,y);
	}
	// A short golden ink rim recedes toward the page edge on perfect timing.
	if(accent>.001){
		vec2 ray=(uv-.5)*vec2(1.12,1.);
		float dist=length(ray);
		float spoke=atan(ray.y,ray.x)*13.725;
		float seed=hash1(floor(spoke));
		float thin=1.-smoothstep(.02,.092,abs(fract(spoke)-.5));
		float tail=smoothstep(.31+.13*seed+.14*(1.-accent),.68,dist);
		color+=vec3(.20,.088,.003)*rim*accent*accent;
		color=mix(color,vec3(1.,.77,.29),tail*thin*accent*.84);
	}
	// A single two-ink impression travels along the finisher's axis.
	float strength=abs(final_ink);
	if(strength>.001){
		vec2 v=(uv-epicenter)*vec2(px.y/px.x,1.);
		float dist=length(v);
		float ray=(atan(v.y,v.x)+3.14159)*17.;
		float seed=hash1(floor(ray));
		float stroke=1.-smoothstep(.005,.073,abs(fract(ray)-.5));
		float ring=(1.-strength)*.94;
		float streak=stroke*smoothstep(.07+.15*seed,.41,dist+.18*strength);
		float brush=smoothstep(.0,.052,.062-abs(dist-ring)+seed*.034);
		vec3 key=final_ink>0.?vec3(.055,.80,.81):vec3(1.,.19,.16);
		float line=smoothstep(.17,.23,y-.13*edge-.055*d);
		vec3 plate=mix(dark*.38,mix(key,light,smoothstep(.22,.72,y)),line);
		plate=mix(plate,dark*.53,d*shade*.77);
		plate=mix(plate,light,max(streak,brush*.73));
		color=mix(color,plate,smoothstep(.18,.94,strength)*.92);
		color=mix(color,light,streak*strength);
	}
	COLOR=vec4(mix(src,clamp(color,vec3(0.),vec3(1.)),grade),1.);
}

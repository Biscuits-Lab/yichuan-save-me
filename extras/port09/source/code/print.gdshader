shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float grade : hint_range(0.,1.) = 0.91;
uniform float punch : hint_range(0.,1.) = 0.;
uniform float heat : hint_range(0.,1.) = 0.;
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
	color+=heat*rim*vec3(.047,.029,-.013);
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
	COLOR=vec4(mix(src,clamp(color,vec3(0.),vec3(1.)),grade),1.);
}

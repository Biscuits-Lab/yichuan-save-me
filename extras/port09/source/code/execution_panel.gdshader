shader_type canvas_item;
render_mode unshaded;

uniform bool defender=false;
uniform float phase=0.;
uniform float rise=1.;

float hash(float n) { return fract(sin(n*18.571+15.021)*6223.927); }

void fragment() {
	float wing=defender ? -1. : 1.;
	vec2 p=vec2(UV.x*.86+(defender ? .28 : -.14),UV.y);
	vec2 px=p*vec2(1600.,900.);
	float grain=hash(floor(px.y*.56))*.004+hash(floor(px.y*.107))*.003-.0035;
	float torn=grain+sin(px.y*.052)*.0012;
	// The plates enter from opposite edges, collide, then split open again.
	float time=phase-(defender ? .047 : 0.);
	float entry=1.-smoothstep(0.,.175,time);
	float split=smoothstep(.722,1.,time);
	float recoil=smoothstep(.20,.29,phase)*(1.-smoothstep(.29,.52,phase));
	float crease=.50+rise*(.5-p.y)*(.29+.055*recoil)+torn;
	float margin=wing*(crease-p.x)+.003-.71*(entry+split);
	vec2 uv=UV+wing*vec2(.26*(entry+split),rise*.13*(entry-split));
	vec3 ink=vec3(.035,.039,.085);
	vec3 cream=vec3(1.,.942,.801);
	vec3 red=vec3(.96,.145,.235);
	vec3 teal=vec3(.22,.814,.824);
	vec3 accent=rise>0. ? (defender ? teal : red) : (defender ? red : vec3(.98,.705,.22));
	vec2 grid=mat2(vec2(.866,-.5),vec2(.5,.866))*px/8.4;
	float dotrad=length(fract(grid)-.5);
	vec2 local=(uv-vec2(.50,.47))*vec2(1.43,1.);
	float r=length(local);
	float shade=smoothstep(.20,.59,r);
	float screen=1.-smoothstep(.12+.18*shade,.19+.18*shade,dotrad);
	vec3 stock=mix(cream,accent,.56+.44*shade);
	stock=mix(stock,ink,.37*screen*shade);

	// Tapered lines converge at the eyes. Slightly offset the print plates.
	float angle=(atan(local.y,local.x+.00001)+3.142)*34.;
	float seed=hash(floor(angle));
	float reach=smoothstep(.17+.22*seed,.65,r+.12*phase);
	float line=1.-smoothstep(.002,.017+reach*.22,abs(fract(angle)-.5));
	stock=mix(stock,seed>.79 ? cream : ink,line*reach);
	vec4 subject=texture(TEXTURE,uv);
	vec2 shift=vec2(wing*.008,rise*.012)*(1.-.56*recoil);
	stock=mix(stock,ink,.88*texture(TEXTURE,uv+shift).a);
	stock=mix(stock,cream,.95*texture(TEXTURE,uv-shift*.48).a);
	float y=dot(subject.rgb,vec3(.31,.55,.14));
	float ridge=length(vec2(dFdx(y),dFdy(y)));
	float low=defender ? .048 : .10;
	float light=defender ? .31 : .51;
	vec3 half_tone=defender ? mix(vec3(.37,.44,.53),accent,.30) : vec3(.22,.22,.311);
	vec3 color=mix(ink,half_tone,smoothstep(low,low+.12,y));
	color=mix(color,cream,smoothstep(light-.095,light+.085,y));
	color=mix(color,ink,.49*screen*(1.-smoothstep(.16,.54,y)));
	float scarlet=smoothstep(.079,.38,subject.r-subject.g);
	color=mix(color,red*(.68+1.12*y),scarlet);
	color=mix(color,ink,.69*smoothstep(.125,.31,ridge));
	vec3 result=mix(stock,color,smoothstep(.08,.93,subject.a));
	// Broken dry-brush edges and a narrow glint travelling along the join.
	float edge=margin+torn*1.25;
	float bite=pow(hash(floor(px.y*.16)),13.)*.043;
	result=mix(ink,result,smoothstep(.016,.018,edge-bite));
	result=mix(result,cream,1.-smoothstep(.0016,.0028,abs(edge-.023)));
	float tip=.5+rise*(1.13-phase*2.45);
	float flare=1.-smoothstep(.0,.23,abs(tip-p.y));
	result=mix(result,accent,1.-smoothstep(.0008,.0023,abs(margin-.008)));
	result=mix(result,cream,flare*(1.-smoothstep(.005,.019,margin)));
	COLOR=vec4(result,smoothstep(-.001,.001,margin));
}

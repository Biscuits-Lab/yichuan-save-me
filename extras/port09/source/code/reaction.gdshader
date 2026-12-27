shader_type canvas_item;
render_mode unshaded;

// A two-ink separation of the live actor over a speed-line plate.
uniform float progress = 0.;
uniform vec3 stock : source_color = vec3(.99,.31,.19);
uniform float direction = 1.;
uniform float stress = 0.;
float salt(float k) { return fract(sin(k*17.213+42.7)*4276.241); }

void fragment() {
	vec2 uv=UV;
	vec3 black=vec3(.033,.055,.103);
	vec3 paper=vec3(1.,.946,.802);
	vec2 q=(uv-vec2(.57,.42))*vec2(1.6,1.);
	float r=length(q);
	float spin=(atan(q.y,q.x+.00001)+3.142)*18.;
	float seed=salt(floor(spin));
	float tip=smoothstep(.12+.44*seed,.9,r);
	float streak=(1.-smoothstep(.009,.017+.15*tip,abs(fract(spin)-.5)))*smoothstep(.16,.46,r);
	vec2 grid=mat2(vec2(.866,-.5),vec2(.5,.866))*(uv/TEXTURE_PIXEL_SIZE)/7.;
	float dots=1.-smoothstep(.16,.33,length(fract(grid)-.5));
	vec3 bg=mix(stock,paper,.12+.63*(1.-smoothstep(.23,.64,r)));
	bg=mix(bg,black,.24*dots*smoothstep(.30,.69,r));
	bg=mix(bg,seed>.71?paper:black,streak*(.53+.42*seed));
	vec4 pic=texture(TEXTURE,uv);
	vec2 mask_shift=vec2(direction*.012,-.012)*(1.-.6*progress);
	float cover=texture(TEXTURE,uv+mask_shift).a;
	bg=mix(bg,black,cover*.87);
	bg=mix(bg,paper,.84*texture(TEXTURE,uv-mask_shift*.48).a);
	float y=dot(pic.rgb,vec3(.31,.55,.14));
	float shade=smoothstep(.028,.255,y);
	vec3 ink=mix(black,vec3(.53,.64,.75),shade);
	ink=mix(ink,paper,smoothstep(.175,.49,y));
	ink=mix(ink,pic.rgb,mix(.17,.61,stress));
	ink+=stock*smoothstep(.07,.29,y)*(.14+stress*.022);
	ink*=1.-dots*.20*smoothstep(.07,.4,y)*(1.-smoothstep(.5,.73,y));
	float press=1.-smoothstep(.0,.14,progress);
	ink=mix(ink,paper,press*.27);
	COLOR=vec4(mix(bg,ink,smoothstep(.09,.86,pic.a)),1.);
}

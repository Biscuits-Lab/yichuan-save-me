shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, cull_disabled;
varying vec3 Pos;
varying vec3 Nrm;
void vertex() {
    vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    vec3 n=MODEL_NORMAL_MATRIX*NORMAL;
    Nrm=vec3(-n.z,n.x,n.y);
    Pos=vec3(-w.z,w.x,w.y)*100.;
}
float sat(float x){return clamp(x,0.,1.);}
vec3 deck() {
// Bluish concrete, overhead pools of light, riveted expansion joints and paint.
float wall=step(abs(Nrm.z),.37);
vec2 p=mix(Pos.xy,vec2(dot(Pos.xy,vec2(1.,1.)),Pos.z),wall);
vec2 sz=vec2(373.,288.);
vec2 a=p+vec2(117.,1.);
vec2 s=floor(a/sz);
vec2 q=(fract(a/sz)-.5)*sz;
vec2 edge=sz*.5-abs(q);
float fw=clamp(.63*length(fwidth(p)),.17,5.);
float gap=min(edge.x,edge.y);
vec3 h=fract(floor(p*.91).xyx*vec3(.1031,.11369,.13787));h+=vec3(dot(h,h.yzx+19.19));
float tooth=fract((h.x+h.y)*h.z);
vec3 wh=fract(floor(p*.19).xyx*vec3(.1031,.11369,.13787));wh+=vec3(dot(wh,wh.yzx+19.19));
float cr=fract((wh.x+wh.y)*wh.z);
float seed=fract(52.982*fract(dot(s,vec2(.06711056,.00583715))));
float flake=tooth*.42+.58*cr;
float f=step(.17,flake);
float chip=step(.812,flake);
float groove=1.-smoothstep(.25,1.9+fw,abs(gap-6.8));
float pins=1.-smoothstep(1.,2.+fw,length(edge-10.));
float groove2=1.-smoothstep(.45,1.65+fw,gap-(cr-.5)*.72);
float hatch=step(.54,fract((p.x-abs(p.y))*.027));
vec3 graphite=vec3(.046,.089,.098);
vec2 center=p-vec2(848.,-76.);
float rad=length(center);
float flood=1.-smoothstep(360.,1224.,rad);
vec3 col=mix(vec3(.184,.301,.289),vec3(.402,.49,.433),seed*.34+.35);
col+=vec3(.169,.176,.149)*flood;
float d=abs(rad-565.);
vec3 railColor=mix(vec3(.04,.167,.183),vec3(.329,.041,.019),step(.0,sin(4.*atan(center.y,center.x))));
col+=railColor*(1.-smoothstep(1.,92.,d))*.16;
col=mix(col,graphite,step(544.,rad)*step(rad,589.)*.47);
float ring=1.-smoothstep(.75,2.+fw,abs(rad-228.));
col=mix(col,vec3(.168,.248,.254),ring*f);
vec2 r=abs(p);
float edgeStripe=max(step(1197.,r.y)*step(r.y,1267.),step(2310.,r.x)*step(r.x,2373.));
col=mix(col,mix(vec3(.594,.244,.088),graphite,hatch),edgeStripe*f);
float k=abs(r.y-1004.);
float rail=1.-smoothstep(24.,25.+fw,k);
col=mix(col,graphite,rail);
col=mix(col,vec3(.268,.360,.425),step(.25,fract(p.x*.067))*step(k,18.));
float bar=step(.45,fract(p.x/96.))*step(1300.,r.y)*step(r.y,1311.);
col=mix(col,vec3(.907,.253,.04),bar*f);
float stain=step(.964,flake)+chip*(1.-smoothstep(1.,21.,gap))*.61;
col=mix(col,graphite,sat(max(max(groove2*.54,pins*.63),groove*.092)+stain*.14));
col*=.986+.022*cr;
vec3 side=mix(vec3(.083,.166,.161),vec3(.193,.341,.316),seed);
side=mix(side,graphite,step(p.y,31.)*.91);
side=mix(side,vec3(.843,.249,.045),step(76.,p.y)*step(p.y,92.)*f);
side=mix(side,graphite,sat(max(groove2*.87,pins*.8)+groove*.31));
vec2 localHatch=p/vec2(23.,17.);
float fibre=step(.68,fract(.50*localHatch.x+.51*localHatch.y+.034*tooth));
float bank=smoothstep(340.,1360.,rad);
vec3 patina=col*vec3(.636,.799,.841)+vec3(.017,.042,.047);
col=mix(col,patina,bank*.82);
col=mix(col,graphite,(1.-smoothstep(2.,14.,gap))*.035);

// Slanting shadow of the gantry at the cold end of the quay.
float span=p.x*.75-p.y*.70;
float sill=924.+65.*smoothstep(-295.,-292.,p.y)+198.*smoothstep(-182.,-179.,p.y)-34.*smoothstep(-742.,-738.,p.y);
float shadeL=smoothstep(sill-5.,sill+5.,span);
float shadeR=smoothstep(680.,686.,p.y-.33*p.x);
vec3 dark=col*vec3(.315,.572,.632)+vec3(.012,.033,.055);
col=mix(col,dark,max(shadeL,shadeR)*.91);
return mix(col,side,wall);

}
void fragment(){
    vec3 col=deck();
    ALBEDO=OUTPUT_IS_SRGB?pow(max(col,vec3(.0)),vec3(.455)):col;
}
void light(){
    if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT=vec3(.62+.38*ATTENUATION);
}

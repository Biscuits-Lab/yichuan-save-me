shader_type spatial;
render_mode unshaded, cull_back;
uniform int rank=0;
uniform float hit:hint_range(0.,1.)=0.;
void fragment(){
 vec3 n=normalize(NORMAL);
 vec3 world_n=normalize(mat3(INV_VIEW_MATRIX)*n);
 float front=clamp(dot(n,VIEW),0.,1.);
 float l=.30*dot(world_n,normalize(vec3(.47,.81,-.45)))+.70*dot(n,normalize(vec3(-.42,.82,.49)));
 float bounce=smoothstep(.075,.19,l);
 vec3 c=COLOR.rgb;
 if(UV.x<.39)c=mix(vec3(1.,.7969,.6376),vec3(1.,.7231,.162),smoothstep(.326,.334,UV.x));
 if(OUTPUT_IS_SRGB)c=max(vec3(0.),1.055*pow(c,vec3(1./2.4))-.055);
 float gold=smoothstep(.32,.68,c.r)*smoothstep(.11,.34,c.g-c.b);
 vec3 color=mix(c,c*vec3(1.02,.77,.61),gold*(rank==1?.68:0.));
 if(rank==2)color=mix(color,c*vec3(1.11,.445,.34)+vec3(.07,0.,0.),gold);
 vec3 diffuse=mix(vec3(.68,.64,.68),vec3(1.03,.995,.947),smoothstep(-.68,.83,l));
 diffuse+=vec3(.072,.078,.083)*(bounce-.5);
 color*=diffuse;
 float rim=pow(1.-front,3.9)*smoothstep(-.45,.6,l);
 color+=vec3(.29,.31,.28)*rim;
 color+=vec3(.063,.066,.058)*smoothstep(.78,.97,l);
 color*=.72+.28*smoothstep(.012,.23,front);
 ALBEDO=mix(color,vec3(1.,.954,.82),.46*hit);
}

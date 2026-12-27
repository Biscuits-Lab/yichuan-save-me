shader_type spatial;
render_mode unshaded, cull_back;
uniform int slot=0;
uniform sampler2D sheet:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform float hit_tint:hint_range(0.,1.)=0.;
void fragment(){
	vec3 base=mix(texture(sheet,UV).rgb,texture(sheet,UV2).rgb,COLOR.a);
	vec3 n=normalize(NORMAL);
	vec3 world_n=normalize(mat3(INV_VIEW_MATRIX)*n);
	float l=dot(world_n,normalize(vec3(.34,.86,.39)))*.56+dot(n,normalize(vec3(-.45,.61,.59)))*.44;
	float facing=max(0.,dot(n,VIEW));
	float shadow=smoothstep(-.27,-.11,l);
	float key=smoothstep(.37,.53,l);
	vec3 palette=mix(vec3(.62,.63,.76),vec3(.94,.93,.92),shadow);
	palette+=vec3(.145,.13,.087)*key;
	vec3 ink=base*palette;
	float edge=(1.-smoothstep(.09,.40,facing))*smoothstep(.1,.64,l);
	ink+=vec3(.17,.19,.20)*edge;
	if(slot==2){
		float stripe=dot(n,normalize(vec3(-.29,.54,.76)));
		ink+=vec3(.10,.076,.048)*smoothstep(.915,.95,stripe)+vec3(.43,.35,.22)*smoothstep(.982,.998,stripe);
	}
	ink=mix(vec3(.022,.021,.034),ink,.48+.52*smoothstep(.026,.155,facing));
	ALBEDO=mix(ink,vec3(1.,.83,.65),hit_tint);
}

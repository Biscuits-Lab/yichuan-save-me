shader_type sky;
float random_v(vec2 p){
    vec3 a = fract(p.xyx * vec3(.1131,.1077,.0971));
    a += vec3(dot(a,a.yzx+19.19));
    return fract((a.x+a.y)*a.z);
}
float clouds(vec2 p){
    vec2 a = floor(p);
    vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
    return mix(mix(random_v(a),random_v(a+vec2(1.,0.)),f.x),
               mix(random_v(a+vec2(0.,1.)),random_v(a+vec2(1.)),f.x),f.y);
}
void sky(){
    vec3 v=EYEDIR;
    float h=v.y;
    vec3 rgb=mix(vec3(.72,.91,.95),vec3(.09,.50,.83),smoothstep(-.07,.52,h));
    vec2 p=v.xz/(.31+max(h,0.))*vec2(2.1,3.9);
    float swell=clouds(p)+.50*clouds(p*2.6)+.24*clouds(p*4.9)+.12*clouds(p*10.);
    float mask=smoothstep(1.115,1.138,swell)*smoothstep(-.04,.15,h);
    vec3 cloud=mix(vec3(.71,.83,.86),vec3(1.,.992,.923),smoothstep(1.19,1.218,swell));
    COLOR=mix(rgb,cloud,mask);
}

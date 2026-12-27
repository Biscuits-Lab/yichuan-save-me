shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Use the actual walkable geometry, including raised decks and sloping ramps.
uniform vec2 epicentre;
uniform float elapsed = 0.0;
varying vec2 floor_pos;

void vertex(){
    vec3 world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    floor_pos = world.xz;
    VERTEX.y += 0.016;
}

float brush(float d, float width, float aa) {
    return 1.0-smoothstep(width,width+aa,abs(d));
}

void fragment(){
    vec2 p = floor_pos-epicentre;
    float d = length(p);
    float angle = atan(p.y,p.x+0.00001);
    float spoke = angle*.159154943;
    float tooth = 4.0*abs(fract(17.*spoke+.21*sin(11.*angle))-.5)-1.;
    float taper = fract(9.*spoke+.095*sin(7.*angle)+elapsed*.53);
    float cut = smoothstep(.06,.12,taper)*(1.-smoothstep(.72,.97,taper));
    float nib = sin(39.0*angle+4.0*elapsed);
    float front = 0.51 + elapsed*(21.0+elapsed*56.0);
    float w = min(.96,.145+front*.044);
    float aa = clamp(fwidth(d),.002,.25);
    float edge = d-front+w*(.22*tooth+.045*nib);
    float width = w*(1.-.6*taper);
    float out_ink = brush(edge,.86*width,aa);
    float out_gold = brush(edge,.52*width,aa);
    float out_light = brush(edge-.13*width,.18*width,aa);
    float back = brush(edge+1.72*w,.24*w,aa)*smoothstep(-.88,-.14,tooth);
    float flake = smoothstep(.15,.9,nib+.36*tooth);
    float echo = brush(d-front*(.7+.004*tooth),w*.17*cut,aa)*cut*(.22+.62*flake);

    // A second, smaller impulse and irregular impact marks at the strike.
    float t = clamp(elapsed/.69,0.0,1.0);
    float surge = .29+5.6*t*(2.0-t);
    float near_fade = 1.0-smoothstep(.22,1.0,t);
    float arc = brush(d-surge+.06*tooth,.094*(1.-taper),aa)*near_fade*cut;
    float shard = cos(14.0*angle+.68*sin(angle*8.0)+.21*sin(11.0*d));
    float rays = smoothstep(.69,.99,shard)*near_fade;
    rays *= (1.0-smoothstep(.42,3.5+1.3*nib,d))*smoothstep(.22,.66,d);
    float wake = (1.0-smoothstep(.10,.45,elapsed))*brush(d,.41+.092*tooth+.04*nib,aa);
    float fade = 1.0-smoothstep(.91,1.0,elapsed);
    float alpha = max(max(out_ink,back),max(echo,max(arc,max(wake,rays))));
    vec3 ink = vec3(.041,.082,.105);
    vec3 red = vec3(.99,.145,.057);
    vec3 gold = vec3(1.0,.685,.102);
    vec3 paper = vec3(1.0,.974,.812);
    vec3 paint = mix(ink,red,back+echo*(1.0-back));
    paint = mix(paint,ink,out_ink);
    paint = mix(paint,gold,out_gold);
    paint = mix(paint,paper,out_light);
    paint = mix(paint,ink,rays);
    paint = mix(paint,red,smoothstep(.81,.98,rays));
    paint = mix(paint,gold,arc);
    paint = mix(paint,paper,wake);
    ALBEDO = paint;
    ALPHA = alpha*fade;
}

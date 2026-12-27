shader_type spatial;
render_mode diffuse_toon, specular_toon, cull_back;

// Two UV pairs carry the original pigment and brush projections. The two
// remaining authoring layers are remapped to the four color channels.
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dry_brush : source_color, filter_linear_mipmap, repeat_enable;
uniform int phase = 0;
uniform int surface = 0;
uniform float exposure = 1.12;
void fragment() {
    vec2 form = COLOR.rg * vec2(1.65, 2.40) - vec2(0.0, 1.10);
    vec2 depth = vec2(COLOR.b * 1.02, 1.0 - COLOR.a * 0.15);
    vec3 ink = texture(pigment, UV).rgb;
    if (surface == 0) {
        ink = mix(ink, texture(pigment, UV + vec2(0.5,0.0)).rgb, clamp(depth.x,0.0,1.0));
    }
    vec3 base = vec3(1.0,0.81,0.84) * (1.0 - depth.y);
    ink = mix(base,ink,clamp(form.x,0.0,1.0)) * max(1.0-form.y,0.0);
    float brush = dot(texture(dry_brush, UV2).rgb, vec3(0.2126,0.7152,0.0722));
    ink *= (brush*1.425 + 0.633) * exposure;
    float edge = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)),0.0),3.0);
    if (surface == 2) {
        ALBEDO=vec3(0.66,0.825,0.91)*form.x;
        EMISSION=ALBEDO*0.86;
        ROUGHNESS=0.49;
        SPECULAR=0.22;
    } else {
        ink=max(ink,vec3(0.0));
        ink*=1.05/(1.0+0.54*max(ink.r,max(ink.b,ink.g)));
        ALBEDO=ink;
        EMISSION=ink*(surface==0 ? 0.095 : 0.124) + vec3(0.04,0.064,0.070)*edge;
        ROUGHNESS=0.726;
        SPECULAR=0.075;
    }
    if (phase>0) {
        vec3 accent=phase==1 ? vec3(1.0,.305,.074) : vec3(1.0,.083,.033);
        float trim=smoothstep(.14,.65,edge)*.32 + smoothstep(.4,.86,ink.r)*.24;
        ALBEDO=ALBEDO*vec3(1.23,.75,.62);
        EMISSION=EMISSION*.58+accent*(surface==2 ? 1.2 : trim);
    }
}

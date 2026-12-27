shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
#include "res://stages/sightlines.gdshaderinc"

uniform bool east = false;
uniform bool wet = false;
uniform bool drift = false;
uniform bool marker = false;
uniform bool distant = false;
uniform bool turf = false;

varying vec3 ws;
varying vec3 normal_ws;
varying vec2 tags;
varying vec2 extent;

void vertex() {
    normal_ws = normalize(MODEL_NORMAL_MATRIX * NORMAL);
    ws = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    tags = vec2(round(COLOR.r * 255.),COLOR.g);
    extent = UV2;
    if (turf && tags.x < 6.5) {
        float sway = sin(1.8*TIME+ws.z*.46+ws.x*1.48)+.52*sin(2.07*TIME+ws.z*1.28);
        VERTEX.x += .024*sway*UV.y;
        VERTEX.z += .008*sway*UV.y;
    }
}

vec3 porcelain(int k,float phase) {
    switch(k) {
        case 0: return vec3(.246,.386,.352);
        case 1: return vec3(.145,.323,.302);
        case 2: return vec3(.412,.208,.148);
        case 3: return vec3(.03,.057,.066);
        case 4: return vec3(.085,.164,.171);
        case 5: return vec3(.157,.274,.257);
        case 6: return vec3(.516,.32,.183);
        case 7: return vec3(.37,.52,.48);
        case 8: return vec3(.047,.093,.101);
        case 9: return vec3(.03,.084,.086);
        case 10: return vec3(.79,.61,.46);
        case 11: return vec3(.192,.365,.323);
        case 12: return vec3(.9,.376,.146);
        case 13: return vec3(.30,.575,.507);
        case 14: return vec3(.85,.729,.518);
        case 15: return vec3(.701,.181,.061);
        case 16: return vec3(.93,.81,.61);
        case 17: return vec3(.269,.511,.452);
        case 18: return vec3(.638,.165,.055);
        case 19: return vec3(.008,.016,.034);
        case 20: return vec3(.256,.487,.43)*phase;
        default: return vec3(.701,.181,.061)*phase;
    }
}
vec3 tidal(int k) {
    switch(k) {
        case 0: return vec3(.019,.053,.057);
        case 1: return vec3(.648,.664,.524);
        case 2: return vec3(.198,.408,.35);
        case 3: return vec3(.043,.102,.107);
        case 4: return vec3(.143,.232,.219);
        case 5: return vec3(.132,.291,.262);
        case 6: return vec3(1.1,.264,.055);
        case 7: return vec3(.046,.110,.114);
        case 8: return vec3(.412,.502,.476);
        case 9: return vec3(.578,.132,.047);
        default: return vec3(.926,.654,.366);
    }
}

vec3 fen(int k) {
    switch(k){
        case 0: return vec3(.076,.084,.059);
        case 1: return vec3(.114,.122,.079);
        case 2: return vec3(.065,.079,.066);
        case 3: return vec3(.056,.054,.037);
        case 4: return vec3(.124,.122,.076);
        case 5: return vec3(.163,.134,.081);
        case 6: return vec3(.076,.075,.051);
        case 7: return vec3(.040,.044,.042);
        case 8: return vec3(.073,.079,.078);
        case 9: return vec3(.027,.029,.030);
        default: return vec3(.083,.08,.067);
    }
}
void fragment() {
	if (clear_view && occludes_fight(ws, CAMERA_POSITION_WORLD, FRAGCOORD.xy)) { discard; }
    int k = int(tags.x+.5);
    float seed = tags.y;
    vec3 n = normalize(normal_ws);
    float d = length(VERTEX);
    vec2 cm = max(extent,vec2(.02));
    vec2 local = UV*cm;
    vec2 aa = max(vec2(.045),fwidth(local));
    vec2 margin = min(local,cm-local)/aa;
    float rim = min(margin.x,margin.y);
    vec2 num = max(round(cm / (east ? vec2(357.,317.) : vec2(445.,500.))),vec2(1.));
    vec2 grid = abs(fract(UV*num+.5)-.5)*cm/(aa*num);
    float seams = min(grid.x,grid.y);
    float show = smoothstep(1.8,6.7,min(cm.x/aa.x,cm.y/aa.y));
    vec3 ink = vec3(.019,.049,.057);
    vec3 col = ink;
    if (marker) {
        col = wet ? vec3(.361,.153,.063) : vec3(.65,.232,.078);
    } else if (drift) {
        vec3 stone = (k==1 || k==7) ? vec3(.136,.146,.14) : vec3(.068,.069,.071);
        if(k==5 || k==2) stone = vec3(.016,.022,.025);
        if(k==6) stone = vec3(.210,.073,.037);
        if(k==9) stone = vec3(.026,.030,.032);
        float cast = .29+.36*step(-.12,n.x+.7*n.y)+.28*step(.12,n.y);
        float mist=.164+.224*smoothstep(36.,132.,d)+.50*(1.-smoothstep(.4,27.,ws.y));
        col = mix(stone*cast*.61,vec3(.161,.188,.183),mist);
    } else if(turf) {
        col = fen(k)*(.54+seed*.65)*(.62+.38*step(-.5,n.y));
        if(k<7) col*=vec3(.75,.87,.66)*(.17+.81*UV.y);
        col=mix(col,vec3(.192,.217,.201),.81*smoothstep(9.,52.,d));
    } else {
        float cosine=dot(n,normalize(vec3(.74,.77,.32)));
        float phase=.46+.14*(1.-smoothstep(.02,.16,abs(fract(seed-TIME*.177)-.5)));
        vec3 coat=east ? tidal(k) : porcelain(k,phase);
        vec3 shade=coat*vec3(.37,.588,.65)+vec3(.013,.041,.047);
        float fill=.73*step(-.034,cosine)+.27*step(.49,cosine);
        col=mix(shade,coat,fill)*(.93+.13*seed)*(.81+.19*step(-.3,n.y));
        if ((east && (k==0 || k==6)) || (!east && k>10)) col=coat;
        float line = 1.-smoothstep(.27,1.23,rim);
        float seam = .3*(1.-smoothstep(.17,.91,seams));
        vec2 inside=abs(min(local,cm-local)-11.)/aa;
        float inlay=.29*(1.-smoothstep(.34,1.12,min(inside.x,inside.y)))*step(110.,min(cm.x,cm.y));
        if (east || k<=10) col=mix(col,ink,clamp((line+seam+inlay)*show*.71,0.,1.));
        if (distant) {
            float haze = .45+.55*smoothstep(23.,100.,d);
            col=mix(col*vec3(.17,.223,.235),vec3(.182,.209,.209),haze);
        } else if (east) {
            float dep=d/(wet ? 2.15 : 1.);
            float fade=.91*smoothstep(13.4,102.,dep);
            vec3 mist=mix(vec3(.305,.540,.565),vec3(.65,.85,.945),smoothstep(35.8,126.,dep));
            if(wet) {
                float fogbank = (1.-smoothstep(-3.,5.7,ws.y))*smoothstep(23.,65.,d);
                col=mix(col*vec3(.49,.55,.54)+vec3(.036,.048,.046),vec3(.184,.222,.221),fade*.71+.06);
                col=mix(col,vec3(.207,.252,.245),.86*fogbank);
            }
            else col=mix(col,mist,fade);
        } else {
            col=mix(col,vec3(.35,.515,.526),smoothstep(13.8,62.5,d)*(k<11 ? .82 : .4));
        }
    }
    // The authored pigments are linear. Compatibility outputs directly into the sRGB target.
    ALBEDO = OUTPUT_IS_SRGB ? pow(max(col,vec3(0.)),vec3(.455)) : col;
}

// The merged prop meshes have no physics shapes. Cut only the foreground
// between this camera and either fighter, never the whole street block.
uniform bool clear_view = false;
uniform vec3 fighter;
uniform vec3 rival;

float corridor(vec3 delta, vec3 ray) {
	float t = dot(delta,ray) / max(dot(ray,ray),.001);
	float width = mix(.85,1.18,clamp(t,0.,1.));
	vec3 d = delta-ray*t;
	d.y *= .79;
	float edge = smoothstep(width*.68,width,length(d));
	return max(edge,smoothstep(.95,1.12,t));
}
bool occludes_fight(vec3 pos, vec3 eye, vec2 screen) {
	vec3 delta = pos-eye;
	if (dot(delta,delta)>225.) return false;
	float visible = min(corridor(delta,fighter-eye),corridor(delta,rival-eye));
	visible *= smoothstep(.36,1.22,length(delta));
	float dot_screen = fract(52.982*fract(dot(floor(screen*.5),vec2(.06711056,.00583715))));
	return visible<=dot_screen;
}

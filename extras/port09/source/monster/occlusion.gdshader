shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Preserve the enemy silhouette without hiding a punch or a telegraphed strike.
void fragment() {
    float edge = smoothstep(.60,.90,1.0-max(dot(normalize(NORMAL),normalize(VIEW)),0.0));
    ALBEDO = mix(vec3(.055,.134,.171),vec3(.32,.65,.65),edge);
    ALPHA = .065 + .19*edge;
}

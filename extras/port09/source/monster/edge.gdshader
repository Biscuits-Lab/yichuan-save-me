shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
void vertex() {
    VERTEX += NORMAL * 0.0036;
}
void fragment() {
    ALBEDO = vec3(0.004,0.007,0.011);
}

shader_type spatial;
render_mode specular_occlusion_disabled;     // Godot weakens reflections where there is little ambient light, and a port is mostly dark

// A hull seen from close by; see FcCloseUp.
#define CLOSE
#include "hull_body.gdshaderinc"

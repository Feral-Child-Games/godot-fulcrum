shader_type spatial;
render_mode specular_occlusion_disabled;     // Godot weakens reflections where there is little ambient light, and a port is mostly dark

// A moving part of a hull seen from close by.
#define CLOSE
#define MOVES
#include "hull_body.gdshaderinc"

shader_type spatial;
render_mode specular_occlusion_disabled;     // Godot weakens reflections where there is little ambient light, and a port is mostly dark

// A moving part of a hull with a finish, seen from close by.
#define CLOSE
#define MOVES
#define FINISH
#include "hull_body.gdshaderinc"
